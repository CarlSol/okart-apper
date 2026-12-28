package no.stromberg.okart.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Typeface
import android.graphics.drawable.Icon
import android.location.Location
import android.location.LocationListener
import android.net.Uri
import android.net.http.SslError
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.SystemClock
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.Settings
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.GeolocationPermissions
import android.webkit.RenderProcessGoneDetail
import android.webkit.ServiceWorkerClient
import android.webkit.ServiceWorkerController
import android.webkit.SslErrorHandler
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.security.SecureRandom
import kotlin.concurrent.thread

/** Den eneste skjermen: nettsiden, med en bro til telefonen. Løpet går i LopTjeneste, i en annen prosess, og merker ikke om denne lukkes. */
class Skall : Activity(), Skjermen {
    override val telefon by lazy { Telefon(this) }
    private val ord by lazy { Ord(assets.open("tekster/nb.json").use { it.readBytes().decodeToString() }) }
    private val hoved = Handler(Looper.getMainLooper())
    private lateinit var bro: Bro
    private lateinit var ramme: FrameLayout
    private var side: WebView? = null // den øverste
    private val under = ArrayDeque<Under>() // sidene som venter mens løperen leser noe siden har åpnet i en ny fane

    private var tomFane: WebView? = null // en ny fane som ikke har vist noe ennå

    private class Under(val side: WebView, val kanal: JavaScriptReplyProxy?, val posisjon: Boolean, val tent: Boolean)

    private val tillegg by lazy { Tillegg(this, ord, ::holdTent) { fil, navn -> lagreSom(fil, navn) } }
    private val tilleggKode by lazy { assets.open("telefon/android.js").use { it.readBytes().decodeToString() } }
    private var tent = false
    private var beskjed: View? = null
    private var kanal: JavaScriptReplyProxy? = null // veien til siden som sist snakket med oss
    override var synes = false
        private set
    private var vilHaPosisjon = false
    private val spormaal = ArrayDeque<Pair<List<String>, () -> Unit>>() // det første er det telefonen viser nå
    private var filTekst = ""
    private var filSvar: ValueCallback<Array<Uri>>? = null // siden venter på en fil. Den må alltid få svar, ellers kan den ikke spørre igjen

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ramme = FrameLayout(this)
        // Fra Android 15 går appen helt ut til kantene. Siden skal ikke ligge under klokka, knappene nederst eller tastaturet
        ramme.setOnApplyWindowInsetsListener { v, i ->
            if (Build.VERSION.SDK_INT >= 30) {
                val k = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout() or WindowInsets.Type.ime())
                v.setPadding(k.left, k.top, k.right, k.bottom)
            } else {
                @Suppress("DEPRECATION")
                v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom)
            }
            i
        }
        setContentView(ramme)
        if (Build.VERSION.SDK_INT >= 33) onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT) { tilbake() }
        // Vinkene fra løpet. De sendes bare videre når siden synes
        bro = Bro(this, this, Messenger(Handler(Looper.getMainLooper()) { m -> if (m.what == Motor.VARSLER) varslerTil = SystemClock.elapsedRealtime() + Signal.LENGST; m.data.getString("tekst")?.let(::tilSiden); true }))
        val nettvisning = try { WebView.getCurrentWebViewPackage() } catch (e: RuntimeException) { null }
        val utgave = nettvisning?.versionName?.substringBefore('.')?.toIntOrNull() ?: 0
        if (utgave < MINST || !WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            visBeskjed("gammel_nettvisning_tittel", "gammel_nettvisning_tekst") { recreate() }
            return
        }
        if (BuildConfig.PROVE) {
            WebView.setWebContentsDebuggingEnabled(true) // så prøvene kan se inn i siden. Krever en kabel, og at løperen har sagt ja til den
            ServiceWorkerController.getInstance().setServiceWorkerClient(object : ServiceWorkerClient() {
                override fun shouldInterceptRequest(request: WebResourceRequest): WebResourceResponse? = Proveside.svar(this@Skall, request.url.toString())
            })
        }
        snarvei()
        LoggRydd.planlegg(this)
        lagSide()
        val sist = savedInstanceState?.getString(SIDEN)?.takeIf { vei(it, BuildConfig.PROVE) == Vei.HER }
        innlogging.rydd()
        if (savedInstanceState == null && innsvar(intent)) return // Android stoppet appen mens nettleseren var åpen
        val skal = if (savedInstanceState == null) fraLenke(intent) else null
        // Går det en trening eller et løp, åpnes det. Ellers siden som sto her da Android tok bort skjermen, eller forsiden
        if (skal != null) apne(skal) else if (intent.action == LOPET) bro.lopet { sti -> apne(VAAR + (sti ?: "/")) } else bro.sti { sti -> if (!innNaa) apne(sti?.let { VAAR + it } ?: sist ?: "$VAAR/") }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(SIDEN, side?.url)
    }

    /** Adressen noen vil åpne: en lenke til en løype, eller prøveløypa. null når det ikke er noe appen skal vise. */
    private fun fraLenke(i: Intent?): String? = Proveside.start(i?.component?.className) ?: i?.dataString?.takeIf { i.action == Intent.ACTION_VIEW && vei(it, BuildConfig.PROVE) == Vei.HER }

    // ---------- innlogging i nettleseren ----------
    private var innNaa = false // et svar har kommet, og bestemmer hvilken side som åpnes
    private val innlogging by lazy { Innlogging(File(noBackupFilesDir, "inn"), packageName, System::currentTimeMillis) { ByteArray(it).also(SecureRandom()::nextBytes) } }

    /** Kalles fra tråden til broen, så feil fra siden blir et nei. Nettleseren legges oppå appen når telefonen kan det, og er borte når svaret kommer. */
    override fun loggInn(hvem: String, til: String) {
        val url = Proveside.tjener(this) + innlogging.start(hvem, til)
        hoved.post { apneUt(url, iAppen = true) }
    }

    /** Er dette svaret fra nettleseren? Et svar appen ikke har bedt om, gjør ingenting. */
    private fun innsvar(i: Intent): Boolean {
        if ("inn" !in Bro.KAN || i.action != Intent.ACTION_VIEW || i.scheme != packageName) return false
        val svar = innlogging.svar(i.dataString.orEmpty())
        setIntent(Intent(this, Skall::class.java)) // adressen skal ikke bli liggende
        innNaa = svar != null
        when (svar) {
            null -> return false
            is Innlogging.Svar.Feil -> apne(VAAR + Innlogging.feilside(svar.ord, svar.til))
            is Innlogging.Svar.Kode -> thread {
                val ut = Innbytte.gjor(Proveside.tjener(this), VAAR, packageName, svar)
                hoved.post {
                    if (isDestroyed) return@post
                    if (ut.kapsel == null) return@post apne(VAAR + ut.til)
                    CookieManager.getInstance().setCookie(VAAR, ut.kapsel) {
                        CookieManager.getInstance().flush()
                        if (!isDestroyed) apne(VAAR + ut.til)
                    }
                }
            }
        }
        return true
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bro.stille()
        if (innsvar(intent)) return
        val skal = fraLenke(intent)
        if (skal != null) {
            if (side?.url != skal) apne(skal)
        } else if (intent.action == TRYGG_VARSEL) {
            if (side?.url?.let(::erTrygg) != true) apne(VAAR + TRYGG)
        } else if (intent.action == TUREN) {
            bro.turen { sti -> if (sti != null && side?.url?.startsWith(VAAR + sti) != true) apne(VAAR + sti) }
        } else if (intent.action == LOPET) {
            // Varselet. Står løpet alt på skjermen, skal siden være i fred
            bro.lopet { sti -> if (sti != null && side?.url?.startsWith(VAAR + sti) != true) apne(VAAR + sti) }
        }
    }

    // ---------- nettvisningen ----------
    private fun lagSide() {
        val v = nyNettvisning()
        ramme.addView(v, 0, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        side = v
        farger()
    }

    @SuppressLint("SetJavaScriptEnabled") // bare vår egen side vises
    private fun nyNettvisning(): WebView {
        val v = WebView(this)
        v.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true // løyper og kart som skal virke uten nett
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSupportMultipleWindows(true) // «Logg inn i en ny fane» skal ikke ta bort kartet som lages på siden under
            builtInZoomControls = true // arkene på utskriften må kunne ses på nært hold. Kartet har sin egen zoom
            displayZoomControls = false
            mediaPlaybackRequiresUserGesture = false // hjelpeknappen på siden piper fra fingeren treffer, før det regnes som et trykk. Bare vår egen side vises her
            textZoom = skrift()
        }
        v.setBackgroundColor(getColor(R.color.papir))
        v.webViewClient = klient
        v.webChromeClient = krom
        // Låsen på broen. Android legger den bare inn på denne adressen, og vi ser etter en gang til. En ramme inni siden får aldri svar
        WebViewCompat.addWebMessageListener(v, "okartApp", setOf(VAAR)) { visning, melding, fra, hovedsiden, svar ->
            if (!hovedsiden || fra.toString() != VAAR || visning !== side) return@addWebMessageListener
            val tekst = melding.data ?: return@addWebMessageListener
            kanal = svar
            bro.ta(tekst) { svar.postMessage(it) }
        }
        // Det en nettleser har, og nettvisningen mangler. Den samme låsen gjelder
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            WebViewCompat.addWebMessageListener(v, "okartTelefon", setOf(VAAR)) { visning, melding, fra, hovedsiden, svar ->
                if (!hovedsiden || fra.toString() != VAAR || visning !== side) return@addWebMessageListener
                val tekst = melding.data ?: return@addWebMessageListener
                tillegg.ta(visning, tekst) { try { svar.postMessage(it) } catch (e: RuntimeException) { return@ta } } // siden er lukket imens
            }
            WebViewCompat.addDocumentStartJavaScript(v, tilleggKode, setOf(VAAR))
        }
        v.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false) // en halvferdig tegning skal ikke miste minnet fordi telefonen ringer
        return v
    }

    /** Tar bort fanen som er øverst, og viser siden under slik den var. */
    private fun lukkFane(): Boolean {
        val u = under.removeLastOrNull() ?: return false
        side?.let {
            ramme.removeView(it)
            it.destroy()
        }
        side = u.side
        tomFane = null
        kanal = u.kanal
        filSvar = null
        u.side.visibility = View.VISIBLE
        if (synes) u.side.onResume()
        folgPosisjon(u.posisjon)
        holdTent(u.tent)
        tie()
        return true
    }

    private fun holdTent(paa: Boolean) {
        tent = paa
        if (paa) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private var varslerTil = 0L // så lenge kan et varsel fra løpet gå

    /** Et trykk hvor som helst stopper varselet. */
    override fun dispatchTouchEvent(e: MotionEvent): Boolean {
        if (e.actionMasked == MotionEvent.ACTION_DOWN) stilleVarselet()
        return super.dispatchTouchEvent(e)
    }

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        if (e.action == KeyEvent.ACTION_DOWN && (e.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || e.keyCode == KeyEvent.KEYCODE_VOLUME_UP)) stilleVarselet()
        return super.dispatchKeyEvent(e)
    }

    private fun stilleVarselet() {
        if (SystemClock.elapsedRealtime() >= varslerTil) return
        varslerTil = 0
        bro.stille()
    }

    /** Innstillingene for varslene ligger også under ikonet: hold på det. */
    private fun snarvei() {
        val v = ShortcutInfo.Builder(this, "varsler").setShortLabel(ord.gi("varselvalg_kort")).setIcon(Icon.createWithResource(this, R.mipmap.ikon)).setIntent(Intent(this, Varselvalg::class.java).setAction(Intent.ACTION_VIEW)).build()
        try { getSystemService(ShortcutManager::class.java).dynamicShortcuts = listOf(v) } catch (e: IllegalStateException) { return } // for ofte, eller låst telefon
    }

    private fun skrift() = (resources.configuration.fontScale * 100).toInt()

    private val klient = object : WebViewClient() {
        private var feilet = false

        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            if (!request.isForMainFrame) return false // en ramme får aldri svar på broen, og siden vår har ingen
            val url = request.url.toString()
            if (skalVises(url)) return false
            if (view === tomFane) hoved.post { if (view === side && view === tomFane) lukkFane() } // en ny fane til et sted utenfor. Den skal ikke bli stående tom
            return true
        }

        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            feilet = false
            if (view === side) holdTent(false) // siden som ba om det, er borte
            if (url.startsWith("about:")) return
            if (view === tomFane) tomFane = null
            if (vei(url, BuildConfig.PROVE) == Vei.HER) return
            view.stopLoading() // skal ikke kunne skje, men et fremmed sted skal aldri bli stående i appen
            view.loadUrl("$VAAR/")
        }

        override fun onPageFinished(view: WebView, url: String) {
            if (feilet || view !== side) return
            if (!vilTrygg || erTrygg(url)) return ferdigLastet()
            // Tjeneren sendte oss et annet sted, for eksempel til innloggingen. Et barn som er med på en trening, skal ha hjelpeknappen
            bro.trygg { t -> if (t != null) visTrygg(VAAR + TRYGG, t) else ferdigLastet() }
        }

        /** Tjeneren svarte, men ikke med siden. Er delen stengt mens barnet er ute, skal hjelpeknappen fortsatt virke. */
        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, errorResponse: WebResourceResponse) {
            val url = request.url.toString()
            if (!request.isForMainFrame || !erTrygg(url)) return
            if (tryggskjerm != null) feilet = true // skjermen vår skal ikke blinke mens et barn holder på knappen
            bro.trygg { t ->
                if (t == null) return@trygg
                feilet = true
                visTrygg(url, t)
            }
        }

        override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? = Proveside.svar(this@Skall, request.url.toString())

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (view === side && request.isForMainFrame && error.errorCode != ERROR_UNKNOWN) utenNett(request.url.toString())
        }

        @SuppressLint("WebViewClientOnReceivedSslError") // vi sier alltid nei
        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            handler.cancel()
            if (vei(error.url) == Vei.HER) utenNett(error.url)
        }

        private fun utenNett(url: String) {
            feilet = true
            hoved.removeCallbacks(treg)
            // Er telefonen med på Trygg trening, må hjelpeknappen være der også uten nett
            bro.trygg { t -> if (t != null) visTrygg(VAAR + TRYGG, t) else visBeskjed("uten_nett_tittel", "uten_nett_tekst") { side?.loadUrl(url) } }
        }

        /** Nettsiden krasjet, eller telefonen trengte minnet. Løpet går i en annen prosess, så vi lager bare en ny. */
        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            val url = view.url
            ramme.removeView(view)
            view.destroy()
            if (view !== side) { // en av dem som venter under. Den hentes ikke igjen
                under.removeAll { it.side === view }
                return true
            }
            holdTent(false)
            side = null
            kanal = null
            filSvar = null
            folgPosisjon(false)
            lagSide()
            apne(url?.takeIf(::erVaar) ?: "$VAAR/")
            return true // ellers stopper Android hele appen
        }
    }

    private val krom = object : WebChromeClient() {
        /** Siden åpner noe i en ny fane. Den legges oppå, og tilbakeknappen lukker den. */
        override fun onCreateWindow(view: WebView, isDialog: Boolean, isUserGesture: Boolean, resultMsg: Message): Boolean {
            if (!isUserGesture || view !== side || under.size >= FANER) return false
            under.addLast(Under(view, kanal, vilHaPosisjon, tent))
            val ny = nyNettvisning()
            view.visibility = View.GONE // da vet siden at den ikke synes, men det den holder på med, går videre
            ramme.addView(ny, ramme.indexOfChild(view) + 1, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            side = ny
            tomFane = ny
            kanal = null
            folgPosisjon(false)
            holdTent(false)
            (resultMsg.obj as WebView.WebViewTransport).webView = ny
            resultMsg.sendToTarget()
            return true
        }

        override fun onCloseWindow(window: WebView) {
            if (window === side) lukkFane()
        }

        /** For sider som er eldre enn broen, og spør nettleseren om posisjonen. */
        override fun onGeolocationPermissionsShowPrompt(origin: String, callback: GeolocationPermissions.Callback) {
            if (origin.removeSuffix("/") != VAAR) callback.invoke(origin, false, false) else bePosisjon { callback.invoke(origin, it == "ja" || it == "omtrentlig", false) }
        }

        /** Siden vil åpne en fil, for eksempel et spor. Android kjenner ikke .gpx, .tcx og .fit, og gjør dem grå når vi spør etter bare dem. Derfor kan alle filer velges, og siden sjekker innholdet. */
        override fun onShowFileChooser(webView: WebView, svar: ValueCallback<Array<Uri>>, valg: WebChromeClient.FileChooserParams): Boolean {
            filSvar?.onReceiveValue(null)
            filSvar = svar
            val i = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, valg.mode == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE)
                .putExtra(DocumentsContract.EXTRA_INITIAL_URI, Uri.parse(NEDLASTINGER)) // der appen lagrer sine egne
            @Suppress("DEPRECATION")
            prov { startActivityForResult(i, VELG) }.let { if (!it) fikkFiler(null) }
            return true
        }
    }

    /** Sann når adressen skal vises her. Ellers er den tatt hånd om. */
    private fun skalVises(url: String): Boolean {
        when (vei(url, BuildConfig.PROVE)) {
            Vei.HER -> return true
            Vei.UT -> apneUt(url)
            Vei.RING -> ring(url.removePrefix("tel:"))
            Vei.INNLOGGING -> AlertDialog.Builder(this).setTitle(ord.gi("inn_epost_tittel")).setMessage(ord.gi("inn_epost_tekst")).setPositiveButton(ord.gi("greit"), null).show()
            Vei.STOPP -> Unit
        }
        return false
    }

    private fun tilSiden(tekst: String) {
        if (synes) try { kanal?.postMessage(tekst) } catch (e: RuntimeException) { kanal = null } // siden er byttet ut
    }

    /** Siden bruker historikken til å lukke ark, og spør før et løp avsluttes. Er det ingen igjen, legges appen bort. */
    private fun tilbake() {
        val v = side
        if (v != null && beskjed == null && v.canGoBack()) v.goBack() else if (!lukkFane()) moveTaskToBack(true)
    }

    @SuppressLint("GestureBackNavigation") // fra Android 13 går det gjennom onBackInvokedDispatcher, se onCreate
    @Deprecated("Brukes før Android 13")
    override fun onBackPressed() = tilbake()

    // ---------- livet til skjermen ----------
    override fun onStart() {
        super.onStart()
        synes = true
        side?.onResume()
        getSystemService(NotificationManager::class.java).apply { cancel(Motor.BESKJED); cancel(TryggMotor.BESKJED); cancel(LoggMotor.BESKJED) }
        lytt()
        bro.stille() // løperen har åpnet appen
        bro.trygg { } // ble den stoppet, går den videre når appen synes
        tryggskjerm?.let { folgTrygg() }
    }

    override fun onStop() {
        synes = false
        lytt()
        side?.onPause()
        CookieManager.getInstance().flush() // innloggingen skal tåle at appen blir stoppet
        super.onStop()
    }

    override fun onDestroy() {
        hoved.removeCallbacksAndMessages(null)
        for (u in under) u.side.destroy()
        under.clear()
        side?.destroy()
        tillegg.lukk()
        side = null
        bro.lukk()
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        side?.settings?.textZoom = skrift()
        for (u in under) u.side.settings.textZoom = skrift()
        beskjed?.let { visSist?.invoke() }
        farger()
    }

    /** Nettsiden er alltid lys. Våre egne beskjeder følger telefonen. */
    private fun farger() {
        val lys = beskjed == null || resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK != Configuration.UI_MODE_NIGHT_YES
        ramme.setBackgroundColor(getColor(if (beskjed == null) R.color.papir else R.color.bakgrunn))
        if (Build.VERSION.SDK_INT >= 30) {
            val begge = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.insetsController?.setSystemBarsAppearance(if (lys) begge else 0, begge)
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = if (lys) View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR else 0
        }
    }

    // ---------- våre egne beskjeder ----------
    private var visSist: (() -> Unit)? = null

    /** Skjermen til Trygg trening når nettsiden ikke kan vises. Den blir stående til siden er hentet. */
    private var tryggskjerm: Tryggskjerm? = null
    private var tryggUrl = ""
    private var tryggProvd = 0L

    private fun visTrygg(url: String, t: JSONObject) {
        tryggUrl = url
        tryggProvd = SystemClock.elapsedRealtime()
        if (tryggskjerm != null) return // noen kan holde inne knappen
        val s = Tryggskjerm(this, ord, { paa -> bro.hjelp(if (paa) STILLE_LENGST else 0) }, { bro.trygg("trygg.hjelp") { if (it != null) nyttOmTrygg(it) } }, ::ring)
        s.vis(t)
        tryggskjerm = s
        visSist = null
        beskjed?.let(ramme::removeView)
        beskjed = s
        ramme.addView(s, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        farger()
        folgTrygg()
    }

    private fun nyttOmTrygg(t: JSONObject?) {
        if (t != null) tryggskjerm?.vis(t)
        val naa = SystemClock.elapsedRealtime()
        // Er det nett igjen, eller er treningen slutt, prøver vi siden på nytt
        if (tryggskjerm?.holder != false || naa - tryggProvd < 15_000 || t != null && !t.getBoolean("kontakt") && t.getString("hva") != "slutt") return
        tryggProvd = naa
        apne(if (t != null) tryggUrl else "$VAAR/")
    }

    private val spor = object : Runnable {
        override fun run() {
            if (tryggskjerm == null || !synes) return
            hoved.postDelayed(this, 1000)
            bro.trygg(svar = ::nyttOmTrygg)
        }
    }

    private fun folgTrygg() {
        hoved.removeCallbacks(spor)
        hoved.postDelayed(spor, 1000)
    }

    /** Siden bruker lang tid på å komme, som den gjør med dårlig dekning. */
    private val treg = Runnable { bro.trygg { t -> if (t != null && vilTrygg) visTrygg(VAAR + TRYGG, t) } }
    private var vilTrygg = false // skjermen til Trygg trening er på vei

    private fun erTrygg(url: String) = erVaar(url) && sti(url) == TRYGG

    /** Åpner en av våre sider. */
    private fun apne(url: String) {
        vilTrygg = erTrygg(url)
        hoved.removeCallbacks(treg)
        if (vilTrygg) hoved.postDelayed(treg, 3000)
        side?.loadUrl(url)
    }

    /** Tar bort beskjeden når siden er hentet, men ikke midt i at et barn holder inne hjelpeknappen. */
    private fun ferdigLastet() {
        vilTrygg = false
        hoved.removeCallbacks(treg)
        if (tryggskjerm?.holder == true) hoved.postDelayed(::ferdigLastet, 200) else tie()
    }

    private fun visBeskjed(tittel: String, tekst: String, igjen: () -> Unit) {
        visSist = { visBeskjed(tittel, tekst, igjen) }
        tryggskjerm = null
        beskjed?.let(ramme::removeView)
        val dp = { v: Int -> (v * resources.displayMetrics.density).toInt() }
        val inni = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(24))
            addView(TextView(context).apply { text = ord.gi(tittel); textSize = 26f; setTypeface(typeface, Typeface.BOLD); setTextColor(getColor(R.color.tekst)) })
            addView(TextView(context).apply { text = ord.gi(tekst); textSize = 18f; setLineSpacing(0f, 1.2f); setTextColor(getColor(R.color.tekst)) }, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(12) })
            addView(
                Button(context).apply {
                    text = ord.gi("prov_igjen")
                    textSize = 18f
                    isAllCaps = false
                    minHeight = dp(56)
                    backgroundTintList = ColorStateList.valueOf(getColor(R.color.hoved))
                    setTextColor(getColor(R.color.paaHoved))
                    setOnClickListener { igjen() }
                },
                LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(24) },
            )
        }
        beskjed = ScrollView(this).apply {
            isFillViewport = true
            isClickable = true // trykk skal ikke gå gjennom til siden
            setBackgroundColor(getColor(R.color.bakgrunn))
            addView(inni)
        }
        ramme.addView(beskjed, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        farger()
    }

    private fun tie() {
        beskjed?.let(ramme::removeView)
        beskjed = null
        tryggskjerm = null
        farger()
    }

    // ---------- tillatelsene ----------
    override fun posisjon(): String = telefon.posisjon(this)

    override fun varsler(): String = telefon.varsler(this)

    override fun bePosisjon(svar: (String) -> Unit) {
        val naa = posisjon()
        if (naa == "ja" || naa == "av" || naa == "aldri") return svar(naa)
        be(listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)) { svar(posisjon().ikkeSpurt()) }
    }

    override fun beVarsler(svar: (String) -> Unit) {
        val naa = varsler()
        if (Build.VERSION.SDK_INT < 33 || naa == "ja" || naa == "aldri") return svar(naa)
        be(listOf(Manifest.permission.POST_NOTIFICATIONS)) { svar(varsler().ikkeSpurt()) }
    }

    /** Løperen lukket spørsmålet uten å svare. Da kan vi spørre igjen. */
    private fun String.ikkeSpurt() = if (this == "ikke-spurt") "nei" else this

    /** Telefonen viser ett spørsmål om gangen. */
    private fun be(lov: List<String>, ferdig: () -> Unit) {
        spormaal.addLast(lov to ferdig)
        if (spormaal.size == 1) requestPermissions(lov.toTypedArray(), LOV)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != LOV || spormaal.isEmpty()) return
        telefon.husk(this)
        spormaal.removeAt(0).second()
        spormaal.firstOrNull()?.let { requestPermissions(it.first.toTypedArray(), LOV) }
    }

    // ---------- posisjonen til siden ----------
    override fun nySide() = folgPosisjon(false)

    override fun folgPosisjon(paa: Boolean) {
        if (vilHaPosisjon == paa) return
        vilHaPosisjon = paa
        lytt()
    }

    private var lytter = false
    private val sted = object : LocationListener {
        override fun onLocationChanged(l: Location) {
            if (!l.hasAccuracy()) return
            val tid = System.currentTimeMillis() - (SystemClock.elapsedRealtimeNanos() - l.elapsedRealtimeNanos) / 1_000_000
            tilSiden(JSONObject().put("v", 1).put("hva", "posisjon.ny").put("data", JSONObject().put("lon", l.longitude).put("lat", l.latitude).put("feil", Math.round(l.accuracy * 10) / 10.0).put("tid", tid)).toString())
        }

        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit

        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    private fun lytt() {
        val skal = vilHaPosisjon && synes
        if (skal == lytter) return
        if (skal) {
            lytter = telefon.lytt(sted, hoved)
            telefon.siste()?.let(sted::onLocationChanged) // så siden slipper å vente på den neste
        } else {
            telefon.slutt(sted)
            lytter = false
        }
    }

    // ---------- ut av appen ----------
    override fun apneInnstillinger(hva: String) {
        val app = Uri.fromParts("package", packageName, null)
        prov(
            when (hva) {
                "varsler" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                "posisjon" -> if (telefon.posisjonPaa) Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app) else Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
                "lyd" -> Intent(this, Varselvalg::class.java)
                else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
            },
        )
    }

    /** Åpner adressen i nettleseren, også når den er vår egen. Uten navnet på nettleseren kunne Android sendt den rett tilbake hit. */
    override fun apneUt(url: String) = apneUt(url, iAppen = false)

    /** iAppen: nettleseren viser siden i en fane oppå appen. Det er en avtale mellom nettleserne på Android, og de som ikke kjenner den, åpner siden som vanlig. */
    private fun apneUt(url: String, iAppen: Boolean) {
        val i = Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE)
        if (iAppen) i.putExtras(Bundle().apply { putBinder("android.support.customtabs.extra.SESSION", null) })
        if (erVaar(url) || iAppen) i.setPackage(packageManager.resolveActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com/")).addCategory(Intent.CATEGORY_BROWSABLE), 0)?.activityInfo?.packageName?.takeIf { it != "android" })
        prov(i)
    }

    /** Viser nummeret i telefonappen. Appen ringer aldri selv. */
    private fun ring(nummer: String) = prov(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", nummer.replace(" ", ""), null)))

    private fun prov(i: Intent) {
        prov { startActivity(i) }
    }

    private fun prov(apne: () -> Unit): Boolean = try {
        apne()
        true
    } catch (e: ActivityNotFoundException) {
        Toast.makeText(this, ord.gi("ingen_app"), Toast.LENGTH_LONG).show()
        false
    }

    private fun fikkFiler(filer: Array<Uri>?) {
        filSvar?.onReceiveValue(filer)
        filSvar = null
    }

    override fun lagre(navn: String, type: String, tekst: String) {
        if (Build.VERSION.SDK_INT < 29) { // her må løperen velge stedet selv
            filTekst = tekst
            @Suppress("DEPRECATION")
            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(Tillegg.slag(navn)).putExtra(Intent.EXTRA_TITLE, navn), FIL)
            return
        }
        val felt = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, navn)
            put(MediaStore.MediaColumns.MIME_TYPE, Tillegg.slag(navn))
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
        }
        val gikk = try { skriv(contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, felt), tekst) } catch (e: RuntimeException) { false }
        Toast.makeText(this, ord.gi(if (gikk) "lagret" else "ikke_lagret"), Toast.LENGTH_LONG).show()
    }

    private var ventende: File? = null // en nedlasting som skal dit løperen velger, før Android 10

    private fun lagreSom(fil: File, navn: String) {
        ventende = fil
        @Suppress("DEPRECATION")
        prov { startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(Tillegg.slag(navn)).putExtra(Intent.EXTRA_TITLE, navn), NED) }
    }

    private fun skriv(til: Uri?, tekst: String): Boolean = try {
        til != null && contentResolver.openOutputStream(til)?.use { it.write(tekst.toByteArray()) } != null
    } catch (e: IOException) {
        false
    }

    @Deprecated("Den nye måten krever et bibliotek til")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == VELG) {
            val flere = data?.clipData
            val filer = if (flere != null) List(flere.itemCount) { flere.getItemAt(it).uri } else listOfNotNull(data?.data)
            return fikkFiler(filer.filter { it.scheme == "content" }.toTypedArray().takeIf { resultCode == RESULT_OK && it.isNotEmpty() })
        }
        if (requestCode == NED) {
            val fra = ventende ?: return
            ventende = null
            val til = data?.data
            if (resultCode != RESULT_OK || til == null) return
            val gikk = try { contentResolver.openOutputStream(til)?.use { ut -> fra.inputStream().use { it.copyTo(ut) } } != null } catch (e: IOException) { false }
            return Toast.makeText(this, ord.gi(if (gikk) "lagret" else "ikke_lagret"), Toast.LENGTH_LONG).show()
        }
        if (requestCode == FIL && resultCode == RESULT_OK) Toast.makeText(this, ord.gi(if (skriv(data?.data, filTekst)) "lagret" else "ikke_lagret"), Toast.LENGTH_LONG).show()
    }

    companion object {
        /** Trykk på varselet. */
        const val LOPET = "no.stromberg.okart.LOPET"

        /** Trykk på varselet fra «Samle inn». */
        const val TUREN = "no.stromberg.okart.TUREN"

        /** Trykk på varselet fra Trygg trening. */
        const val TRYGG_VARSEL = "no.stromberg.okart.TRYGG"
        private const val SIDEN = "siden"
        private const val MINST = 108 // den eldste nettvisningen siden virker i
        private const val LOV = 1
        private const val FIL = 2
        private const val VELG = 3
        private const val NED = 4
        private const val FANER = 3 // så mange kan ligge under
        private const val NEDLASTINGER = "content://com.android.externalstorage.documents/document/primary%3ADownload"
    }
}

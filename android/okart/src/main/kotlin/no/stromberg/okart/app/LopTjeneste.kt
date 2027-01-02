package no.stromberg.okart.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.PowerManager
import android.os.RemoteException
import android.os.SystemClock
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Alt som har med løpet å gjøre i prosessen «:lop», på én tråd. Nettsiden kan krasje eller fryses uten at noe her merker det.
 * LopDor er veien inn fra skjermen, og LopTjeneste er det som gjør at Android lar oss holde på med skjermen av.
 */
class Motor private constructor(private val ctx: Context) : Verden {
    private val traad = HandlerThread("lop").apply { start() }
    val haand = Handler(traad.looper)
    private val lyd = Handler(HandlerThread("lyd").apply { start() }.looper) // egen tråd, så et pip aldri holder igjen en måling
    private val klokkeHaand = Handler(HandlerThread("klokke").apply { start() }.looper) // egen tråd, så varsler til klokka aldri holder igjen løpet
    private val telefon = Telefon(ctx)
    private val signal = Signal(ctx)
    private val strom = ctx.getSystemService(PowerManager::class.java)
    private val varsler = ctx.getSystemService(NotificationManager::class.java)
    private val ord = Ord(ctx.assets.open("tekster/nb.json").use { it.readBytes().decodeToString() })
    private var vekker: PowerManager.WakeLock? = null
    private var forskjell = System.currentTimeMillis() - SystemClock.elapsedRealtime() // fra tiden siden telefonen ble slått på, til klokka
    private var stoppetAvOss = 0 // et nytt løp kan ha begynt før Android sier at den forrige tjenesten er borte
    val lopene = Lopene(Lager(File(ctx.filesDir, "lop")), this)

    /** Skjermen, når den er åpen. */
    var skjerm: Messenger? = null

    private var siste: Location? = null
    private val videre = Videre()
    private var gjelder: String? = null // varselet om en post, til løperen er videre eller har trykket
    private var prove = false // det som spilles, er bare en prøve
    private var klokkeNr = 100 // bare på klokkeHaand: hvert varsel til klokka får sitt eget nummer, så klokka alltid rister på nytt

    @Volatile
    private var klokkePaa: Boolean? = null

    init {
        lyd.post { signal.senk() } // ble appen stoppet midt i et varsel, står volumet fortsatt høyt
        varsler.underveiskanal(UNDERVEIS, "lop", ord.gi("varsel_kanal"), ord.gi("varsel_kanal_om"))
        varsler.createNotificationChannel(
            NotificationChannel(POST, ord.gi("post_kanal"), NotificationManager.IMPORTANCE_HIGH).apply {
                description = ord.gi("post_kanal_om")
                setSound(null, null) // lyden og ristingen gjør appen selv
                enableVibration(false)
            },
        )
        try {
            varsler.createNotificationChannel(
                NotificationChannel(KLOKKE, ord.gi("klokke_kanal"), NotificationManager.IMPORTANCE_HIGH).apply {
                    description = ord.gi("klokke_kanal_om")
                    setSound(null, null) // telefonen piper og rister selv; dette varselet er for klokka
                    enableVibration(false)
                },
            )
        } catch (e: Exception) {
            Log.i("okart", "klokke kanal feil: ${e.javaClass.simpleName}")
        }
        klokkeHaand.post {
            try {
                if (klokkePaa == null) klokkePaa = valg.klokke
            } catch (e: Exception) {
                klokkePaa = false
                Log.i("okart", "klokke valg feil: ${e.javaClass.simpleName}")
            }
        }
    }

    // ---------- det løpet trenger ----------
    override fun naa(): Long {
        if (lopene.aktiv == null) forskjell = System.currentTimeMillis() - SystemClock.elapsedRealtime() // stilles klokka mens løpet går, skal ikke tiden hoppe
        return SystemClock.elapsedRealtime() + forskjell
    }

    override fun stengt(): String? = telefon.stengt()

    override fun folg(lop: Lop): Boolean {
        if (!telefon.lytt(mottar, haand)) return false
        try {
            ctx.startForegroundService(Intent(ctx, LopTjeneste::class.java).setAction(LopTjeneste.FOLG))
        } catch (e: IllegalStateException) { // Android sier nei når appen ikke synes
            telefon.slutt(mottar)
            return false
        }
        vekker = strom.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "okart:lop").apply { acquire(Lopene.LENGST + 60_000L) }
        varsler.cancel(BESKJED)
        ryddKlokke()
        haand.removeCallbacks(puls)
        haand.postDelayed(puls, 1000)
        siste = null
        lyd.post { signal.gjorKlar() }
        return true
    }

    override fun slipp(lop: Lop, ferdig: Boolean) {
        haand.removeCallbacks(puls)
        telefon.slutt(mottar)
        ryddKlokke()
        if (ferdig) ord.slutt(lop).let { (tittel, tekst) -> beskjed(tittel, tekst) }
        val v = vekker
        vekker = null
        lyd.post { // tjenesten og prosessoren holdes i gang til fanfaren er spilt
            haand.post {
                v?.let { if (it.isHeld) it.release() }
                if (lopene.aktiv == null && ctx.stopService(Intent(ctx, LopTjeneste::class.java))) stoppetAvOss++
            }
        }
    }

    override fun signal(navn: String) {
        prove = false
        glemPosten()
        begynn(navn)
        if (hjelper || navn != "post" && navn != "feil") return
        videre.begynn()
        gjelder = navn
        passPaa()
        signal.igjen(navn)?.let { haand.postDelayed(enTil, it) }
    }

    override fun postTatt(lop: Lop, i: Int) {
        try {
            if (klokkePaa == false) return
            val (tittel, tekst) = Klokkevarsel.melding(lop, i, naa(), ord)
            klokkeHaand.post {
                try {
                    if (klokkePaa == true) klokke(tittel, tekst)
                } catch (e: Exception) {
                    Log.i("okart", "klokke feil: ${e.javaClass.simpleName}")
                }
            }
        } catch (e: Exception) {
            Log.i("okart", "klokke feil: ${e.javaClass.simpleName}")
        }
    }

    /** Varselet slutter når løperen er på vei videre. Posisjonen kommer én gang i sekundet, så vi regner ut når det er. */
    private fun passPaa() {
        haand.removeCallbacks(forbi)
        videre.igjen(SystemClock.elapsedRealtime())?.let { haand.postDelayed(forbi, it) }
    }

    private val forbi = Runnable {
        glemPosten()
        signal.stopp("videre")
    }

    /** Én gang til, og aldri mer. Riktig post bare når løperen står der, og feil post når hen fortsatt er i nærheten. */
    private val enTil = Runnable {
        val navn = gjelder ?: return@Runnable
        if (if (navn == "post") videre.staar() else (videre.igjen(SystemClock.elapsedRealtime()) ?: 0) > 1000) begynn(navn, igjen = true) else glemPosten()
    }

    private fun glemPosten() {
        gjelder = null
        haand.removeCallbacks(forbi)
        haand.removeCallbacks(enTil)
    }

    private var hjelper = false // et barn holder inne hjelpeknappen, eller hører svaret

    private fun begynn(navn: String, enRunde: Boolean = false, bare: Signal.Bare? = null, igjen: Boolean = false, svar: (Boolean) -> Unit = {}) {
        if (hjelper) { // hjelpen går foran. Posten er tatt som vanlig, og står i løpet
            Log.i("okart", "signal $navn dempet=hjelp")
            return svar(false)
        }
        val nr = signal.ny()
        lyd.post { signal.spill(nr, navn, enRunde, bare, igjen, svar) }
        try {
            skjerm?.send(Message.obtain(null, VARSLER)) // så et trykk på skjermen stopper det
        } catch (e: RemoteException) {
            skjerm = null
        }
    }

    /** Prøver et varsel. svar får vite om det kan høres. */
    fun prov(navn: String, enRunde: Boolean = false, bare: Signal.Bare? = null, svar: (Boolean) -> Unit = {}) {
        haand.post {
            prove = true
            glemPosten()
            begynn(navn, enRunde, bare, svar = svar)
        }
    }

    /** Hjelpeknappen går foran varslene fra løpet i så mange ms, og 0 slutter. Det siste kallet gjelder. hev: løft alarmen til et vanlig volum imens. Tiden går ut av seg selv, så en skjerm som blir borte, aldri gjør løpet stille for godt. */
    fun hjelp(ms: Long, hev: Boolean) {
        haand.post {
            haand.removeCallbacks(hjelpSlutt)
            if (ms <= 0 || !hev) hjelpSlutt.run()
            if (ms <= 0) return@post
            hjelper = true
            glemPosten()
            signal.stopp("hjelp")
            if (hev) lyd.post { signal.hevTilVanlig() }
            haand.postDelayed(hjelpSlutt, ms)
        }
    }

    private val hjelpSlutt = Runnable {
        if (hjelper) lyd.post { signal.senk() }
        hjelper = false
    }

    /** Løperen har trykket på skjermen eller åpnet appen. */
    fun stille(grunn: String, bareProve: Boolean = false) {
        haand.post {
            if (bareProve && !prove) return@post
            glemPosten()
            signal.stopp(grunn)
        }
    }

    val valgene: Valgene get() = signal.valgene
    val valg: Valg get() = signal.valg

    /** Løperen velger lydstyrke, og hører den med en gang. */
    fun velgLyd(navn: String) {
        signal.velgLyd(navn)
        prov("post", enRunde = true, Signal.Bare.LYD)
    }

    /** Løperen velger risting, og kjenner den med en gang. */
    fun velgRisting(navn: String) {
        signal.velgRisting(navn)
        prov("post", enRunde = true, Signal.Bare.RISTING)
    }

    /** Slår varsler til klokka av eller på. */
    fun velgKlokke(paa: Boolean) {
        klokkePaa = paa
        signal.velgKlokke(paa)
        klokkeHaand.post { klokkePaa = paa }
    }

    override fun vis(lop: Lop) = varsler.notify(LOPET, underveis(lop))

    override fun send(hva: String, data: JSONObject) {
        try {
            skjerm?.send(Message.obtain().apply { this.data = Bundle().apply { putString("tekst", JSONObject().put("v", 1).put("hva", hva).put("data", data).toString()) } })
        } catch (e: RemoteException) {
            skjerm = null
        }
    }

    private val puls = object : Runnable {
        override fun run() {
            val l = lopene.aktiv ?: return
            haand.postDelayed(this, 1000)
            lopene.tikk()
            if (strom.isInteractive && lopene.aktiv != null) vis(l) // tiden i varselet trenger bare gå når noen kan se den
        }
    }

    private val mottar = object : LocationListener {
        override fun onLocationChanged(l: Location) {
            siste = l
            videre.sted(l.longitude, l.latitude, l.elapsedRealtimeNanos / 1_000_000)
            if (gjelder != null) passPaa()
            lopene.sted(l.longitude, l.latitude, if (l.hasAccuracy()) l.accuracy.toDouble() else Double.NaN, l.elapsedRealtimeNanos / 1_000_000 + forskjell)
        }

        // Før Android 11 må alle disse finnes, ellers krasjer appen når posisjonen slås av
        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit

        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    // ---------- varslene ----------
    private fun lag(kanal: String, tittel: String, tekst: String): Notification.Builder {
        val aapne = PendingIntent.getActivity(ctx, 0, Intent(ctx, Skall::class.java).setAction(Skall.LOPET), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(ctx, kanal).setSmallIcon(R.drawable.varsel).setColor(ctx.getColor(R.color.ikonBakgrunn)).setContentTitle(tittel).setContentText(tekst)
            .setContentIntent(aapne).setVisibility(Notification.VISIBILITY_PUBLIC).setCategory(Notification.CATEGORY_WORKOUT).setOnlyAlertOnce(true).setShowWhen(false)
    }

    /** Varselet som står så lenge løpet går. Ingen knapper, så ingenting kan trykkes i lomma. */
    private fun underveis(l: Lop?): Notification {
        val v = lag(UNDERVEIS, ord.gi("varsel_tittel"), l?.let { ord.underveis(it, naa(), lopene.borte) }.orEmpty()).setOngoing(true)
        if (Build.VERSION.SDK_INT >= 31) v.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return v.build()
    }

    private fun beskjed(tittel: String, tekst: String) = varsler.notify(BESKJED, lag(POST, tittel, tekst).setAutoCancel(true).build())

    /** Ett vanlig varsel til klokka for hver post som er tatt. Det forrige tas bort først, og nytt nummer gjør at klokka rister hver gang. */
    private fun klokke(tittel: String, tekst: String?) {
        val forrige = fjernKlokke()
        if (forrige >= klokkeNr) klokkeNr = forrige
        val aapne = PendingIntent.getActivity(ctx, 0, Intent(ctx, Skall::class.java).setAction(Skall.LOPET), PendingIntent.FLAG_IMMUTABLE)
        val v = Notification.Builder(ctx, KLOKKE)
            .setSmallIcon(R.drawable.varsel)
            .setColor(ctx.getColor(R.color.ikonBakgrunn))
            .setContentTitle(tittel)
            .apply { if (!tekst.isNullOrEmpty()) setContentText(tekst) }
            .setContentIntent(aapne)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setOngoing(false)
            .setLocalOnly(false)
            .setOnlyAlertOnce(false)
            .setShowWhen(true)
            .build()
        varsler.notify(KLOKKE, ++klokkeNr, v)
    }

    private fun ryddKlokke() {
        klokkeHaand.post { fjernKlokke() }
    }

    private fun fjernKlokke(): Int {
        var hoyest = 0
        try {
            for (n in varsler.activeNotifications) if (n.tag == KLOKKE) {
                if (n.id > hoyest) hoyest = n.id
                varsler.cancel(n.tag, n.id)
            }
        } catch (e: Exception) {
            Log.i("okart", "klokke fjern feil: ${e.javaClass.simpleName}")
        }
        return hoyest
    }

    // ---------- tjenesten ----------
    /** Sier til Android at løpet går. Usann når telefonen ikke tillater det. */
    fun iForgrunnen(tjeneste: Service): Boolean = try {
        val v = underveis(lopene.aktiv)
        if (Build.VERSION.SDK_INT >= 29) tjeneste.startForeground(LOPET, v, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) else tjeneste.startForeground(LOPET, v)
        true
    } catch (e: RuntimeException) { // uten lov til posisjonen, eller startet fra bakgrunnen
        Log.i("okart", "forgrunn nei: ${e.javaClass.simpleName}")
        false
    }

    /** Android stoppet appen midt i løpet, og har startet tjenesten igjen. Går videre med løpet når det er lov, og sier ellers fra. */
    fun etterStopp(iForgrunnen: Boolean, ferdig: () -> Unit) {
        val l = lopene.avbrutt()
        if (l == null) {
            if (lopene.aktiv == null) {
                ryddKlokke()
                ferdig()
            }
            return
        }
        val gikk = iForgrunnen && telefon.faarPosisjonen() && lopene.fortsett(l)
        Log.i("okart", "etter stopp: ${if (gikk) "følger løpet igjen" else "trenger løperen"}")
        if (gikk) return
        ryddKlokke()
        beskjed(ord.gi("stoppet_tittel"), ord.gi("stoppet_tekst"))
        lyd.post {
            signal.rist(listOf(800, 300, 800)) // telefonen ligger i lomma
            Thread.sleep(2000)
            haand.post(ferdig)
        }
    }

    /** Tjenesten er borte. Var det ikke vi som stoppet den, er løpet avbrutt. */
    fun borte() {
        if (stoppetAvOss > 0) {
            stoppetAvOss--
            return
        }
        if (lopene.aktiv == null) return
        haand.removeCallbacks(puls)
        telefon.slutt(mottar)
        ryddKlokke()
        lopene.stoppet()
        vekker?.let { if (it.isHeld) it.release() }
        vekker = null
    }

    companion object {
        private const val UNDERVEIS = LOPSKANAL
        private const val POST = "post"
        const val KLOKKE = "klokke"
        private const val LOPET = 1
        const val BESKJED = 2

        /** Til skjermen: et varsel begynner nå. */
        const val VARSLER = 1

        @Volatile
        private var den: Motor? = null

        fun hent(ctx: Context): Motor = den ?: synchronized(this) { den ?: Motor(ctx.applicationContext).also { den = it } }
    }
}

/** Forgrunnstjenesten. Den startes mens siden synes, så «når appen er i bruk» holder, også etter at skjermen er slått av. */
class LopTjeneste : Service() {
    private lateinit var motor: Motor

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        motor = Motor.hent(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val gikk = motor.iForgrunnen(this)
        if (intent?.action == FOLG) {
            if (!gikk) stopSelf()
        } else {
            // Android startet oss igjen. Det tar litt før den vet om vi får bruke posisjonen
            motor.haand.postDelayed({ motor.etterStopp(gikk) { Handler(Looper.getMainLooper()).post { stopForeground(STOP_FOREGROUND_REMOVE); stopSelf() } } }, 2000)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        motor.haand.post { motor.borte() }
        super.onDestroy()
    }

    companion object {
        const val FOLG = "folg"
    }
}

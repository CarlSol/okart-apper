package no.stromberg.okart.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.location.Location
import android.location.LocationListener
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import android.view.Gravity
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.CheckBox
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import no.stromberg.okart.posisjon.Grader
import no.stromberg.okart.posisjon.Merkator
import no.stromberg.okart.posisjon.Plan
import no.stromberg.okart.posisjon.Punkt
import no.stromberg.okart.posisjon.Ramme
import no.stromberg.okart.posisjon.Utsnitt
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.concurrent.thread
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.roundToInt

/** «Velg A og B på kartet»: kartet dras under et trådkors, så ingen trenger å lete fram tall. Kan gjøres hjemme. Bare i prøveutgaven. */
class Punktvelger : Activity() {
    private val hoved = Handler(Looper.getMainLooper())
    private val husk by lazy { getSharedPreferences("maal", Context.MODE_PRIVATE) }
    private val telefon by lazy { Telefon(this) }
    private val sted by lazy { intent.getStringExtra(STED) ?: "Gran" }
    private val ett by lazy { intent.getBooleanExtra(ETT, false) }
    private lateinit var kart: Velgkart
    private lateinit var om: TextView
    private lateinit var velg: Button
    private var a: Grader? = null
    private var b: Grader? = null
    private var folger = false // kartet skal flyttes dit telefonen er, når den vet det

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        om = TextView(this).apply {
            textSize = 19f
            setTextColor(getColor(R.color.tekst))
            setPadding(dp(16), dp(10), dp(16), dp(10))
        }
        kart = Velgkart(this)
        velg = knapp("") { velg() }.apply {
            textSize = 20f
            minHeight = dp(64)
            backgroundTintList = android.content.res.ColorStateList.valueOf(getColor(R.color.hoved))
            setTextColor(getColor(R.color.paaHoved))
        }
        val zoom = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            for ((t, navn, d) in listOf(Triple("+", "Zoom inn", 1.0), Triple("−", "Zoom ut", -1.0))) addView(knapp(t) { kart.zoom(d) }.apply {
                textSize = 24f
                contentDescription = navn
            }, LinearLayout.LayoutParams(dp(60), dp(60)))
        }
        val ramme = FrameLayout(this).apply {
            addView(kart, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(zoom, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.END or Gravity.TOP))
        }
        val rad = LinearLayout(this)
        for (k in listOf(knapp("Hit jeg er") { hitJegEr() }, knapp("Søk") { sok() }, knapp("Angre") { angre() })) rad.addView(k, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
        val alt = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(getColor(R.color.bakgrunn))
            addView(om)
            addView(ramme, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(CheckBox(context).apply {
                text = "Vis stier og bekker"
                textSize = 17f
                minHeight = dp(48)
                setTextColor(getColor(R.color.tekst))
                isChecked = true
                setOnCheckedChangeListener { _, paa -> kart.medKart = paa }
            }, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { marginStart = dp(12) })
            addView(rad)
            addView(velg, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            setOnApplyWindowInsetsListener { v, i ->
                if (Build.VERSION.SDK_INT >= 30) i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()).let { v.setPadding(it.left, it.top, it.right, it.bottom) }
                i
            }
        }
        setContentView(alt)
        lyseIkoner(resources)
        val sist = husk.getString("kartsted", null)?.split(' ')?.mapNotNull { it.toDoubleOrNull() }
        if (sist?.size == 2) kart.vis(Grader(sist[0], sist[1]), 18.0) else {
            kart.vis(Grader(11.0, 61.0), 6.0)
            folger = true
        }
        nytt()
    }

    override fun onStart() {
        super.onStart()
        telefon.lytt(mottar, hoved)
        telefon.siste()?.let(mottar::onLocationChanged)
    }

    override fun onStop() {
        telefon.slutt(mottar)
        super.onStop()
    }

    override fun onDestroy() {
        kart.lukk()
        super.onDestroy()
    }

    private val mottar = object : LocationListener {
        override fun onLocationChanged(l: Location) {
            val g = Ramme.tilEuref89(Grader(l.longitude, l.latitude), 1970 + l.time / 31_556_952_000.0)
            kart.meg = g to l.accuracy.toDouble()
            if (!folger) return
            folger = false
            kart.vis(g, NAER)
        }

        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit

        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    // ---------- knappene ----------
    private fun nytt() {
        kart.merker = listOfNotNull(a?.let { "A" to it }, b?.let { "B" to it })
        val (fa, fb) = a to b
        if (fa == null) {
            om.text = "$sted: Dra kartet til et sikkert punkt ligger under krysset. Et smalt stikryss eller en stor stein er bra."
            velg.text = if (ett) "Her ligger telefonen" else "Her er A"
        } else if (ett) {
            om.text = "$sted: Punktet er valgt."
            velg.text = "Lagre punktet"
        } else if (fb == null) {
            om.text = "$sted: Dra kartet til et annet sikkert punkt, 10 til 20 meter fra A."
            velg.text = "Her er B"
        } else {
            om.text = "$sted: A og B ligger ${Plan(fa).til(fb).til(Punkt(0.0, 0.0)).roundToInt()} meter fra hverandre."
            velg.text = "Lagre A og B"
        }
    }

    private fun velg() {
        val fa = a
        if (fa != null && (b != null || ett)) return lagre()
        if (kart.nivaa < 17.5) return si("Zoom inn først, så punktet blir nøyaktig.")
        val her = kart.midten()
        if (fa == null) {
            a = her
        } else {
            val m = Plan(fa).til(her).til(Punkt(0.0, 0.0))
            if (m < 8) return si("B er for nær A. Dra kartet til et punkt som er minst 10 meter unna.")
            if (m > 60) return si("B er ${m.roundToInt()} meter fra A. Velg et punkt som er nærmere, helst under 20 meter unna.")
            b = her
        }
        nytt()
    }

    private fun angre() {
        if (b != null) b = null else a = null
        nytt()
    }

    private fun lagre() {
        val fa = a ?: return
        val nye = (if (ett) listOf(sted to fa) else listOf("$sted A" to fa, "$sted B" to (b ?: return))).associate { it }
        val andre = (husk.getString("kjente", "") ?: "").lines().filter { it.isNotBlank() && it.substringBefore(';').trim() !in nye }
        val linjer = nye.map { (n, g) -> String.format(Locale.ROOT, "%s; %.8f; %.8f", n, g.lat, g.lon) }
        husk.edit().putString("kjente", (andre + linjer).joinToString("\n")).putString("kartsted", "${fa.lon} ${fa.lat}").apply()
        if (ett) return finish()
        velg.isEnabled = false
        om.text = "Lagrer terrenget til turen …"
        thread {
            val gikk = Terreng.hent(this, Utsnitt(fa))
            hoved.post {
                if (isFinishing) return@post
                AlertDialog.Builder(this).setMessage(if (gikk) "A og B er lagret, og terrenget ligger på telefonen." else "A og B er lagret, men terrenget ble ikke hentet. Velg dem på nytt når du har nett, så er det med på turen.")
                    .setPositiveButton("Greit") { _, _ -> finish() }.setOnCancelListener { finish() }.show()
            }
        }
    }

    private fun hitJegEr() {
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) return requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), 1)
        val m = kart.meg
        if (m != null) return kart.vis(m.first, NAER)
        folger = true
        si("Telefonen leter etter posisjonen. Kartet flytter seg når den er funnet.")
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) return
        telefon.lytt(mottar, hoved)
        folger = true
    }

    private fun sok() {
        val felt = EditText(this).apply {
            hint = "Navn på et sted"
            textSize = 19f
            isSingleLine = true
            imeOptions = EditorInfo.IME_ACTION_SEARCH
        }
        AlertDialog.Builder(this).setTitle("Søk etter et sted").setView(felt).setPositiveButton("Søk") { _, _ -> finn(felt.text.toString().trim()) }.setNegativeButton("Avbryt", null).show()
    }

    private fun finn(ord: String) {
        if (ord.length < 2) return
        thread {
            val svar = try {
                val t = hentBytes("https://ws.geonorge.no/stedsnavn/v1/navn?fuzzy=true&utkoordsys=4258&treffPerSide=12&sok=" + URLEncoder.encode(ord, "UTF-8"))?.decodeToString()
                t?.let { JSONObject(it).getJSONArray("navn") }?.let { l ->
                    List(l.length()) { l.getJSONObject(it) }.map { o ->
                        val p = o.getJSONObject("representasjonspunkt")
                        "${o.getString("skrivemåte")}, ${o.optJSONArray("kommuner")?.optJSONObject(0)?.optString("kommunenavn") ?: ""} (${o.optString("navneobjekttype").lowercase()})" to Grader(p.getDouble("øst"), p.getDouble("nord"))
                    }
                }
            } catch (e: JSONException) {
                null
            }
            hoved.post {
                if (isFinishing) return@post
                if (svar == null) return@post si("Fikk ikke søkt. Prøv igjen når du har nett.")
                if (svar.isEmpty()) return@post si("Fant ikke «$ord».")
                AlertDialog.Builder(this).setTitle("Velg stedet").setItems(svar.map { it.first }.toTypedArray()) { _, i -> kart.vis(svar[i].second, 16.0) }.setNegativeButton("Avbryt", null).show()
            }
        }
    }

    private fun si(t: String) {
        AlertDialog.Builder(this).setMessage(t).setPositiveButton("Greit", null).show()
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun knapp(t: String, gjor: () -> Unit) = Button(this).apply {
        text = t
        textSize = 17f
        isAllCaps = false
        minHeight = dp(56)
        setOnClickListener { gjor() }
    }

    companion object {
        private const val STED = "sted"
        private const val ETT = "ett"
        private const val NAER = 19.0

        /** ett: bare ett punkt skal velges, og det heter det samme som stedet. */
        fun aapne(ctx: Context, sted: String, ett: Boolean = false) = Intent(ctx, Punktvelger::class.java).putExtra(STED, sted).putExtra(ETT, ett)
    }
}

/** Henter noe fra Kartverket. null når det ikke går. Må ikke kalles fra tråden til skjermen. */
internal fun hentBytes(url: String, slag: String? = null): ByteArray? = try {
    val k = URL(url).openConnection() as HttpURLConnection
    k.connectTimeout = 15_000
    k.readTimeout = 30_000
    try {
        if (k.responseCode != 200 || slag != null && k.contentType?.startsWith(slag) != true) null else k.inputStream.use { it.readBytes() }
    } finally {
        k.disconnect()
    }
} catch (e: IOException) {
    null
}

/** Laserterrenget med Kartverkets kart over, og et trådkors i midten. Én finger flytter kartet, og to fingre zoomer. */
@SuppressLint("ViewConstructor") // lages bare her
class Velgkart(ctx: Context) : View(ctx) {
    private val dp = resources.displayMetrics.density
    private val hoved = Handler(Looper.getMainLooper())
    private val arbeid = Executors.newFixedThreadPool(6)
    private val minne = object : LruCache<String, Bitmap>(48 * 1024) {
        override fun sizeOf(k: String, b: Bitmap) = b.byteCount / 1024
    }
    private val paaVei = HashSet<String>()
    private val feilet = HashMap<String, Long>()
    private val mappe = File(ctx.cacheDir, "fliser").apply { mkdirs() }
    private var midt = Punkt(0.5, 0.3)
    private var fingerX = 0f
    private var fingerY = 0f
    private var skyver = false
    private val pensel = Paint(Paint.ANTI_ALIAS_FLAG)
    private val skygge = Paint(Paint.FILTER_BITMAP_FLAG)
    private val gang = Paint(Paint.FILTER_BITMAP_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.MULTIPLY) }

    var nivaa = 6.0
        private set
    var medKart = true
        set(v) {
            field = v
            invalidate()
        }
    var merker = emptyList<Pair<String, Grader>>()
        set(v) {
            field = v
            invalidate()
        }
    var meg: Pair<Grader, Double>? = null
        set(v) {
            field = v
            invalidate()
        }

    fun midten(): Grader = Merkator.fra(midt)

    fun vis(g: Grader, z: Double) {
        midt = Merkator.til(g)
        nivaa = z
        invalidate()
    }

    fun zoom(d: Double) {
        nivaa = (nivaa + d).coerceIn(4.0, 21.0)
        invalidate()
    }

    fun lukk() = arbeid.shutdownNow().let { }

    private val klype = ScaleGestureDetector(
        ctx,
        object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
            override fun onScale(d: ScaleGestureDetector): Boolean {
                zoom(kotlin.math.log2(d.scaleFactor.toDouble()))
                return true
            }
        },
    )

    /** Så mange punkter på skjermen hele verden er. */
    private val verden get() = 256.0 * 2.0.pow(nivaa) * dp / 1.5

    private fun sx(p: Punkt) = (width / 2.0 + (p.x - midt.x) * verden).toFloat()

    private fun sy(p: Punkt) = (height / 2.0 + (p.y - midt.y) * verden).toFloat()

    override fun onDraw(c: Canvas) {
        c.drawColor(Color.rgb(222, 222, 216))
        val z = nivaa.roundToInt().coerceIn(4, 18)
        val terreng = nivaa >= 13.5
        if (terreng) fliser(c, "s", z, skygge)
        if (medKart || !terreng) fliser(c, "t", z, if (terreng) gang else skygge)
        meg?.let { (g, m) ->
            val p = Merkator.til(g)
            pensel.reset()
            pensel.isAntiAlias = true
            pensel.style = Paint.Style.STROKE
            pensel.strokeWidth = 2 * dp
            pensel.color = Color.rgb(23, 105, 213)
            c.drawCircle(sx(p), sy(p), (m * perMeter(g)).toFloat(), pensel)
            prikk(c, sx(p), sy(p), 8 * dp, Color.rgb(23, 105, 213))
        }
        for ((navn, g) in merker) {
            val p = Merkator.til(g)
            prikk(c, sx(p), sy(p), 14 * dp, Color.rgb(156, 31, 124))
            pensel.color = Color.WHITE
            pensel.textSize = 18 * dp
            pensel.isFakeBoldText = true
            pensel.textAlign = Paint.Align.CENTER
            c.drawText(navn, sx(p), sy(p) + 6.5f * dp, pensel)
        }
        // Trådkorset, hvitt under svart så det synes overalt. Midten er åpen
        val x = width / 2f
        val y = height / 2f
        for ((farge, b) in listOf(Color.WHITE to 6f, Color.BLACK to 2.5f)) {
            pensel.reset()
            pensel.color = farge
            pensel.strokeWidth = b * dp
            for ((dx, dy) in listOf(1 to 0, -1 to 0, 0 to 1, 0 to -1)) c.drawLine(x + dx * 5 * dp, y + dy * 5 * dp, x + dx * 30 * dp, y + dy * 30 * dp, pensel)
        }
        pensel.reset()
        pensel.isAntiAlias = true
        pensel.color = Color.BLACK
        pensel.textSize = 12 * dp
        val m = listOf(5, 10, 20, 50, 100, 500, 1000, 5000, 20000, 100000).lastOrNull { it * perMeter(midten()) < width / 3 } ?: 5
        c.drawRect(12 * dp, height - 14 * dp, 12 * dp + (m * perMeter(midten())).toFloat(), height - 11 * dp, pensel)
        c.drawText((if (m < 1000) "$m m" else "${m / 1000} km") + "   © Kartverket", 12 * dp, height - 18 * dp, pensel)
    }

    private fun perMeter(g: Grader) = verden / (2 * Merkator.HALV * kotlin.math.cos(Math.toRadians(g.lat)))

    private fun prikk(c: Canvas, x: Float, y: Float, r: Float, farge: Int) {
        pensel.reset()
        pensel.isAntiAlias = true
        pensel.color = Color.WHITE
        c.drawCircle(x, y, r + 2 * dp, pensel)
        pensel.color = farge
        c.drawCircle(x, y, r, pensel)
    }

    private fun fliser(c: Canvas, lag: String, z: Int, maling: Paint) {
        val n = 1 shl z
        val b = verden / n
        val x0 = floor(midt.x * n - width / 2 / b).toInt().coerceAtLeast(0)
        val y0 = floor(midt.y * n - height / 2 / b).toInt().coerceAtLeast(0)
        val x1 = floor(midt.x * n + width / 2 / b).toInt().coerceAtMost(n - 1)
        val y1 = floor(midt.y * n + height / 2 / b).toInt().coerceAtMost(n - 1)
        for (x in x0..x1) for (y in y0..y1) {
            val v = (width / 2.0 + (x - midt.x * n) * b).toFloat()
            val t = (height / 2.0 + (y - midt.y * n) * b).toFloat()
            val til = RectF(v, t, v + b.toFloat() + 0.5f, t + b.toFloat() + 0.5f)
            val her = flis(lag, z, x, y)
            if (her != null) {
                c.drawBitmap(her, null, til, maling)
                continue
            }
            // Mens den hentes, vises et stykke av en grovere
            for (o in 1..4) {
                val g = minne.get("$lag/${z - o}/${x shr o}/${y shr o}") ?: continue
                val s = g.width shr o
                val fx = (x and (1 shl o) - 1) * s
                val fy = (y and (1 shl o) - 1) * s
                c.drawBitmap(g, Rect(fx, fy, fx + s, fy + s), til, maling)
                break
            }
        }
    }

    private fun flis(lag: String, z: Int, x: Int, y: Int): Bitmap? {
        val navn = "$lag/$z/$x/$y"
        minne.get(navn)?.let { return it }
        if (navn in paaVei || System.currentTimeMillis() - (feilet[navn] ?: 0) < 10_000 || arbeid.isShutdown) return null
        paaVei.add(navn)
        arbeid.execute {
            val b = hent(lag, z, x, y, File(mappe, navn.replace('/', '_')))
            hoved.post {
                paaVei.remove(navn)
                if (b != null) minne.put(navn, b) else feilet[navn] = System.currentTimeMillis()
                invalidate()
            }
        }
        return null
    }

    private fun hent(lag: String, z: Int, x: Int, y: Int, fil: File): Bitmap? {
        if (fil.exists()) BitmapFactory.decodeFile(fil.path)?.let { return paaHvitt(it) }
        val url = if (lag == "t") "https://cache.kartverket.no/v1/wmts/1.0.0/topo/default/webmercator/$z/$y/$x.png"
        else "https://wms.geonorge.no/skwms1/wms.hoyde-dtm-nhm-25833?service=WMS&version=1.3.0&request=GetMap&layers=NHM_DTM_25833:skyggerelieff&styles=&crs=EPSG:3857&format=image/png&width=256&height=256&bbox=" + Merkator.kanter(z, x, y).joinToString(",") { String.format(Locale.ROOT, "%.4f", it) }
        val b = hentBytes(url, "image/png") ?: return null
        val bilde = BitmapFactory.decodeByteArray(b, 0, b.size) ?: return null
        try {
            fil.writeBytes(b)
        } catch (e: IOException) {
            fil.delete() // full telefon. Bildet kan fortsatt vises
        }
        return paaHvitt(bilde)
    }

    /** Utenfor dekningen er flisene gjennomsiktige. Uten hvitt under blir de svarte når kartet legges over terrenget. */
    private fun paaHvitt(b: Bitmap): Bitmap {
        if (!b.hasAlpha()) return b
        val ut = Bitmap.createBitmap(b.width, b.height, Bitmap.Config.ARGB_8888)
        Canvas(ut).apply {
            drawColor(Color.WHITE)
            drawBitmap(b, 0f, 0f, null)
        }
        return ut
    }

    @SuppressLint("ClickableViewAccessibility") // et kart som dras i. Zoom, søk og posisjon er vanlige knapper
    override fun onTouchEvent(e: MotionEvent): Boolean {
        klype.onTouchEvent(e)
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                fingerX = e.x
                fingerY = e.y
                skyver = true
            }
            MotionEvent.ACTION_POINTER_DOWN -> skyver = false // to fingre er zoom
            MotionEvent.ACTION_MOVE -> if (skyver) {
                midt = Punkt((midt.x - (e.x - fingerX) / verden).coerceIn(0.0, 1.0), (midt.y - (e.y - fingerY) / verden).coerceIn(0.0, 1.0))
                fingerX = e.x
                fingerY = e.y
                invalidate()
            }
        }
        return true
    }
}

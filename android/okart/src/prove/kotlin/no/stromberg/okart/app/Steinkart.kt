package no.stromberg.okart.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.RectF
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.TextView
import no.stromberg.okart.posisjon.Plan
import no.stromberg.okart.posisjon.Punkt
import no.stromberg.okart.posisjon.Stein
import no.stromberg.okart.posisjon.Steiner
import no.stromberg.okart.posisjon.Utsnitt
import kotlin.math.hypot

/**
 * Steinene på laserterrenget, rett etter at de er pekt ut. Hver stein har et stort håndtak ved siden av, så fingeren ikke skjuler den.
 * Både der telefonen satte steinen og der løperen flyttet den, blir skrevet i loggen. Bare i prøveutgaven.
 */
class Steinkart : Activity() {
    private var kart: Kartflate? = null
    private var aapnet = 0L
    private var antall = 0
    private lateinit var angre: Button
    private lateinit var glem: Button

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val t = MaalTjeneste.naa ?: return finish()
        val sted = t.sted()
        val alt = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(getColor(R.color.bakgrunn))
        }
        alt.setOnApplyWindowInsetsListener { v, i ->
            if (Build.VERSION.SDK_INT >= 30) i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()).let { v.setPadding(it.left, it.top, it.right, it.bottom) }
            i
        }
        val om = TextView(this).apply {
            textSize = 17f
            setTextColor(getColor(R.color.tekst))
            setPadding(dp(16), dp(12), dp(16), dp(12))
        }
        alt.addView(om)
        setContentView(alt)
        lyseIkoner(resources)
        if (sted == null) {
            om.text = "Telefonen vet ikke hvor du er ennå. Gå tilbake, vent litt og prøv igjen."
            return
        }
        val (plan, her) = sted
        val alle = CheckBox(this).apply {
            text = "Flytt alle fra samme sted"
            textSize = 18f
            minHeight = dp(56)
            setTextColor(getColor(R.color.tekst))
            isChecked = true // feilen er stort sett den samme for alle
        }
        val midt = t.steiner.liste.lastOrNull()?.sted ?: her.p
        val terreng = Terreng.ved(this, plan.fra(midt))
        om.text = if (terreng == null) "Terrenget er ikke hentet for dette stedet. Dra i håndtaket for å flytte en stein." else "Dra i håndtaket til steinen ligger riktig i terrenget."
        val k = Kartflate(this, plan, t.steiner, her.p, midt, terreng) { id, til ->
            val flyttet = if (alle.isChecked) t.steiner.flyttAlle(id, til, SystemClock.elapsedRealtime()) else listOfNotNull(t.steiner.flytt(id, til))
            t.plass(flyttet, if (alle.isChecked) "alle" else "en")
            knappene(t)
        }
        kart = k
        alt.addView(k, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        alt.addView(alle, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { marginStart = dp(12) })
        val rad = LinearLayout(this)
        angre = knapp("Angre") {
            t.plass(t.steiner.angre(), "angret")
            knappene(t)
            k.invalidate()
        }
        glem = knapp("Slutt å rette") {
            t.steiner.glem()
            knappene(t)
        }
        for (b in listOf(knapp("Ny stein her") {
            // Midt på kartet. For telefoner uten ARCore, og når kameraet ikke får det til
            val s = t.steiner.sett(HAAND, "Stein ${t.steiner.liste.size + 1}", k.midten(), her.feil, null, SystemClock.elapsedRealtime(), forHaand = true)
            t.satt(s, 0)
            k.invalidate()
        }, angre, glem)) rad.addView(b, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
        alt.addView(rad)
        alt.addView(knapp("Ferdig", ::finish), LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        knappene(t)
        aapnet = SystemClock.elapsedRealtime()
        antall = t.steiner.liste.count { !it.flyttet }
    }

    /** «Slutt å rette» er bare med når flyttingen også brukes på de neste steinene. */
    private fun knappene(t: MaalTjeneste) {
        angre.isEnabled = t.steiner.kanAngre
        glem.visibility = if (t.steiner.retting == null) View.GONE else View.VISIBLE
    }

    override fun onDestroy() {
        if (isFinishing && aapnet > 0) MaalTjeneste.naa?.kartet(SystemClock.elapsedRealtime() - aapnet, antall)
        super.onDestroy()
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun knapp(t: String, gjor: () -> Unit) = Button(this).apply {
        text = t
        textSize = 16f
        isAllCaps = false
        minHeight = dp(56)
        setOnClickListener { gjor() }
    }

    private companion object {
        const val HAAND = 0 // gruppen for steinene løperen legger ut selv
    }
}

/** Kartet med steinene. Én finger flytter kartet eller et håndtak, og to fingre zoomer. */
@SuppressLint("ViewConstructor") // lages bare her
class Kartflate(ctx: Context, plan: Plan, private val steiner: Steiner, private val her: Punkt, private var midt: Punkt, private val terreng: Pair<Utsnitt, Bitmap>?, private val flyttet: (Int, Punkt) -> Unit) : View(ctx) {
    private val dp = resources.displayMetrics.density
    private var skala = 12f * dp // punkter på skjermen per meter, så skjermen viser rundt 30 meter
    private val terrengMidt = terreng?.let { plan.til(it.first.midt) }
    private var drar: Pair<Int, Punkt>? = null // steinen, og hvor den er nå
    private var fingerX = 0f
    private var fingerY = 0f
    private var skyver = false
    private val pensel = Paint(Paint.ANTI_ALIAS_FLAG)
    private val bildepensel = Paint(Paint.FILTER_BITMAP_FLAG)

    private val zoom = ScaleGestureDetector(
        ctx,
        object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
            override fun onScale(d: ScaleGestureDetector): Boolean {
                skala = (skala * d.scaleFactor).coerceIn(2f * dp, 60f * dp)
                invalidate()
                return true
            }
        },
    )

    fun midten() = midt

    private fun sx(p: Punkt) = width / 2f + ((p.x - midt.x) * skala).toFloat()

    private fun sy(p: Punkt) = height / 2f - ((p.y - midt.y) * skala).toFloat()

    private fun sted(s: Stein) = drar?.takeIf { it.first == s.id }?.second ?: s.sted

    override fun onDraw(c: Canvas) {
        c.drawColor(Color.rgb(222, 222, 216))
        if (terreng != null && terrengMidt != null) {
            val h = (terreng.first.side / 2 * skala).toFloat()
            val x = sx(terrengMidt)
            val y = sy(terrengMidt)
            c.drawBitmap(terreng.second, null, RectF(x - h, y - h, x + h, y + h), bildepensel)
        }
        // Der du er: blå prikk med hvit kant
        prikk(c, sx(her), sy(her), 9 * dp, Color.rgb(23, 105, 213))
        for (s in steiner.liste) {
            val p = sted(s)
            val x = sx(p)
            val y = sy(p)
            // Der telefonen satte den: en liten hul ring med stiplet strek til der den er nå
            if (p != s.satt) {
                strek(Color.rgb(90, 90, 90), 2 * dp, true)
                c.drawLine(sx(s.satt), sy(s.satt), x, y, pensel)
                strek(Color.rgb(90, 90, 90), 2 * dp, false)
                c.drawCircle(sx(s.satt), sy(s.satt), 5 * dp, pensel)
            }
            // Håndtaket ligger under og til høyre, så steinen synes mens du drar
            val hx = x + UNNA * dp
            val hy = y + UNNA * dp
            strek(Color.rgb(156, 31, 124), 3 * dp, false)
            c.drawLine(x, y, hx, hy, pensel)
            prikk(c, hx, hy, 22 * dp, Color.rgb(156, 31, 124))
            strek(Color.WHITE, 3 * dp, false)
            c.drawLine(hx - 9 * dp, hy, hx + 9 * dp, hy, pensel)
            c.drawLine(hx, hy - 9 * dp, hx, hy + 9 * dp, pensel)
            prikk(c, x, y, (if ((s.hoyde ?: 0.0) >= 2) 9 else 6) * dp, Color.BLACK)
            val navn = s.navn + if (s.sikker || s.avstand == null) "" else " ?"
            pensel.reset()
            pensel.isAntiAlias = true
            pensel.textSize = 16 * dp
            pensel.isFakeBoldText = true
            pensel.style = Paint.Style.STROKE
            pensel.strokeWidth = 4 * dp
            pensel.color = Color.WHITE
            c.drawText(navn, x + 12 * dp, y - 10 * dp, pensel)
            pensel.style = Paint.Style.FILL
            pensel.color = Color.BLACK
            c.drawText(navn, x + 12 * dp, y - 10 * dp, pensel)
        }
        pensel.reset()
        pensel.isAntiAlias = true
        pensel.color = Color.BLACK
        pensel.textSize = 12 * dp
        c.drawRect(12 * dp, height - 14 * dp, 12 * dp + 10 * skala, height - 11 * dp, pensel)
        c.drawText(if (terreng == null) "10 m" else "10 m   © Kartverket", 12 * dp, height - 18 * dp, pensel)
    }

    private fun strek(farge: Int, bredde: Float, stiplet: Boolean) {
        pensel.reset()
        pensel.isAntiAlias = true
        pensel.style = Paint.Style.STROKE
        pensel.color = farge
        pensel.strokeWidth = bredde
        if (stiplet) pensel.pathEffect = DashPathEffect(floatArrayOf(6 * dp, 5 * dp), 0f)
    }

    private fun prikk(c: Canvas, x: Float, y: Float, r: Float, farge: Int) {
        pensel.reset()
        pensel.isAntiAlias = true
        pensel.color = Color.WHITE
        c.drawCircle(x, y, r + 2 * dp, pensel)
        pensel.color = farge
        c.drawCircle(x, y, r, pensel)
    }

    @SuppressLint("ClickableViewAccessibility") // et kart som dras i. «Ny stein her» og «Angre» er vanlige knapper
    override fun onTouchEvent(e: MotionEvent): Boolean {
        zoom.onTouchEvent(e)
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                fingerX = e.x
                fingerY = e.y
                val s = steiner.liste.minByOrNull { avstand(it, e) }?.takeIf { avstand(it, e) < 34 * dp }
                drar = s?.let { it.id to it.sted }
                skyver = s == null
                parent.requestDisallowInterceptTouchEvent(true)
            }
            MotionEvent.ACTION_POINTER_DOWN -> {
                drar = null // to fingre er zoom
                skyver = false
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = (e.x - fingerX) / skala
                val dy = (e.y - fingerY) / skala
                fingerX = e.x
                fingerY = e.y
                val d = drar
                if (d != null) drar = d.first to Punkt(d.second.x + dx, d.second.y - dy) else if (skyver) midt = Punkt(midt.x - dx, midt.y + dy)
            }
            MotionEvent.ACTION_UP -> {
                drar?.let { (id, til) -> if (steiner.liste.first { it.id == id }.sted.til(til) > 0.05) flyttet(id, til) }
                drar = null
            }
            MotionEvent.ACTION_CANCEL -> drar = null
        }
        invalidate()
        return true
    }

    private fun avstand(s: Stein, e: MotionEvent) = hypot(sx(s.sted) + UNNA * dp - e.x, sy(s.sted) + UNNA * dp - e.y)

    private companion object {
        const val UNNA = 62 // dp fra steinen til håndtaket
    }
}

package no.stromberg.okart.app

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ClipDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.LayerDrawable
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject

/**
 * Trygg trening når nettsiden ikke kan hentes: barnet har åpnet telefonen i skogen uten dekning. Den viser det samme som siden, uten kartet, og hjelpeknappen virker likt.
 * Hver setning er noe vi vet, ikke noe vi tror.
 */
@SuppressLint("ViewConstructor")
class Tryggskjerm(ctx: Context, private val ord: Ord, private val hjelp: () -> Unit, private val ring: (String) -> Unit) : LinearLayout(ctx) {
    private val dp = { v: Int -> (v * resources.displayMetrics.density).toInt() }
    private val tittel = tekst(30f, true)
    private val under = tekst(21f)
    private val merk = tekst(17f)
    private val bort = tekst(18f)
    private val ringer = Button(ctx)
    private val knapp = Button(ctx)
    private val fyll = ClipDrawable(ColorDrawable(0xFF5E0806.toInt()), Gravity.START, ClipDrawable.HORIZONTAL)
    private val haand = Handler(Looper.getMainLooper())
    private val hold = Hold()
    private var nummer: String? = null

    /** Holder noen inne hjelpeknappen nå? */
    val holder: Boolean get() = hold.holder

    init {
        orientation = VERTICAL
        isClickable = true // trykk skal ikke gå gjennom til siden
        for (t in listOf(tittel, under, merk)) t.gravity = Gravity.CENTER
        val inni = LinearLayout(ctx).apply {
            orientation = VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(20), dp(20), dp(20), dp(20))
            for (v in listOf(tittel, under, ringer, merk)) addView(v, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(14) })
        }
        addView(ScrollView(ctx).apply { isFillViewport = true; addView(inni) }, LayoutParams(MATCH_PARENT, 0, 1f))
        for (v in listOf(knapp, bort)) addView(v, LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { setMargins(dp(14), dp(10), dp(14), dp(12)) })
        ringer.apply {
            text = ord.gi("trygg_ring")
            textSize = 21f
            isAllCaps = false
            minHeight = dp(64)
            backgroundTintList = ColorStateList.valueOf(Color.WHITE)
            setTextColor(MORK)
            setOnClickListener { nummer?.let(ring) }
        }
        bort.text = ord.gi("trygg_bort")
        lagKnappen()
    }

    private fun tekst(storrelse: Float, fet: Boolean = false) = TextView(context).apply { textSize = storrelse; if (fet) setTypeface(typeface, Typeface.BOLD); setLineSpacing(0f, 1.15f) }

    /** Må holdes inne i to sekunder, så den ikke trykkes i lomma. Tiden går uten animasjon, for de kan være slått av på telefonen. */
    @SuppressLint("ClickableViewAccessibility")
    private fun lagKnappen() = knapp.apply {
        text = "${ord.gi("trygg_knapp")}\n${ord.gi("trygg_knapp_hold")}"
        textSize = 24f
        isAllCaps = false
        minHeight = dp(104)
        setTypeface(typeface, Typeface.BOLD)
        setTextColor(Color.WHITE)
        background = LayerDrawable(arrayOf(ColorDrawable(ROD), fyll))
        setOnTouchListener { v, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    hold.ned(e.eventTime) // da fingeren traff, ikke da vi fikk vite det
                    haand.removeCallbacks(fremdrift)
                    haand.post(fremdrift)
                    Proveside.travel(context).let { ms -> if (ms > 0) haand.postDelayed({ Thread.sleep(ms) }, 300) }
                }
                MotionEvent.ACTION_MOVE -> if (e.x < 0 || e.y < 0 || e.x > v.width || e.y > v.height) slippes()
                MotionEvent.ACTION_UP -> {
                    val rop = hold.opp(e.eventTime)
                    slippes()
                    if (rop) hjelp()
                }
                MotionEvent.ACTION_CANCEL -> slippes()
            }
            true
        }
    }

    private val fremdrift = object : Runnable {
        override fun run() {
            if (!hold.holder) return
            val naa = SystemClock.uptimeMillis() // den samme klokka som i hendelsene
            fyll.level = (hold.andel(naa) * 10_000).toInt()
            if (hold.tikk(naa)) {
                slippes()
                hjelp()
            } else {
                haand.postDelayed(this, 30)
            }
        }
    }

    private fun slippes() {
        hold.avbryt()
        fyll.level = 0
    }

    override fun onDetachedFromWindow() {
        slippes()
        super.onDetachedFromWindow()
    }

    fun vis(t: JSONObject) {
        val (a, b) = ord.trygg(t, skjermen = true)
        val hva = t.getString("hva")
        val rop = t.tekst("hjelp")
        val vet = !t.getBoolean("kontakt") || !t.getBoolean("nytt") || t.getInt("folger") == 0
        val (bak, foran) = when {
            rop == "ikke" -> GUL to MORK
            rop == "kommer" -> GRONN to Color.WHITE
            rop != null -> ROD to Color.WHITE
            hva == "send" && vet -> GUL to MORK
            hva == "send" -> LYS to MORK
            else -> PAPIR to MORK
        }
        setBackgroundColor(bak)
        for (v in listOf(tittel, under, merk, bort)) v.setTextColor(foran)
        sett(tittel, a)
        sett(under, b)
        sett(merk, if (rop == "ikke") ord.gi("trygg_prover") else if (rop == "sendt") ord.gi("trygg_ikke_sett") else "")
        nummer = t.tekst("telefon")
        ringer.visibility = if (nummer != null && (rop != null || !t.getBoolean("kontakt") || t.tekst("grunn") in listOf("nei", "fjernet"))) VISIBLE else GONE
        val ute = hva == "send" && rop == null
        if (!ute) slippes()
        knapp.visibility = if (ute) VISIBLE else GONE
        bort.visibility = knapp.visibility
    }

    /** Bare når teksten er ny, så skjermleseren ikke leser den hvert sekund. */
    private fun sett(v: TextView, ny: String) {
        if (v.text.toString() != ny) v.text = ny
        v.visibility = if (ny.isEmpty()) GONE else VISIBLE
    }

    companion object {
        private const val MORK = 0xFF1B1A16.toInt()
        private const val ROD = 0xFFB3130F.toInt()
        private const val GUL = 0xFFFFF3CF.toInt()
        private const val GRONN = 0xFF1D6B36.toInt()
        private const val LYS = 0xFFE6F1EA.toInt()
        private const val PAPIR = 0xFFFFFEFB.toInt()
    }
}

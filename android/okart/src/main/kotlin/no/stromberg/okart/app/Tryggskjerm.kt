package no.stromberg.okart.app

import android.annotation.SuppressLint
import android.app.AlertDialog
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
import android.text.SpannableString
import android.text.style.RelativeSizeSpan
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.accessibility.AccessibilityNodeInfo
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
class Tryggskjerm(ctx: Context, private val ord: Ord, foran: (Boolean) -> Unit, private val hjelp: () -> Unit, private val ring: (String) -> Unit) : LinearLayout(ctx) {
    private val dp = { v: Int -> (v * resources.displayMetrics.density).toInt() }
    private val tittel = tekst(30f, true)
    private val under = tekst(21f)
    private val merk = tekst(17f)
    private val bort = tekst(18f)
    private val ringer = Button(ctx)
    private val knapp = Button(ctx)
    private val fyll = ClipDrawable(ColorDrawable(0xFF5E0806.toInt()), Gravity.START, ClipDrawable.HORIZONTAL)
    private val haand = Handler(Looper.getMainLooper())
    private val tall = Hjelpetall(JSONObject(ctx.assets.open("lyd/hjelp.json").use { it.readBytes().decodeToString() }))
    private val hold = Hold(tall)
    private val lyd = Hjelpelyd(ctx, tall, foran)
    private var beskjed: Pair<String, String>? = null // det som står på knappen når den er sluppet for tidlig
    private var ropte = false // ropet kom fra denne skjermen
    private var forrige: String? = null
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
    }

    private fun tekst(storrelse: Float, fet: Boolean = false) = TextView(context).apply { textSize = storrelse; if (fet) setTypeface(typeface, Typeface.BOLD); setLineSpacing(0f, 1.15f) }

    private fun gi(navn: String) = ord.gi(navn, "sekunder" to tall.sekunder)

    /** Må holdes inne lenge, så den ikke trykkes i lomma. Tiden går uten animasjon, for de kan være slått av på telefonen. Bare den første fingeren teller, og den kan flytte seg litt. */
    @SuppressLint("ClickableViewAccessibility")
    private fun lagKnappen() = knapp.apply {
        textSize = 19f
        isAllCaps = false
        height = dp(150) // den samme høyden hele tiden, så den ikke flytter seg under fingeren
        setTypeface(typeface, Typeface.BOLD)
        setTextColor(Color.WHITE)
        background = LayerDrawable(arrayOf(ColorDrawable(ROD), fyll))
        accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
        setOnTouchListener { v, e ->
            val luft = dp(tall.utenfor)
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    haand.removeCallbacks(ro)
                    beskjed = null
                    hold.ned(e.eventTime) // da fingeren traff, ikke da vi fikk vite det
                    v.keepScreenOn = true
                    lyd.begynn()
                    haand.removeCallbacks(fremdrift)
                    fremdrift.run()
                    Proveside.underveis(context)
                    Proveside.travel(context)?.let { (om, ms) -> haand.postDelayed({ Thread.sleep(ms) }, om) }
                }
                MotionEvent.ACTION_MOVE -> if (e.x < -luft || e.y < -luft || e.x > v.width + luft || e.y > v.height + luft) slutt("sluppet", e.eventTime)
                MotionEvent.ACTION_UP -> if (hold.holder) {
                    val holdt = hold.holdt(e.eventTime)
                    if (hold.opp(e.eventTime)) rop(holdt) else slutt("sluppet", holdt = holdt)
                }
                MotionEvent.ACTION_CANCEL -> slutt("avbrutt", e.eventTime)
            }
            true
        }
        // Skjermleser og tastatur trykker uten å holde. Da er det et spørsmål først
        setOnClickListener { spor() }
        accessibilityDelegate = object : AccessibilityDelegate() {
            override fun onInitializeAccessibilityNodeInfo(host: View, info: AccessibilityNodeInfo) {
                super.onInitializeAccessibilityNodeInfo(host, info)
                info.addAction(AccessibilityNodeInfo.AccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, ord.gi("trygg_uten_hold")))
            }
        }
    }

    private val fremdrift: Runnable = object : Runnable {
        override fun run() {
            if (!hold.holder) return
            val naa = SystemClock.uptimeMillis() // den samme klokka som i hendelsene
            val holdt = hold.holdt(naa)
            if (hold.tikk(naa)) return rop(holdt)
            hold.pip(naa)?.let(lyd::spill)
            fyll.level = (hold.andel(naa) * 10_000).toInt()
            skriv(ord.gi("trygg_knapp_teller", "igjen" to hold.igjen(naa)), gi("trygg_knapp_hold"), 2.2f)
            haand.postDelayed(this, 30)
        }
    }

    /** Den øverste linjen er stor. */
    private fun skriv(stor: String, liten: String, ganger: Float = 1.45f) {
        val t = "$stor\n$liten"
        if (knapp.text.toString() == t) return
        knapp.text = SpannableString(t).apply { setSpan(RelativeSizeSpan(ganger), 0, stor.length, 0) }
    }

    /** Slik knappen er når ingen holder den. */
    private val ro: Runnable = Runnable {
        beskjed = null
        if (!hold.holder) iRo()
    }

    private fun iRo() {
        val (a, b) = beskjed ?: (ord.gi("trygg_knapp") to gi("trygg_knapp_hold"))
        fyll.level = 0
        skriv(a, b)
        if (knapp.contentDescription != "$a. $b") knapp.contentDescription = "$a. $b" // leses opp når det er nytt
    }

    private fun rop(holdt: Long) {
        ferdig(holdt, "rop")
        iRo()
        ropte = true
        hjelp()
    }

    /** Sluppet for tidlig, eller avbrutt av telefonen. Null når det ikke er noe å si. */
    private fun slutt(hvorfor: String?, naar: Long = SystemClock.uptimeMillis(), holdt: Long = hold.holdt(naar)) {
        if (!hold.holder && holdt == 0L) return
        ferdig(holdt, hvorfor ?: "skjult")
        if (hvorfor == null) return iRo()
        beskjed = ord.gi("trygg_$hvorfor") to gi("trygg_${hvorfor}_tekst")
        iRo()
        haand.postDelayed(ro, tall.staar)
    }

    private fun ferdig(holdt: Long, hva: String) {
        hold.avbryt()
        knapp.keepScreenOn = false
        lyd.stopp()
        Log.i("okart", "hjelpeknapp $hva holdt=$holdt")
    }

    /** To bevisste valg i stedet for å holde. «Nei» er valgt fra før. */
    private fun spor() {
        if (hold.holder) return
        val d = AlertDialog.Builder(context).setTitle(ord.gi("trygg_sikker")).setNegativeButton(ord.gi("trygg_sikker_nei"), null)
            .setPositiveButton(ord.gi("trygg_sikker_ja")) { _, _ -> ropte = true; hjelp() }.create()
        d.show()
        for (nr in listOf(AlertDialog.BUTTON_NEGATIVE, AlertDialog.BUTTON_POSITIVE)) d.getButton(nr).isAllCaps = false
        d.getButton(AlertDialog.BUTTON_NEGATIVE).apply {
            isFocusableInTouchMode = true // ellers er ingenting valgt når det siste var et trykk
            isFocusedByDefault = true
            post { requestFocus() } // når vinduet er tegnet
        }
    }

    /** En samtale, varsellisten eller noe annet la seg over. */
    override fun onWindowFocusChanged(hasWindowFocus: Boolean) {
        super.onWindowFocusChanged(hasWindowFocus)
        if (!hasWindowFocus && hold.holder) slutt("avbrutt")
    }

    /** «Sendt» og «ikke sendt» høres én gang for hvert rop. */
    private fun svaret(rop: String?) {
        if (rop == "ikke" && ropte && forrige != "ikke") {
            lyd.svar("ikke")
            ropte = false
        } else if (rop in listOf("sendt", "kommer") && (ropte || forrige in listOf("sender", "ikke"))) {
            lyd.svar("sendt")
            ropte = false
        }
        forrige = rop
    }

    init {
        lagKnappen() // etter at alt den bruker, er laget
        iRo()
    }

    override fun onDetachedFromWindow() {
        slutt(null)
        haand.removeCallbacksAndMessages(null)
        lyd.lukk()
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
        sett(merk, if (rop == "ikke") ord.gi("trygg_prover") else if (rop == "sendt" && t.isNull("mangler")) ord.gi("trygg_ikke_sett") else "")
        nummer = t.tekst("telefon")
        ringer.visibility = if (nummer != null && (rop != null || !t.getBoolean("kontakt") || t.tekst("grunn") in listOf("nei", "fjernet"))) VISIBLE else GONE
        val ute = hva == "send" && rop == null
        if (!ute) slutt(null)
        svaret(rop)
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

package no.stromberg.okart.app

import android.app.Activity
import android.app.NotificationManager
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.StateListDrawable
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.Button
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView

/** Innstillingene for varslene ved postene: lydstyrke, risting, og «Prøv varslene». Går i samme prosess som løpet, så det bare er ett sted som spiller lyd. Åpnes fra ikonet, fra Android sine innstillinger for appen, og fra siden. */
class Varselvalg : Activity() {
    private val motor by lazy { Motor.hent(this) }
    private val ord by lazy { Ord(assets.open("tekster/nb.json").use { it.readBytes().decodeToString() }) }
    private val dp = { v: Int -> (v * resources.displayMetrics.density).toInt() }
    private var visKlokke: () -> Unit = {}

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val inni = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(20), dp(20), dp(20), dp(28)) }
        val legg = { v: View, over: Int -> inni.addView(v, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(over) }) }
        legg(tekst("varselvalg", 26f, true), 0)
        legg(tekst("varselvalg_hvor_lenge", 18f), 10)
        val lett = tekst("varsler_lett", 16f, true)
        val vis = { lett.visibility = if (motor.valgene.lettAaMiste(motor.valg)) View.VISIBLE else View.INVISIBLE }
        legg(tekst("varsler_styrke", 20f, true), 20)
        legg(rad(motor.valgene.lydstyrker.map { it.navn }, "styrke", motor.valg.lyd.navn) { motor.velgLyd(it); vis() }, 8)
        legg(tekst("varsler_risting", 20f, true), 18)
        legg(rad(motor.valgene.ristinger.map { it.navn }, "rist", motor.valg.risting.navn) { motor.velgRisting(it); vis() }, 8)
        legg(lett, 8)
        vis()
        legg(tekst("varsler_klokke", 20f, true), 16)
        val klokkeNei = tekst("varsler_klokke_nei", 16f, true)
        visKlokke = { klokkeNei.visibility = if (motor.valg.klokke && !varslerLov()) View.VISIBLE else View.GONE }
        legg(rad(listOf("av", "paa"), "klokke", if (motor.valg.klokke) "paa" else "av") { motor.velgKlokke(it == "paa"); visKlokke() }, 8)
        legg(tekst("varsler_klokke_om", 16f), 8)
        legg(klokkeNei, 8)
        visKlokke()
        legg(tekst("varsler_prov", 20f, true), 18)
        legg(tekst("varsler_prov_unna", 16f), 6)
        for ((navn, t) in listOf("post" to "varsler_post", "feil" to "varsler_feil", "mål" to "varsler_mal")) legg(knapp(t) { motor.prov(navn) }, 12)
        legg(tekst("varsler_hode", 16f), 18)
        setContentView(ScrollView(this).apply {
            setBackgroundColor(getColor(R.color.bakgrunn))
            addView(inni)
            setOnApplyWindowInsetsListener { v, i ->
                if (Build.VERSION.SDK_INT >= 30) {
                    val k = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                    v.setPadding(k.left, k.top, k.right, k.bottom)
                } else {
                    @Suppress("DEPRECATION")
                    v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom)
                }
                i
            }
        })
        ikonene()
    }

    /** Klokka og ikonene øverst skal kunne leses på lys bakgrunn. */
    private fun ikonene() {
        val lys = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK != Configuration.UI_MODE_NIGHT_YES
        if (Build.VERSION.SDK_INT >= 30) {
            val begge = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.insetsController?.setSystemBarsAppearance(if (lys) begge else 0, begge)
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = if (lys) View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR else 0
        }
    }

    private fun tekst(navn: String, storrelse: Float, fet: Boolean = false) = TextView(this).apply { text = ord.gi(navn); textSize = storrelse; if (fet) setTypeface(typeface, Typeface.BOLD); setTextColor(getColor(R.color.tekst)); setLineSpacing(0f, 1.15f) }

    /** Valgene ved siden av hverandre. Det som er valgt, er fylt. Et trykk på det samme spiller det en gang til. */
    private fun rad(navn: List<String>, slag: String, valgt: String, velg: (String) -> Unit) = RadioGroup(this).apply {
        orientation = LinearLayout.HORIZONTAL
        val hoved = getColor(R.color.hoved)
        for (n in navn) {
            val b = RadioButton(context).apply {
                id = View.generateViewId()
                text = ord.gi("varsler_${slag}_$n")
                buttonDrawable = null
                gravity = Gravity.CENTER
                setTypeface(typeface, Typeface.BOLD)
                setSingleLine()
                setAutoSizeTextTypeUniformWithConfiguration(11, 19, 1, TypedValue.COMPLEX_UNIT_SP)
                setPadding(dp(4), 0, dp(4), 0)
                setTextColor(ColorStateList(arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()), intArrayOf(getColor(R.color.paaHoved), getColor(R.color.tekst))))
                background = StateListDrawable().apply {
                    addState(intArrayOf(android.R.attr.state_checked), GradientDrawable().apply { setColor(hoved); cornerRadius = dp(6).toFloat() })
                    addState(intArrayOf(), GradientDrawable().apply { setStroke(dp(2), hoved); cornerRadius = dp(6).toFloat() })
                }
                setOnClickListener { velg(n) }
            }
            addView(b, RadioGroup.LayoutParams(0, dp(56), 1f).apply { if (n != navn[0]) marginStart = dp(6) })
            if (n == valgt) check(b.id)
        }
    }

    private fun knapp(navn: String, gjor: () -> Unit) = Button(this).apply {
        text = ord.gi(navn)
        textSize = 20f
        isAllCaps = false
        minHeight = dp(60)
        backgroundTintList = ColorStateList.valueOf(getColor(R.color.hoved))
        setTextColor(getColor(R.color.paaHoved))
        setOnClickListener { gjor() }
    }

    /** Et trykk stopper varselet, som ellers i appen. */
    override fun dispatchTouchEvent(e: MotionEvent): Boolean {
        if (e.actionMasked == MotionEvent.ACTION_DOWN) motor.stille("trykk")
        return super.dispatchTouchEvent(e)
    }

    override fun dispatchKeyEvent(e: KeyEvent): Boolean {
        if (e.action == KeyEvent.ACTION_DOWN && (e.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || e.keyCode == KeyEvent.KEYCODE_VOLUME_UP)) motor.stille("lydknapp")
        return super.dispatchKeyEvent(e)
    }

    override fun onResume() {
        super.onResume()
        visKlokke()
    }

    private fun varslerLov(): Boolean {
        val m = getSystemService(NotificationManager::class.java)
        return m.areNotificationsEnabled() && m.getNotificationChannel(Motor.KLOKKE)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    override fun onStop() {
        motor.stille("lukket", bareProve = true)
        super.onStop()
    }
}

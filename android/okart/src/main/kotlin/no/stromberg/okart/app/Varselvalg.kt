package no.stromberg.okart.app

import android.app.Activity
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView

/** Innstillingene for varslene ved postene: «Rolige varsler», og «Prøv varslene». Går i samme prosess som løpet, så det bare er ett sted som spiller lyd. Åpnes fra ikonet, fra Android sine innstillinger for appen, og fra siden. */
class Varselvalg : Activity() {
    private val motor by lazy { Motor.hent(this) }
    private val ord by lazy { Ord(assets.open("tekster/nb.json").use { it.readBytes().decodeToString() }) }
    private val dp = { v: Int -> (v * resources.displayMetrics.density).toInt() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val inni = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(20), dp(20), dp(20), dp(28)) }
        val legg = { v: View, over: Int -> inni.addView(v, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(over) }) }
        legg(tekst("varselvalg", 26f, true), 0)
        legg(tekst("varselvalg_om", 18f), 10)
        legg(Switch(this).apply { text = ord.gi("varsler_rolige"); textSize = 20f; minHeight = dp(56); setTextColor(getColor(R.color.tekst)); isChecked = motor.rolig; setOnCheckedChangeListener { _, ja -> motor.rolig = ja } }, 18)
        legg(tekst("varsler_rolige_om", 16f), 0)
        legg(tekst("varsler_prov", 22f, true), 28)
        legg(tekst("varsler_prov_om", 16f), 6)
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

    override fun onStop() {
        motor.stille("lukket", bareProve = true)
        super.onStop()
    }
}

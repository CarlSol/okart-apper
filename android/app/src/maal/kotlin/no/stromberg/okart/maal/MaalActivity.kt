package no.stromberg.okart.maal

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import no.stromberg.okart.R
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/** Den eneste skjermen: hva du skal gjøre, hvor langt målingen er kommet, og svaret. Den leser det tjenesten har skrevet ned. */
class MaalActivity : Activity() {
    private lateinit var filer: Filer
    private lateinit var telefon: Telefon
    private lateinit var innhold: LinearLayout
    private lateinit var rulle: ScrollView
    private lateinit var plassTilSiden: FrameLayout
    private lateinit var bunn: LinearLayout // den viktigste knappen står alltid nederst, så ingen må rulle for å finne den
    private lateinit var alt: LinearLayout
    private val klokke = Handler(Looper.getMainLooper())
    private var vist = ""
    private var trykket = 0L
    private var spurt = false
    private var regnet: Triple<String, Tall, Stopp?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        filer = Filer(this)
        telefon = Telefon(this)
        innhold = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(24), dp(20), dp(24))
        }
        rulle = ScrollView(this).apply { addView(innhold, MATCH_PARENT, WRAP_CONTENT) }
        plassTilSiden = FrameLayout(this)
        bunn = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), 0, dp(20), dp(12))
        }
        alt = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(getColor(R.color.bakgrunn))
            addView(rulle, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(plassTilSiden, LinearLayout.LayoutParams(MATCH_PARENT, dp(56)))
            addView(bunn, MATCH_PARENT, WRAP_CONTENT)
        }
        plassTilSiden.visibility = View.GONE
        // Fra Android 15 går appen helt ut til kantene. Teksten skal ikke ligge under klokka eller knappene nederst
        alt.setOnApplyWindowInsetsListener { v, i ->
            if (Build.VERSION.SDK_INT >= 30) {
                val k = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                v.setPadding(k.left, k.top, k.right, k.bottom)
            } else {
                @Suppress("DEPRECATION")
                v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom)
            }
            i
        }
        setContentView(alt)
    }

    override fun onResume() {
        super.onResume()
        vist = "" // noe kan være endret i innstillingene
        klokke.post(tikk)
    }

    /** Mørk skjerm om kvelden, større skrift eller en snudd telefon: tegn alt på nytt, men la nettsiden være i fred. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        alt.setBackgroundColor(getColor(R.color.bakgrunn))
        vist = ""
    }

    override fun onPause() {
        klokke.removeCallbacks(tikk)
        super.onPause()
    }

    override fun onDestroy() {
        plassTilSiden.removeAllViews()
        Side.lukk()
        super.onDestroy()
    }

    private val tikk = object : Runnable {
        override fun run() {
            tegn()
            klokke.postDelayed(this, 1000)
        }
    }

    /** Finner ut hva som skal vises, og tegner bare når det er noe nytt. */
    private fun tegn() {
        val t = Tilstand.les(filer.tilstand)
        val nettoppStartet = SystemClock.elapsedRealtime() - trykket < 10_000 && trykket > 0
        val gaar = t != null && (t.fase == Tilstand.LETER || t.fase == Tilstand.GAAR)
        when {
            t == null -> if (nettoppStartet) vis("leter") { leter() } else vis("start ${telefon.maaRettes()} ${harLov()}") { start() }
            gaar && (telefon.maalingenGaar() || nettoppStartet) ->
                if (t.fase == Tilstand.LETER) vis("leter") { leter() } else {
                    val minutter = ((SystemClock.elapsedRealtime() - t.fra) / 60_000).coerceIn(0, t.planlagt / 60_000)
                    vis("gaar $minutter") { underveis(minutter, t.planlagt / 60_000) }
                }
            else -> {
                val (_, tall, stopp) = utregnet(t, gaar)
                val folk = lesSvar()
                if (folk == null && trengerSvar(tall, stopp)) vis("spor") { spor(tall) } else vis("svar ${folk?.first} ${folk?.second}") { visSvar(tall, stopp, folk) }
            }
        }
    }

    private fun vis(hva: String, f: () -> Unit) {
        if (hva == vist) return
        val nySkjerm = hva.substringBefore(' ') != vist.substringBefore(' ')
        vist = hva
        innhold.removeAllViews()
        bunn.removeAllViews()
        f()
        if (nySkjerm) rulle.scrollTo(0, 0)
        if (!hva.startsWith("leter") && !hva.startsWith("gaar")) lukkNettsiden()
    }

    // ---------- skjermene ----------
    private fun start() {
        overskrift("Kan telefonen følge deg med skjermen av?")
        avsnitt("Gå en time med telefonen i lomma, så får du svaret. O-kart trenger å vite det for å pipe når du er ved en post.")
        val feil = telefon.maaRettes()
        if (feil.isNotEmpty()) kort("Rett dette først", feil.joinToString("\n\n"), R.color.usikker)
        kort("Slik gjør du", "1. Gå ut, og trykk «Start måling».\n\n2. Vent til du hører ett langt pip.\n\n3. Slå av skjermen, og legg telefonen i lomma. Gå en tur i en time.\n\n4. Hvert femte minutt piper og rister den to ganger. Tell hvor mange ganger det skjer. Det skal bli 12.\n\n5. Når du hører fire pip oppover, er timen over. Ta fram telefonen, og åpne denne appen.")
        if (spurt && !harLov()) {
            kort("Appen får ikke vite hvor du er", "Trykk på knappen under. Velg «Posisjon», så «Tillat bare mens appen er i bruk», og slå på «Bruk nøyaktig posisjon».", R.color.nei)
            knapp("Åpne innstillingene", hoved = false) { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))) }
        }
        knapp("Prøv signalet", hoved = false) { thread { Signal(this).spill(Signal.POST) } }
        knapp("Start måling", hoved = true) { be() }
        avsnitt("Appen har ikke tilgang til nettet og sender ingenting. Hvor du går, blir ikke lagret.", dempet = true)
    }

    private fun leter() {
        overskrift("Finner ut hvor du er …")
        avsnitt("Stå ute med fri sikt til himmelen. Det kan ta et minutt eller to.\n\nNår du hører ett langt pip, kan du slå av skjermen og legge telefonen i lomma.")
        stoppknapp()
    }

    private fun underveis(minutter: Long, av: Long) {
        overskrift("Målingen er i gang")
        avsnitt("Slå av skjermen nå, og legg telefonen i lomma. Gå en tur.")
        kort("$minutter av $av minutter", "Hvert femte minutt piper og rister telefonen to ganger. Tell hvor mange ganger det skjer.\n\nIkke lad telefonen, og ikke sveip bort appen.")
        stoppknapp()
        avsnitt("Nederst er en liten nettside som teller. Vi måler også hva som skjer med den når skjermen er av.", dempet = true)
    }

    private fun stoppknapp() = knapp("Stopp målingen", hoved = false) {
        AlertDialog.Builder(this).setMessage("Vil du stoppe målingen? Da får du ikke noe svar.").setPositiveButton("Stopp") { _, _ -> startService(Intent(this, MaaleTjeneste::class.java).setAction(MaaleTjeneste.STOPP)) }.setNegativeButton("Fortsett", null).show()
    }

    private fun spor(t: Tall) {
        var lyd: Merket? = null
        var rist: Merket? = null
        overskrift("Timen er over. To spørsmål:")
        fun ferdig() {
            val l = lyd ?: return
            val r = rist ?: return
            filer.svar.writeText("${l.name} ${r.name}")
            tegn()
        }
        valg("Hørte du pipene? Det var ${t.signalerPlanlagt}.") { lyd = it; ferdig() }
        valg("Kjente du at telefonen ristet?") { rist = it; ferdig() }
    }

    private fun visSvar(t: Tall, stopp: Stopp?, folk: Pair<Merket, Merket>?) {
        val d = dom(t, stopp, folk?.first ?: Merket.VET_IKKE, folk?.second ?: Merket.VET_IKKE)
        val farge = when (d.svar) { Svar.JA -> R.color.ja; Svar.NEI -> R.color.nei; else -> R.color.usikker }
        avsnitt("Kan telefonen følge deg med skjermen av?", dempet = true)
        tekst(d.svar.ord, 44f, farge, fet = true)
        tekst(d.hvorfor, 20f, R.color.tekst, fet = false)
        if (d.videre.isNotEmpty()) avsnitt(d.videre)
        val hele = rapport(d, t, folk?.first, folk?.second, telefon.rader())
        lagre(hele, somJson(d, t))
        knapp("Del rapporten", hoved = true) { startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, hele), null)) }
        kort("Dette skjedde", rader(t).joinToString("\n\n") { "${it.first}: ${it.second}" })
        kort("En nettside i bakgrunnen", omNettsiden(t.nettside))
        kort("Telefonen din", telefon.rader().joinToString("\n") { "${it.first}: ${it.second}" })
        knapp("Mål en gang til", hoved = false) {
            filer.slett()
            regnet = null
            trykket = 0
            tegn()
        }
        avsnitt("Stedet er ikke med i rapporten. Appen sender ingenting selv.", dempet = true)
    }

    // ---------- start ----------
    private fun harLov() = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun be() {
        if (harLov()) { begynn(); return }
        AlertDialog.Builder(this)
            .setMessage("Nå spør telefonen om appen får vite hvor du er. Velg «Nøyaktig» og «Når appen er i bruk».\n\nStedet blir på telefonen og lagres ikke.")
            .setPositiveButton("Greit") { _, _ ->
                val alt = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
                if (Build.VERSION.SDK_INT >= 33) alt += Manifest.permission.POST_NOTIFICATIONS
                requestPermissions(alt.toTypedArray(), 1)
            }.show()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        spurt = true
        vist = ""
        if (harLov()) begynn() else tegn()
    }

    /** Lengden kan endres av prøvene i emulator. Ellers er den alltid en time, med signal hvert femte minutt. */
    private fun begynn() {
        filer.slett()
        regnet = null
        trykket = SystemClock.elapsedRealtime()
        plassTilSiden.removeAllViews()
        Side.aapne(this, filer)?.let { plassTilSiden.addView(it, MATCH_PARENT, MATCH_PARENT) }
        plassTilSiden.visibility = View.VISIBLE
        startForegroundService(
            Intent(this, MaaleTjeneste::class.java).setAction(MaaleTjeneste.START)
                .putExtra(MaaleTjeneste.MINUTTER, intent.getIntExtra(MaaleTjeneste.MINUTTER, 60)).putExtra(MaaleTjeneste.HVERT, intent.getIntExtra(MaaleTjeneste.HVERT, 300)),
        )
        tegn()
    }

    private fun lukkNettsiden() {
        if (plassTilSiden.visibility == View.GONE) return
        plassTilSiden.removeAllViews()
        plassTilSiden.visibility = View.GONE
        Side.lukk()
    }

    // ---------- filene ----------
    private fun utregnet(t: Tilstand, borte: Boolean): Triple<String, Tall, Stopp?> {
        val hva = "${t.startet} ${t.fase}"
        regnet?.let { if (it.first == hva) return it }
        val tall = regn(les(filer.tjeneste), les(filer.side))
        return Triple(hva, tall, if (borte) telefon.stopp(t.startet) else null).also { regnet = it }
    }

    private fun les(fil: File): List<Hendelse> = try { lesLogg(fil.readLines()) } catch (e: IOException) { emptyList() }

    private fun lesSvar(): Pair<Merket, Merket>? = try {
        val (a, b) = filer.svar.readText().trim().split(' ')
        Merket.valueOf(a) to Merket.valueOf(b)
    } catch (e: IOException) { null }

    /** Appens egen mappe på delt lager. Der kan den hentes med en kabel, og prøvene i emulator leser den. */
    private fun lagre(rapport: String, json: String) {
        val mappe = getExternalFilesDir(null) ?: return
        try {
            File(mappe, "rapport.txt").writeText(rapport)
            File(mappe, "tall.json").writeText(json)
            if (filer.tjeneste.exists()) filer.tjeneste.copyTo(File(mappe, "tjeneste.txt"), overwrite = true)
            if (filer.side.exists()) filer.side.copyTo(File(mappe, "side.txt"), overwrite = true)
        } catch (e: IOException) {
            // rapporten står på skjermen uansett
        }
    }

    // ---------- byggeklosser ----------
    private fun dp(v: Int) = (v * resources.displayMetrics.density + 0.5f).toInt()

    private fun rad(over: Int = 12) = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(over) }

    private fun tekst(s: String, stor: Float, farge: Int, fet: Boolean) = TextView(this).apply {
        text = s
        textSize = stor
        setTextColor(getColor(farge))
        setLineSpacing(0f, 1.2f)
        if (fet) setTypeface(typeface, Typeface.BOLD)
        innhold.addView(this, rad())
    }

    private fun overskrift(s: String) {
        val t = tekst(s, 26f, R.color.tekst, fet = true)
        if (Build.VERSION.SDK_INT >= 28) t.isAccessibilityHeading = true
    }

    private fun avsnitt(s: String, dempet: Boolean = false) {
        tekst(s, if (dempet) 15f else 18f, if (dempet) R.color.dempet else R.color.tekst, fet = false)
    }

    private fun kort(tittel: String, s: String, farge: Int = R.color.tekst) {
        val flate = GradientDrawable()
        flate.setColor(getColor(R.color.kort))
        flate.setStroke(dp(1), getColor(R.color.dempet) and 0x33FFFFFF)
        flate.cornerRadius = dp(12).toFloat()
        val kort = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(16))
            background = flate
        }
        kort.addView(TextView(this).apply { text = tittel; textSize = 18f; setTextColor(getColor(farge)); setTypeface(typeface, Typeface.BOLD) })
        kort.addView(TextView(this).apply { text = s; textSize = 17f; setTextColor(getColor(R.color.tekst)); setLineSpacing(0f, 1.15f) }, rad(6))
        innhold.addView(kort, rad(16))
    }

    private fun knapp(s: String, hoved: Boolean, f: () -> Unit) {
        val b = Button(this).apply {
            text = s
            textSize = 18f
            isAllCaps = false
            gravity = Gravity.CENTER
            minHeight = dp(if (hoved) 64 else 56)
            backgroundTintList = ColorStateList.valueOf(getColor(if (hoved) R.color.hoved else R.color.kort))
            setTextColor(getColor(if (hoved) R.color.paaHoved else R.color.hoved))
            setOnClickListener { f() }
        }
        val hvor = if (hoved) bunn else innhold
        hvor.addView(b, rad(8))
    }

    /** Ett spørsmål med fire svar. Det valgte får farge. */
    private fun valg(sporsmal: String, f: (Merket) -> Unit) {
        tekst(sporsmal, 20f, R.color.tekst, fet = true)
        val knapper = ArrayList<Button>()
        for (m in Merket.entries) {
            val b = Button(this).apply {
                text = m.ord
                textSize = 18f
                isAllCaps = false
                minHeight = dp(56)
                backgroundTintList = ColorStateList.valueOf(getColor(R.color.kort))
                setTextColor(getColor(R.color.hoved))
                setOnClickListener {
                    for (k in knapper) {
                        k.backgroundTintList = ColorStateList.valueOf(getColor(if (k === this) R.color.hoved else R.color.kort))
                        k.setTextColor(getColor(if (k === this) R.color.paaHoved else R.color.hoved))
                    }
                    f(m)
                }
            }
            knapper += b
            innhold.addView(b, rad(4))
        }
    }
}

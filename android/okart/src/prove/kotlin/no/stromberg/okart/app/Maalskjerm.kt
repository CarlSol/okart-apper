package no.stromberg.okart.app

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.text.method.DigitsKeyListener
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView
import no.stromberg.okart.posisjon.Kjent
import no.stromberg.okart.posisjon.Rapport
import no.stromberg.okart.posisjon.Tur
import java.io.File
import java.io.IOException
import java.util.zip.GZIPOutputStream
import kotlin.concurrent.thread

/** «Mål nøyaktighet»: leder eieren gjennom turen steg for steg, og regner ut resultatet. Bare i prøveutgaven. */
class Maalskjerm : Activity() {
    private val hoved = Handler(Looper.getMainLooper())
    private val husk by lazy { getSharedPreferences("maal", Context.MODE_PRIVATE) }
    private lateinit var alt: LinearLayout
    private var kamera: Kamera? = null
    private var vilHaKamera = false
    private var viser = "" // hva som er tegnet nå, så skjermen bare bygges på nytt når noe er annerledes
    private var tida: TextView? = null
    private var status: TextView? = null
    private var kamerastatus: TextView? = null
    private var resultatet: List<String>? = null
    private var valgt: String? = null // turen som vises, når det ikke er den siste

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        alt = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(20), dp(20), dp(40))
        }
        val rull = ScrollView(this).apply {
            setBackgroundColor(getColor(R.color.bakgrunn))
            addView(alt)
        }
        rull.setOnApplyWindowInsetsListener { v, i ->
            if (Build.VERSION.SDK_INT >= 30) {
                val k = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout() or WindowInsets.Type.ime())
                v.setPadding(k.left, k.top, k.right, k.bottom)
            }
            i
        }
        setContentView(rull)
        lyseIkoner(resources)
    }

    override fun onStart() {
        super.onStart()
        viser = "" // punktene kan være valgt nå
        hoved.post(puls)
    }

    override fun onResume() {
        super.onResume()
        if (vilHaKamera) startKamera(false) // tilbake fra Google Play, der ARCore ble hentet
    }

    override fun onStop() {
        hoved.removeCallbacks(puls)
        stoppKamera()
        super.onStop()
    }

    private val puls = object : Runnable {
        override fun run() {
            hoved.postDelayed(this, 500)
            oppdater()
        }
    }

    // ---------- skjermene ----------
    private fun oppdater() {
        val t = MaalTjeneste.naa
        val n = t?.naa()
        if (t == null && kamera != null) stoppKamera()
        val skal = if (n != null) "steg ${n.nr} ${kamera != null}" else "forside ${resultatet?.size}"
        if (skal != viser) {
            viser = skal
            alt.removeAllViews()
            (alt.parent as ScrollView).scrollTo(0, 0)
            if (t != null && n != null) tegnSteg(t, n) else tegnForside()
        }
        if (n == null) return
        // Hvert femte sekund til det er ti igjen. Da slipper skjermen å tegnes hele tiden
        tida?.si(if (n.igjen == 0L) "Tiden er ute" else n.igjen?.let { ((it + 999) / 1000).let { s -> if (s > 10) (s + 4) / 5 * 5 else s } }?.let { "%d:%02d igjen".format(it / 60, it % 60) } ?: "")
        val alder = n.alder
        status?.si(if (n.feil == null || alder == null) "Leter etter posisjonen …" else if (alder > 5000) "Ingen ny posisjon på ${alder / 1000} sekunder." else "Telefonen sier ± ${Math.round(n.feil)} m, med ${n.satellitter} satellitter.")
        kamerastatus?.si(kamera?.status ?: "")
    }

    /** Bare når noe er nytt, så skjermen og skjermleseren får være i ro. */
    private fun TextView.si(t: String) {
        if (text.toString() != t) text = t
    }

    private fun tegnSteg(t: MaalTjeneste, n: MaalTjeneste.Naa) {
        val s = n.steg
        if (s == null) {
            tekst("Starter …", 26f, true)
            tekst("Blir dette stående lenge, må telefonen startes på nytt. Turene som er målt, ligger trygt.")
            return
        }
        if (n.av > 1) tekst("Steg ${n.nr} av ${n.av}")
        tekst("Nå: ${s.tittel.replaceFirstChar { it.lowercase() }}", 30f, true)
        tekst(s.tekst, 20f)
        tida = tekst("", 40f, true)
        status = tekst("")
        val nr = n.nr
        if (!s.videre) {
            knapp("Stopp og lagre") { AlertDialog.Builder(this).setMessage("Vil du stoppe målingen?").setPositiveButton("Stopp") { _, _ -> t.slutt() }.setNegativeButton("Fortsett", null).show() }
            return
        }
        if (s.sekunder == null) knapp("Jeg er der. Neste") { videre(t, nr) } else knapp("Hopp over dette steget", false) { videre(t, nr) }
        if (kamera != null) {
            kamerastatus = tekst("")
            tekst("Hold telefonen foran deg, så kameraet ser skogen. Det lagrer bare hvor du går, ikke bilder.")
            knapp("Slå av kameraet", false) { stoppKamera() }
        } else if (s.kamera) {
            knapp("Bruk kameraet på veien", false, ::sporKamera)
        }
        knapp("Pek ut steiner", s.slag == "pek") {
            stoppKamera() // bare én kan bruke kameraet om gangen
            startActivity(Intent(this, Steinkamera::class.java))
        }
        if (t.steiner.liste.isNotEmpty()) knapp("Kartet med steinene", false) { startActivity(Intent(this, Steinkart::class.java)) }
        if (s.slag == "omraade") knapp("Hvor fort kan du løpe her?") {
            val ord = arrayOf("Som vanlig", "Litt saktere", "Mye saktere", "Må gå")
            AlertDialog.Builder(this).setTitle("Hvor fort kan du løpe her?").setItems(ord) { _, i -> t.tetthet(s.navn, ord[i]) }.setNegativeButton("Avbryt", null).show()
        }
        val kjente = kjente()
        if (s.slag == "baand") steinfelt((1..4).map { "${s.navn} $it" }, t.filnavn)
        if (kjente.isNotEmpty()) knapp("Jeg står her nå …", false) {
            val navn = kjente.map { it.navn }.toTypedArray()
            AlertDialog.Builder(this).setTitle("Hvilket punkt står du helt inntil?").setItems(navn) { _, i -> t.her(navn[i]) }.setNegativeButton("Avbryt", null).show()
        }
        knapp("Avslutt turen", false) {
            AlertDialog.Builder(this).setMessage("Vil du avslutte turen? Det som er målt, blir tatt vare på.").setPositiveButton("Avslutt") { _, _ -> t.slutt() }.setNegativeButton("Fortsett", null).show()
        }
    }

    /** nr er steget som sto på skjermen. Har tiden gått ut imens, skal ikke trykket hoppe over neste. */
    private fun videre(t: MaalTjeneste, nr: Int) {
        if (t.naa().nr == nr) t.neste()
    }

    private fun tegnForside() {
        tida = null
        status = null
        kamerastatus = null
        tekst("Mål nøyaktighet", 28f, true)
        val alle = filer()
        val turer = alle.filter { !it.name.endsWith(MaalTjeneste.LOGG) }
        val fil = turer.firstOrNull { it.name == valgt } ?: turer.firstOrNull()
        if (fil != null) {
            tekst((if (fil == turer.first()) "Siste tur: " else "Tur: ") + naar(fil), 20f, true)
            val steiner = (husk.getString("steiner ${fil.name}", null) ?: "").split('|').filter { it.isNotEmpty() }
            if (steiner.isNotEmpty()) {
                tekst("Avstandene til steinene, målt med bånd.")
                steinfelt(steiner, fil.name)
            }
            knapp("Regn ut resultatet") { regn(fil) }
            resultatet?.forEach { if (it.startsWith("## ")) tekst(it.drop(3), 20f, true) else tekst(it) }
            tekst("Filen viser hvor du har vært. Den blir på telefonen til du selv lagrer eller deler den. Ikke legg den ut åpent.")
            filknapper(fil, "turen")
        }
        val andre = alle.filter { it != fil }
        if (andre.isNotEmpty()) tekst("Andre turer og logger på denne telefonen (${Build.MODEL})", 20f, true)
        for (f in andre) {
            val logg = f.name.endsWith(MaalTjeneste.LOGG)
            tekst("${if (logg) "Logg" else "Tur"}: ${naar(f)}, ${(f.length() + 500_000) / 1_000_000} MB", 18f, true)
            if (!logg) knapp("Åpne turen", false) {
                valgt = f.name
                resultatet = null
                viser = ""
            }
            filknapper(f, if (logg) "loggen" else "turen")
        }
        tekst("Ny tur", 20f, true)
        val valg = RadioGroup(this)
        for ((navn, alle) in listOf("Bare Gran: fire steiner, omtrent en time" to false, "Åpen, Li og Gran: tolv steiner, omtrent to og en halv time" to true)) {
            valg.addView(RadioButton(this).apply {
                id = View.generateViewId()
                text = navn
                textSize = 18f
                minHeight = dp(56)
                setTextColor(getColor(R.color.tekst))
                isChecked = alle == husk.getBoolean("alle", false)
                setOnClickListener {
                    husk.edit().putBoolean("alle", alle).apply()
                    viser = "" // stedene under er andre
                }
            })
        }
        legg(valg)
        for (s in steder()) {
            val k = kjente().firstOrNull { it.navn == "$s A" }
            val klar = k != null && kjente().any { it.navn == "$s B" }
            tekst(if (!klar) "$s: Velg to sikre punkter, A og B." else if (Terreng.ved(this, k!!.sted) != null) "$s: A og B er valgt, og terrenget er lagret." else "$s: A og B er valgt, men terrenget mangler.")
            knapp(if (klar) "Velg A og B på nytt ($s)" else "Velg A og B på kartet ($s)", !klar) { startActivity(Punktvelger.aapne(this, s)) }
        }
        knapp("Start turen") { start() }
        tekst("Logg til etterregning", 20f, true)
        tekst("Telefonen ligger i ro og logger alt GPS-en ser, helst i 20 minutter. Stedet kan regnes ut på nytt etterpå. En telefon til kan ligge på et kjent punkt i åpent lende samtidig, som målestasjon.")
        knapp("Stå stille og logg", false, ::startLogg)
        tekst("Om", 20f, true)
        tekst("Hver tur logges i en fil på telefonen: posisjonen, satellittene, skritt og lufttrykk. Kameraet brukes bare når du selv slår det på, og ingen bilder lagres. Når du ser på kartet eller søker, får Kartverket vite hvilket område det gjelder. Kart og terreng: © Kartverket, CC BY 4.0.")
        tekst("Denne appen bruker Google Play-tjenester for AR (ARCore), som leveres av Google og er underlagt Googles personvernregler og vilkår.")
        knapp("Google Play-tjenester for AR", false) { aapne("https://play.google.com/store/apps/details?id=com.google.ar.core") }
        knapp("Googles personvernregler", false) { aapne("https://policies.google.com/privacy") }
        knapp("Googles vilkår", false) { aapne("https://policies.google.com/terms") }
    }

    // ---------- start ----------
    /** Stedene på turen som er valgt. */
    private fun steder() = if (husk.getBoolean("alle", false)) listOf("Åpen", "Li", "Gran") else listOf("Gran")

    /** Punktene som er valgt på kartet, for stedene på turen. */
    private fun kjente(): List<Kjent> = (husk.getString("kjente", "") ?: "").lines().mapNotNull(Kjent::les).filter { it.navn.dropLast(2) in steder() }.sortedBy { steder().indexOf(it.navn.dropLast(2)) }

    /** «2026-12-28 1015» til «28.12.2026 kl. 10.15» */
    private fun naar(fil: File): String {
        val n = fil.name
        return if (n.length < 15) n else "${n.substring(8, 10)}.${n.substring(5, 7)}.${n.substring(0, 4)} kl. ${n.substring(11, 13)}.${n.substring(13, 15)}"
    }

    /** Appen sletter aldri en tur av seg selv. Bare her, når noen har svart ja. */
    private fun filknapper(fil: File, hva: String) {
        knapp("Lagre og del $hva", false) { lagre(fil) }
        knapp("Slett $hva", false) {
            AlertDialog.Builder(this).setMessage("Vil du slette $hva fra ${naar(fil)} for godt? Det som er målt med bånd, blir også borte.").setPositiveButton("Slett") { _, _ ->
                fil.delete()
                husk.edit().remove("baand ${fil.name}").remove("ifilen ${fil.name}").remove("steiner ${fil.name}").apply()
                resultatet = null
                viser = ""
            }.setNegativeButton("Behold", null).show()
        }
    }

    /** Alle punktene som er valgt, også for andre steder enn dem på turen. */
    private fun startLogg() {
        if (!lov(::startLogg)) return
        val alle = (husk.getString("kjente", "") ?: "").lines().mapNotNull(Kjent::les)
        val valg = alle.map { it.navn } + listOf("Velg et punkt på kartet", "Et sted jeg ikke vet nøyaktig")
        AlertDialog.Builder(this).setTitle("Hvor ligger telefonen?").setItems(valg.toTypedArray()) { _, i ->
            if (i == alle.size) startActivity(Punktvelger.aapne(this, "Målestasjon", ett = true)) else MaalTjeneste.start(this, Tur.logg(alle.getOrNull(i)?.navn ?: "ukjent sted"), listOfNotNull(alle.getOrNull(i)))
        }.setNegativeButton("Avbryt", null).show()
    }

    private var etterLov: () -> Unit = {}

    /** Har appen lovene den trenger? Ellers spørres det, og gjor kjøres når svaret er ja. */
    private fun lov(gjor: () -> Unit): Boolean {
        val vil = listOfNotNull(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACTIVITY_RECOGNITION.takeIf { Build.VERSION.SDK_INT >= 29 }, Manifest.permission.POST_NOTIFICATIONS.takeIf { Build.VERSION.SDK_INT >= 33 })
        if (har(Manifest.permission.ACCESS_FINE_LOCATION) && (vil.all(::har) || husk.getBoolean("spurt", false))) return true
        husk.edit().putBoolean("spurt", true).apply()
        etterLov = gjor
        requestPermissions(vil.toTypedArray(), LOV)
        return false
    }

    private fun start() {
        val k = kjente()
        val mangler = steder().filter { s -> k.count { it.navn.dropLast(2) == s } < 2 }
        if (mangler.isNotEmpty()) return si("Velg A og B på kartet for ${mangler.joinToString(" og ")} først.")
        if (!lov(::start)) return
        resultatet = null
        valgt = null
        MaalTjeneste.start(this, Tur.lag(k), k)
    }

    private fun har(lov: String) = checkSelfPermission(lov) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (permissions.isEmpty()) return // spørsmålet ble avbrutt
        if (requestCode == LOV) {
            if (har(Manifest.permission.ACCESS_FINE_LOCATION)) etterLov() else si("Appen trenger nøyaktig posisjon for å måle. Gi den lov i innstillingene til telefonen.")
        } else if (requestCode == LOV_KAMERA) {
            if (har(Manifest.permission.CAMERA)) startKamera(true) else si("Turen går fint uten kamera.")
        }
    }

    // ---------- kameraet ----------
    private fun sporKamera() {
        AlertDialog.Builder(this).setTitle("Bruke kameraet?")
            .setMessage("Kameraet måler hvor langt du går. Ingen bilder lagres. Google Play-tjenester for AR gjør målingen, og kan sende opplysninger om bruken til Google. Kameraet bruker mye strøm.")
            .setPositiveButton("Ja") { _, _ -> if (har(Manifest.permission.CAMERA)) startKamera(true) else requestPermissions(arrayOf(Manifest.permission.CAMERA), LOV_KAMERA) }
            .setNegativeButton("Nei", null).show()
    }

    /** spor: Google Play kan spørre om å hente ARCore. Det gjøres bare når noen har trykket. */
    private fun startKamera(spor: Boolean) {
        vilHaKamera = false
        if (kamera != null || MaalTjeneste.naa == null) return
        when (Kamera.klar(this, spor)) {
            Kamera.Klar.JA -> Unit
            Kamera.Klar.HENTES -> {
                vilHaKamera = true
                return
            }
            Kamera.Klar.NEI -> return si("Kameraet kan ikke brukes til dette på denne telefonen. Turen går fint uten.")
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) // kameraet stopper når skjermen går av
        kamera = Kamera(this) { tid, x, y, z, sporer -> MaalTjeneste.naa?.kamera(tid, x, y, z, sporer) }
    }

    private fun stoppKamera() {
        kamera?.slutt()
        kamera = null
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    // ---------- resultatet ----------
    private fun filer() = MaalTjeneste.mappe(this).listFiles().orEmpty().filter { it.name.endsWith(".txt") }.sortedByDescending { it.name }

    /** Avstandene til hver stein i egne felter. De tas vare på mens de skrives. */
    private fun steinfelt(steiner: List<String>, fil: String) {
        tekst("Høyre og venstre er når du står ved A og ser mot B.")
        val skrevet = (husk.getString("baand $fil", "") ?: "").lines().map { l -> l.split(';').map { it.trim() } }.filter { it.size == 4 }.associateBy { it[0] }.toMutableMap()
        fun lagre(navn: String, plass: Int, t: String) {
            val d = (skrevet[navn] ?: listOf(navn, "", "", "")).toMutableList()
            d[plass] = t
            skrevet[navn] = d
            husk.edit().putString("baand $fil", skrevet.values.joinToString("\n") { it.joinToString(";") }).apply()
        }
        fun felt(navn: String, plass: Int, ord: String) = EditText(this).apply {
            setText(skrevet[navn]?.get(plass) ?: "")
            hint = ord
            contentDescription = "$ord, $navn"
            textSize = 19f
            minHeight = dp(56)
            setTextColor(getColor(R.color.tekst))
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            keyListener = DigitsKeyListener.getInstance("0123456789,.") // norske tastaturer har komma
            addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) = Unit
                override fun afterTextChanged(s: Editable?) = lagre(navn, plass, s.toString())
            })
        }
        for (navn in steiner) {
            val sted = navn.substringBeforeLast(' ')
            if (navn.endsWith(" 1")) legg(felt("$sted A-B", 1, "Meter mellom A og B" + if (steder().size > 1) " ($sted)" else ""))
            tekst("Stein ${navn.substringAfterLast(' ')}" + if (steder().size > 1) " (${navn.substringBeforeLast(' ')})" else "", 19f, true)
            val rad = LinearLayout(this)
            for ((plass, fra) in listOf(1 to "A", 2 to "B")) {
                rad.addView(felt(navn, plass, "Meter fra $fra"), LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
            }
            legg(rad)
            val side = RadioGroup(this).apply { orientation = LinearLayout.HORIZONTAL }
            for ((ord, kode) in listOf("Venstre" to "v", "Høyre" to "h")) {
                side.addView(RadioButton(this).apply {
                    id = View.generateViewId()
                    text = ord
                    textSize = 18f
                    minHeight = dp(56)
                    setTextColor(getColor(R.color.tekst))
                    isChecked = skrevet[navn]?.get(3) == kode
                    setOnClickListener { lagre(navn, 3, kode) }
                }, RadioGroup.LayoutParams(0, WRAP_CONTENT, 1f))
            }
            legg(side)
        }
    }

    /** Skriver båndmålene inn i filen til turen, så den har alt. Det siste som står der, gjelder. */
    private fun baandIFilen(fil: File) {
        val b = husk.getString("baand ${fil.name}", "") ?: ""
        if (b.isBlank() || b == husk.getString("ifilen ${fil.name}", null)) return
        try {
            fil.appendText(b.lines().joinToString("") { "\nOkart,0,baand," + it.replace(',', '.').replace(';', ',') } + "\n")
            husk.edit().putString("ifilen ${fil.name}", b).apply()
        } catch (e: IOException) {
            return // full telefon. Målene ligger fortsatt i appen, og det prøves igjen neste gang
        }
    }

    private fun regn(fil: File) {
        resultatet = listOf("Regner …")
        thread {
            baandIFilen(fil)
            val svar = try { fil.useLines { Rapport().les(it).lag() } } catch (e: IOException) { listOf("Filen kan ikke leses.") }
            hoved.post {
                resultatet = svar
                viser = ""
            }
        }
    }

    private fun lagre(fil: File) {
        husk.edit().putString("deler", fil.name).apply() // skjermen kan bli lukket mens løperen velger sted
        val i = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/gzip").putExtra(Intent.EXTRA_TITLE, "O-kart ${Build.MODEL} ${fil.name}.gz")
        @Suppress("DEPRECATION")
        try { startActivityForResult(i, LAGRE) } catch (e: ActivityNotFoundException) { si("Telefonen har ingen app for å lagre filer.") }
    }

    @Deprecated("Den nye måten krever et bibliotek til")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val til = data?.data ?: return
        val fil = File(MaalTjeneste.mappe(this), husk.getString("deler", null) ?: return)
        if (requestCode != LAGRE || resultCode != RESULT_OK) return
        thread {
            baandIFilen(fil)
            val gikk = try { contentResolver.openOutputStream(til)?.use { ut -> GZIPOutputStream(ut).use { z -> fil.inputStream().use { it.copyTo(z) } } } != null } catch (e: IOException) { false }
            hoved.post {
                if (isFinishing) return@post
                if (!gikk) return@post si("Filen ble ikke lagret.")
                AlertDialog.Builder(this).setMessage("Filen er lagret. Vil du dele den også?").setPositiveButton("Del") { _, _ ->
                    startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("application/gzip").putExtra(Intent.EXTRA_STREAM, til).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), null))
                }.setNegativeButton("Nei", null).show()
            }
        }
    }

    // ---------- byggeklosser ----------
    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun legg(v: View) = alt.addView(v, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(12) })

    private fun tekst(t: String, storrelse: Float = 17f, fet: Boolean = false) = TextView(this).apply {
        text = t
        textSize = storrelse
        setTextColor(getColor(R.color.tekst))
        if (fet) setTypeface(typeface, Typeface.BOLD)
    }.also(::legg)

    private fun knapp(t: String, viktig: Boolean = true, gjor: () -> Unit) = Button(this).apply {
        text = t
        textSize = 18f
        isAllCaps = false
        minHeight = dp(56)
        if (viktig) {
            backgroundTintList = ColorStateList.valueOf(getColor(R.color.hoved))
            setTextColor(getColor(R.color.paaHoved))
        }
        setOnClickListener { gjor() }
    }.also(::legg)

    private fun si(t: String) {
        AlertDialog.Builder(this).setMessage(t).setPositiveButton("Greit", null).show()
    }

    private fun aapne(url: String) = try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) } catch (e: ActivityNotFoundException) { si(url) }

    private companion object {
        const val LOV = 11
        const val LOV_KAMERA = 12
        const val LAGRE = 13
    }
}

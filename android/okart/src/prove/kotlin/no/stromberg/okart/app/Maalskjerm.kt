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
import android.text.InputType
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import no.stromberg.okart.posisjon.Baand
import no.stromberg.okart.posisjon.Kjent
import no.stromberg.okart.posisjon.Rapport
import no.stromberg.okart.posisjon.Tur
import no.stromberg.okart.posisjon.Utsnitt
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
    private var deler: File? = null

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
        tida?.si(n.igjen?.let { ((it + 999) / 1000).let { s -> if (s > 10) (s + 4) / 5 * 5 else s } }?.let { "%d:%02d igjen".format(it / 60, it % 60) } ?: "")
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
            return
        }
        tekst("Steg ${n.nr} av ${n.av}")
        tekst("Nå: ${s.tittel.replaceFirstChar { it.lowercase() }}", 30f, true)
        tekst(s.tekst, 20f)
        tida = tekst("", 40f, true)
        status = tekst("")
        val nr = n.nr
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
        val kjente = kjente().first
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
        val fil = filer().firstOrNull()
        if (fil != null) {
            tekst("Siste tur: ${fil.nameWithoutExtension}", 20f, true)
            val steiner = Tur.steiner(kjente().first)
            if (steiner.isNotEmpty()) {
                tekst("Avstandene til steinene. Skriv meter fra A, meter fra B, og h for høyre eller v for venstre. Høyre og venstre er når du står ved A og ser mot B.")
                val f = felt(husk.getString("baand", null) ?: steiner.joinToString("\n") { "$it; ; ; " }, "Avstandene til steinene")
                knapp("Regn ut resultatet") {
                    husk.edit().putString("baand", f.text.toString()).apply()
                    regn(fil, f.text.lines())
                }
            } else {
                knapp("Regn ut resultatet") { regn(fil, emptyList()) }
            }
            resultatet?.forEach { if (it.startsWith("## ")) tekst(it.drop(3), 20f, true) else tekst(it) }
            tekst("Filen viser hvor du har gått. Den blir på telefonen til du selv lagrer eller deler den. Ikke legg den ut åpent.")
            knapp("Lagre og del filen", false) { lagre(fil) }
            knapp("Slett turen", false) {
                AlertDialog.Builder(this).setMessage("Vil du slette denne turen for godt?").setPositiveButton("Slett") { _, _ ->
                    fil.delete()
                    husk.edit().remove("baand").apply()
                    resultatet = null
                    viser = ""
                }.setNegativeButton("Behold", null).show()
            }
        }
        tekst("Ny tur", 20f, true)
        tekst("Punktene du vet nøyaktig hvor er, ett på hver linje: navn; sone; øst; nord. Tallene finner du på Norgeskart. Med to punkter som heter «Gran A» og «Gran B», blir du ledet til fire steiner rundt dem.")
        val f = felt(husk.getString("kjente", "") ?: "", "Kjente punkter")
        knapp("Hent terrenget rundt punktene", false) {
            husk.edit().putString("kjente", f.text.toString()).apply()
            val (k, feil) = kjente()
            if (feil.isNotEmpty()) si("Denne linjen kan ikke leses: ${feil.first()}") else if (k.isEmpty()) si("Skriv inn punktene først.") else hentTerreng(k)
        }
        tekst("Gjør det hjemme, mens du har nett. Bildene kommer fra Kartverket, som da får vite hvilket område du ser på.")
        knapp("Start turen") {
            husk.edit().putString("kjente", f.text.toString()).apply()
            start()
        }
        tekst("Om", 20f, true)
        tekst("Hver tur logges i en fil på telefonen: posisjonen, satellittene, skritt og lufttrykk. Kameraet brukes bare når du selv slår det på, og ingen bilder lagres. Terrenget: © Kartverket, CC BY 4.0.")
        tekst("Denne appen bruker Google Play-tjenester for AR (ARCore), som leveres av Google og er underlagt Googles personvernregler og vilkår.")
        knapp("Google Play-tjenester for AR", false) { aapne("https://play.google.com/store/apps/details?id=com.google.ar.core") }
        knapp("Googles personvernregler", false) { aapne("https://policies.google.com/privacy") }
        knapp("Googles vilkår", false) { aapne("https://policies.google.com/terms") }
    }

    private fun hentTerreng(k: List<Kjent>) {
        val alle = Utsnitt.rundt(k.map { it.sted })
        thread {
            val gikk = alle.count { Terreng.hent(this, it) }
            hoved.post { if (!isFinishing) si(if (gikk == alle.size) "Terrenget er hentet." else "Fikk ikke hentet terrenget. Prøv igjen når du har nett.") }
        }
    }

    // ---------- start ----------
    /** Punktene som kunne leses, og linjene som ikke kunne det. */
    private fun kjente(): Pair<List<Kjent>, List<String>> {
        val linjer = (husk.getString("kjente", "") ?: "").lines().filter { it.isNotBlank() }
        return linjer.mapNotNull(Kjent::les).distinctBy { it.navn } to linjer.filter { Kjent.les(it) == null }
    }

    private fun start() {
        val (k, feil) = kjente()
        if (feil.isNotEmpty()) return si("Denne linjen kan ikke leses: ${feil.first()}")
        val vil = listOfNotNull(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACTIVITY_RECOGNITION.takeIf { Build.VERSION.SDK_INT >= 29 }, Manifest.permission.POST_NOTIFICATIONS.takeIf { Build.VERSION.SDK_INT >= 33 })
        if (!har(Manifest.permission.ACCESS_FINE_LOCATION) || vil.any { !har(it) && !husk.getBoolean("spurt", false) }) {
            husk.edit().putBoolean("spurt", true).apply()
            return requestPermissions(vil.toTypedArray(), LOV)
        }
        val steg = Tur.lag(k).ifEmpty { Tur.enkel(k) }
        resultatet = null
        husk.edit().remove("baand").apply()
        MaalTjeneste.start(this, steg, k)
    }

    private fun har(lov: String) = checkSelfPermission(lov) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (permissions.isEmpty()) return // spørsmålet ble avbrutt
        if (requestCode == LOV) {
            if (har(Manifest.permission.ACCESS_FINE_LOCATION)) start() else si("Appen trenger nøyaktig posisjon for å måle. Gi den lov i innstillingene til telefonen.")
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

    private fun regn(fil: File, linjer: List<String>) {
        val baand = linjer.mapNotNull(Baand::les).toMap()
        resultatet = listOf("Regner …")
        thread {
            val svar = try { fil.useLines { Rapport().les(it).lag(baand) } } catch (e: IOException) { listOf("Filen kan ikke leses.") }
            hoved.post {
                resultatet = svar
                viser = ""
            }
        }
    }

    private fun lagre(fil: File) {
        deler = fil
        val i = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/gzip").putExtra(Intent.EXTRA_TITLE, "O-kart måling ${fil.name}.gz")
        @Suppress("DEPRECATION")
        try { startActivityForResult(i, LAGRE) } catch (e: ActivityNotFoundException) { si("Telefonen har ingen app for å lagre filer.") }
    }

    @Deprecated("Den nye måten krever et bibliotek til")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val til = data?.data ?: return
        val fil = deler ?: filer().firstOrNull() ?: return
        if (requestCode != LAGRE || resultCode != RESULT_OK) return
        thread {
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

    private fun felt(t: String, navn: String) = EditText(this).apply {
        setText(t)
        contentDescription = navn
        textSize = 17f
        setTextColor(getColor(R.color.tekst))
        minLines = 3
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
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

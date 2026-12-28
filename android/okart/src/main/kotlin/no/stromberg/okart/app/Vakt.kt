package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException

/** Lydene vakten bruker. ALARM er den høye, og gjelder ett barn. */
enum class Vaktlyd { ALARM, BORTE, IKKE_SENDT, MINN, IGJEN, SLUTT }

/** Det vakten trenger fra telefonen. */
interface VaktVerden {
    /** Sender teksten uten å vente. Svaret skal til Vakt.svar med det samme nummeret. */
    fun send(nr: Long, billett: String, tekst: String)

    /** Spiller og rister. id er alarmen lyden gjelder. Når den faktisk kunne høres, kalles Vakt.spilt(id). */
    fun lyd(hva: Vaktlyd, id: String?)

    /** Lyden som går, skal slutte. */
    fun stille()

    /** «ja», «lydlos» når alarmer er stengt på telefonen, eller «varsler-nei». */
    fun hores(): String

    /** Noe treneren skal se, er endret. */
    fun endret()

    /** Vakten er over, og alt er slettet. */
    fun slipp(grunn: String)
}

/** Én alarm, slik tjeneren sa det sist. */
class Alarm(val o: JSONObject) {
    val id: String = o.getString("id")
    val slag: String = o.getString("slag")
    val navn: String? = o.tekst("navn")
    val fatt: Boolean = !o.isNull("fatt")
    val lest: Boolean = !o.isNull("lest")
    val leder: Boolean = o.optBoolean("leder")
    private val s: JSONObject? = o.optJSONObject("sett")
    val settTid: Long = s?.optLong("tid") ?: 0L

    /** Noen har svart, eller så har treneren på denne telefonen stoppet lyden. Stopper en annen trener bare lyden, ringer det videre her: barnet har ikke fått svar. */
    val dempet: Boolean = s != null && (!s.isNull("svar") || s.optBoolean("meg"))

    /** Noen har stoppet lyden, men barnet har ikke fått noe svar. */
    val ubesvart: Boolean get() = haster && s != null && s.isNull("svar")

    /** Et barn som venter på svar. En ukjent alarm regnes som en av dem: heller for mye lyd enn for lite. */
    val haster: Boolean get() = slag != "borte" && slag != "ute"

    /** Det treneren kan svare. «sett» stopper bare lyden. */
    val svarene: List<String> get() = if (slag == "hjelp" || slag == "vei") (if (leder) listOf("kommer", "stemmen", "stien") else listOf("kommer")) else listOf("sett")

    /** Tåler et svar der bare id og slag er til å stole på: en alarm skal aldri falle bort fordi noe annet er galt. */
    companion object {
        fun alle(a: JSONArray): List<Alarm> = (0 until a.length()).mapNotNull { i -> try { Alarm(a.getJSONObject(i)) } catch (e: JSONException) { null } }.sortedBy { RANG.indexOf(it.slag).let { r -> if (r < 0) 0 else r } }

        private val RANG = listOf("hjelp", "vei", "borte", "ute")
    }
}

/** Det telefonen husker om vakten, i én fil som byttes i ett. */
class VaktLager(private val mappe: File) {
    private val fil = File(mappe, "okt")

    fun les(): JSONObject? = try { if (fil.exists()) JSONObject(fil.readText()) else null } catch (e: IOException) { null } catch (e: JSONException) { null }

    @Throws(IOException::class)
    fun skriv(o: JSONObject) {
        mappe.mkdirs()
        val ny = File(mappe, "okt.ny")
        FileOutputStream(ny).use {
            it.write(o.toString().toByteArray())
            it.fd.sync()
        }
        bytt(ny, fil)
    }

    fun slett() {
        mappe.deleteRecursively()
    }

    companion object {
        const val NAVN = "vakt"
    }
}

/**
 * Vakten til en trener: får alarmene når skjermen er av. Ren Kotlin uten Android. Alt må kalles fra samme tråd, og tikk() hvert sekund.
 *
 * Det viktigste: stillhet betyr aldri at alt er bra. Har ikke tjeneren svart, sier vakten det, og det treneren trykker, er ikke sendt før tjeneren har svart.
 * Tjeneren avgjør hva som er en alarm. Avtalen står i felles/trygg/les-meg.md.
 */
class Vakt(private val lager: VaktLager, private val klokke: Klokke, private val verden: VaktVerden) {
    private class Trykk(val svar: String, var fra: Long, var sendt: Boolean = false, var sagt: Long = 0L)
    private class Spilt(var forst: Long, var sist: Long)
    private class Underveis(val nr: Long, val fra: Long, val fatt: List<String>, val gjor: Pair<String, Trykk>?)

    private var billett: String? = null
    private var visNavn = false
    private var id = ""
    private var adresse = "/"
    private var provSpilt = false // prøvealarmen kunne høres
    private var hort = false // treneren har hørt prøvealarmen, og sagt det
    private var grunn: String? = null // hvorfor den er over

    private var alarmer = listOf<Alarm>()
    private var ute = 0
    private var andre = 0
    private var om = OM
    private var svarte = 0L // da tjeneren sist svarte, eller 0 når den ikke har gjort det siden appen startet
    private var forskjell = 0L // klokka til tjeneren minus vår
    private val fatt = linkedSetOf<String>() // alarmer som er spilt, men som tjeneren ikke vet om
    private val trykk = linkedMapOf<String, Trykk>()
    private val spilt = HashMap<String, Spilt>()
    private val minnet = HashMap<String, Long>()

    private var underveis: Underveis? = null
    private var nummer = 0L
    private var sistSpurt = 0L
    private var haster = false
    private var feilet = false
    private var borteFra = 0L
    private var sistBorte = 0L
    private var borteStille = false
    private var sistLyd = 0L
    private var hores = "ja"
    private var vist = ""

    init {
        lager.les()?.let { o ->
            try {
                klokke.les(o.getJSONObject("klokke"))
                billett = o.getString("billett")
                visNavn = o.getBoolean("navn")
                id = o.getString("id")
                adresse = o.getString("adresse")
                hort = o.getBoolean("hort")
                alarmer = Alarm.alle(o.getJSONArray("alarmer"))
                o.getJSONArray("fatt").let { a -> for (i in 0 until a.length()) fatt += a.getString(i) }
                o.getJSONObject("trykk").let { t -> for (id in t.keys()) trykk[id] = Trykk(t.getString(id), klokke.naa()) }
                borteFra = klokke.naa()
            } catch (e: JSONException) {
                billett = null
                lager.slett()
                grunn = "gammel" // ødelagt. Treneren må få vite at vakten er av
            }
        }
    }

    /** Går vakten? */
    val gaar: Boolean get() = billett != null

    /** Siden som skal åpnes når treneren trykker på varselet. */
    val sti: String get() = adresse

    /** Vakten på denne telefonen var gått tapt da appen startet. */
    val tapt: Boolean get() = billett == null && grunn != null

    // ---------- det treneren gjør ----------
    @Throws(Nei::class)
    fun start(billett: String, id: String, navn: Boolean, adresse: String) {
        if (!BILLETT.matches(billett) || !ID.matches(id) || !STI.matches(adresse)) throw Nei("ugyldig")
        if (this.billett == billett) { // siden er åpnet på nytt
            visNavn = navn
            this.adresse = adresse
            lagre()
            return meld()
        }
        glem()
        klokke.nullstill()
        this.billett = billett
        this.id = id
        visNavn = navn
        this.adresse = adresse
        borteFra = klokke.naa()
        haster = true
        if (!lagre()) {
            glem()
            throw Nei("fullt")
        }
        tikk()
    }

    fun stopp() {
        verden.stille()
        glem()
        meld()
    }

    /** Spiller alarmen på ekte, så treneren hører den på akkurat denne telefonen. */
    fun prov() {
        provSpilt = false
        sistLyd = klokke.naa()
        verden.lyd(Vaktlyd.ALARM, null)
    }

    /** Telefonen slapp prøvealarmen gjennom. */
    fun provSpilt() {
        provSpilt = true
    }

    /** Treneren trykket «Jeg hørte den». Det teller bare når telefonen faktisk spilte den. */
    @Throws(Nei::class)
    fun bekreft() {
        if (!gaar) throw Nei("finnes-ikke")
        hores = verden.hores()
        if (hores != "ja") throw Nei(hores)
        if (!provSpilt) throw Nei("ugyldig")
        hort = true
        haster = true
        lagre()
        tikk()
    }

    /** Svarer på en alarm. «sett» stopper bare lyden, og kan brukes på alle. */
    @Throws(Nei::class)
    fun trykk(id: String, svar: String) {
        val a = alarmer.find { it.id == id } ?: throw Nei("finnes-ikke")
        if (svar != "sett" && svar !in a.svarene) throw Nei("ugyldig")
        if (svar == "sett" && (a.dempet || trykk[id] != null)) return verden.stille() // skal ikke bytte ut et svar barnet har fått
        trykk[id] = Trykk(svar, klokke.naa())
        minnet.remove(id)
        haster = true
        verden.stille()
        lagre()
        tikk()
    }

    /** Knappen for volum, eller et trykk på skjermen: alt som bråker nå, er sett. Barnet har ikke fått svar, så vakten minner om det. */
    fun stopLyden() {
        verden.stille()
        if (borte(klokke.naa())) borteStille = true
        for (a in alarmer) if (venter(a)) trykk(a.id, "sett")
    }

    /** Lyden til alarmen kunne høres. */
    fun spilt(id: String) {
        if (alarmer.none { it.id == id && !it.fatt } || !fatt.add(id)) return
        haster = true
        lagre()
        tikk()
    }

    /** Telefonen har fått nett igjen. */
    fun nettet() {
        haster = true
        tikk()
    }

    // ---------- det som går ----------
    fun tikk() {
        val billett = billett ?: return
        val naa = klokke.naa()
        underveis?.let { if (naa - it.fra >= VENT_SVAR) svar(it.nr, null, null) }
        if (this.billett == null) return
        val h = verden.hores()
        if (h != hores) {
            hores = h
            haster = true
        }
        val hver = if (feilet || alarmer.any(::venter) || trykk.isNotEmpty()) TETT else om
        if (underveis == null && (haster || naa - sistSpurt >= hver)) sporr(billett, naa)
        lydene(naa)
        meld()
    }

    private fun sporr(billett: String, naa: Long) {
        haster = false
        sistSpurt = naa
        val gjor = trykk.entries.firstOrNull()?.let { it.key to it.value }
        val u = Underveis(++nummer, naa, fatt.toList(), gjor)
        underveis = u
        val o = JSONObject().put("hort", hort).put("hores", hores)
        if (u.fatt.isNotEmpty()) o.put("fatt", JSONArray(u.fatt))
        if (gjor != null) o.put("gjor", JSONObject().put("id", gjor.first).put("svar", gjor.second.svar))
        verden.send(u.nr, billett, o.toString())
    }

    /** Svaret fra tjeneren. status er null når det ikke kom noe. */
    fun svar(nr: Long, status: Int?, tekst: String?) {
        val u = underveis?.takeIf { it.nr == nr } ?: return
        underveis = null
        val naa = klokke.naa()
        val d = try { tekst?.let(::JSONObject) } catch (e: JSONException) { null }
        when {
            status == 401 -> return avslutt("gammel")
            status == 200 && d != null && d.optString("hva") == "slutt" -> return avslutt(d.tekst("grunn") ?: "gammel")
            status == 200 && d != null && d.optString("hva") == "vakt" && d.optJSONArray("alarmer") != null && d.optLong("naa") > 0 -> taSvar(u, d, naa)
            else -> feilet = true // også et hotellnett som svarer 200 med noe annet
        }
        lydene(naa)
        meld()
    }

    private fun taSvar(u: Underveis, d: JSONObject, naa: Long) {
        val varBorte = svarte != 0L && borte(naa)
        feilet = false
        svarte = naa
        forskjell = d.getLong("naa") - naa
        ute = d.optInt("ute")
        andre = d.optInt("andre")
        om = d.optLong("om", OM / 1000).coerceIn(2, 20) * 1000
        val foer = alarmer
        alarmer = Alarm.alle(d.getJSONArray("alarmer"))
        val nei = d.optJSONObject("nei")
        u.gjor?.let { (id, t) ->
            if (nei?.optString("id") == id) { // telefonen til barnet kan ikke lede lenger. Da må treneren velge noe annet
                if (trykk[id] === t) trykk.remove(id)
                spilt.remove(id)
            } else if (trykk[id] === t) trykk.remove(id) // hun kan ha byttet svar imens
        }
        val ider = alarmer.map { it.id }.toSet()
        val borte = foer.any { it.id !in ider }
        for (m in listOf(trykk, spilt, minnet)) m.keys.retainAll(ider)
        fatt.removeAll { id -> alarmer.find { it.id == id }?.fatt != false }
        if (borte || foer.any { f -> venter(f) && alarmer.any { it.id == f.id && it.dempet } }) if (alarmer.none(::venter)) verden.stille() // en annen trener svarte
        if (varBorte) lyd(Vaktlyd.IGJEN, null, naa)
        borteStille = false
        sistBorte = 0L
        if (trykk.isNotEmpty() || fatt.any { it !in u.fatt }) haster = true
        lagre()
    }

    private fun avslutt(hvorfor: String) {
        verden.stille()
        glem()
        grunn = hvorfor
        verden.lyd(Vaktlyd.SLUTT, null)
        verden.slipp(hvorfor)
        meld()
    }

    private fun glem() {
        billett = null
        grunn = null
        hort = false
        provSpilt = false
        alarmer = emptyList()
        for (m in listOf(trykk, spilt, minnet)) m.clear()
        fatt.clear()
        ute = 0
        andre = 0
        om = OM
        svarte = 0L
        underveis = null
        feilet = false
        haster = false
        sistSpurt = 0L
        sistLyd = 0L
        sistBorte = 0L
        borteStille = false
        lager.slett()
    }

    // ---------- lydene ----------
    private fun uten(naa: Long): Long = naa - (if (svarte != 0L) svarte else borteFra)

    private fun borte(naa: Long): Boolean = uten(naa) >= BORTE

    /** Skal denne lage lyd? Et trykk som er på vei, teller, men sies fra om når det ikke kommer fram. */
    private fun venter(a: Alarm): Boolean = !a.dempet && trykk[a.id] == null

    /** Barnet har ikke fått svar, selv om en trener har sett alarmen. */
    private fun ubesvart(a: Alarm): Boolean = a.ubesvart && a.dempet && trykk[a.id].let { it == null || it.svar == "sett" }

    /** Høyst én lyd om gangen. Det som er verst å ikke vite, kommer først. */
    private fun lydene(naa: Long) {
        if (!gaar) return
        if (uten(naa) >= BORTE_LYD && !borteStille && (sistBorte == 0L || naa - sistBorte >= BORTE_IGJEN)) {
            sistBorte = naa
            return lyd(Vaktlyd.BORTE, null, naa)
        }
        alarmer.find { venter(it) && spilt[it.id] == null }?.let { if (naa - sistLyd >= KORT) return alarm(it, naa) }
        if (naa - sistLyd < LANG) return
        for ((id, t) in trykk) if (naa - t.fra >= IKKE_SENDT && (t.sagt == 0L || naa - t.sagt >= HVERT_MINUTT)) {
            t.sagt = naa
            return lyd(Vaktlyd.IKKE_SENDT, id, naa)
        }
        alarmer.filter(::venter).filter { a -> spilt[a.id]?.let { naa - it.sist >= mellom(a, it, naa) } == true }.minByOrNull { spilt.getValue(it.id).sist }?.let { return alarm(it, naa) }
        alarmer.find { ubesvart(it) && naa + forskjell - it.settTid >= HVERT_MINUTT && naa - (minnet[it.id] ?: 0L) >= HVERT_MINUTT }?.let {
            minnet[it.id] = naa
            lyd(Vaktlyd.MINN, it.id, naa)
        }
    }

    private fun mellom(a: Alarm, s: Spilt, naa: Long): Long = if (!a.haster) SJELDEN else if (naa - s.forst < HVERT_MINUTT) OFTE else SENERE

    private fun alarm(a: Alarm, naa: Long) {
        spilt.getOrPut(a.id) { Spilt(naa, naa) }.sist = naa
        lyd(Vaktlyd.ALARM, a.id, naa)
    }

    private fun lyd(hva: Vaktlyd, id: String?, naa: Long) {
        sistLyd = naa
        verden.lyd(hva, id)
    }

    // ---------- det treneren ser ----------
    fun tilstand(): JSONObject {
        val naa = klokke.naa()
        val nul = JSONObject.NULL
        return JSONObject()
            .put("hva", if (!gaar) (if (grunn != null) "slutt" else "av") else if (svarte == 0L || borte(naa)) "borte" else "vakt")
            .put("grunn", grunn ?: nul)
            .put("id", if (gaar) id else nul)
            .put("svarFor", if (svarte != 0L) naa - svarte else nul)
            .put("ute", ute)
            .put("andre", andre)
            .put("prov", hort)
            .put("hores", hores)
            .put("navn", visNavn)
            .put("alarmer", JSONArray(alarmer.map { a -> JSONObject(a.o.toString()).put("sender", trykk[a.id]?.svar ?: nul).put("ubesvart", ubesvart(a)) }))
    }

    private fun meld() {
        val t = tilstand().apply { remove("svarFor") }.toString()
        if (t == vist) return
        vist = t
        verden.endret()
    }

    private fun lagre(): Boolean = try {
        lager.skriv(
            JSONObject().put("billett", billett).put("id", id).put("navn", visNavn).put("adresse", adresse).put("hort", hort).put("alarmer", JSONArray(alarmer.map { it.o })).put("fatt", JSONArray(fatt.toList()))
                .put("trykk", JSONObject().also { for ((id, t) in trykk) it.put(id, t.svar) }).put("klokke", klokke.lagres()),
        )
        true
    } catch (e: IOException) {
        false
    }

    companion object {
        const val OM = 10_000L // ms mellom to spørsmål
        const val TETT = 5_000L // når noe venter
        const val VENT_SVAR = 8_000L
        const val BORTE = 30_000L // uten svar før teksten sier fra
        const val BORTE_LYD = 60_000L
        const val BORTE_IGJEN = 120_000L
        const val OFTE = 8_000L // alarmen fra et barn det første minuttet
        const val SENERE = 30_000L
        const val SJELDEN = 300_000L // mistet kontakt, og langt utenfor
        const val IKKE_SENDT = 15_000L // etter et trykk som ikke har kommet fram
        const val HVERT_MINUTT = 60_000L
        private const val KORT = 2_000L // en ny alarm kan avbryte en annen lyd
        private const val LANG = 7_000L
        private val BILLETT = Regex("v[0-9a-z-]{20,120}")
        private val STI = Regex("/trygg/trener(?:[?#/][^\\s\\\\]{0,300})?")
        private val ID = Regex("[0-9]{1,15}")
    }
}

/** Det varselet viser: tittel, tekst, og alarmen knappene gjelder. */
class Vaktvarsel(val tittel: String, val tekst: String, val alarm: String?, val svar: List<String>, val haster: Boolean)

/** Navnet står bare der når treneren har valgt det, for varselet synes på en låst skjerm. kl lager et klokkeslett av ms siden 1970. */
fun Ord.vakt(t: JSONObject, naa: Long, kl: (Long) -> String): Vaktvarsel {
    fun enkel(tittel: String, tekst: String, haster: Boolean = false) = Vaktvarsel(tittel, tekst, null, emptyList(), haster)
    val hva = t.getString("hva")
    if (hva == "slutt" || hva == "av") return enkel(gi("vakt_slutt"), gi(if (t.tekst("grunn") == "ferdig") "vakt_slutt_ferdig" else "vakt_slutt_annet"))
    val svarte = t.tall("svarFor")?.let { kl(naa - it) }
    val borte = if (hva != "borte") null else if (svarte == null) gi("vakt_starter") else gi("vakt_borte_tekst", "kl" to svarte)
    val alle = t.getJSONArray("alarmer").let { a -> (0 until a.length()).map { a.getJSONObject(it) } }.map { it to Alarm(it) }
    val sender = alle.filter { (o, a) -> !a.dempet && !o.isNull("sender") }
    val venter = alle.filter { (o, a) -> !a.dempet && o.isNull("sender") }
    val ubesvart = alle.filter { (o, _) -> o.getBoolean("ubesvart") }
    val (o, a) = (venter + ubesvart + sender).firstOrNull() ?: return when {
        borte != null -> enkel(gi("vakt_borte"), borte, svarte != null)
        t.getString("hores") != "ja" -> enkel(gi("vakt_lydlos"), gi("vakt_lydlos_tekst"), true)
        else -> enkel(gi("vakt_paa", "ute" to t.getInt("ute")), listOfNotNull(if (!t.getBoolean("prov")) gi("vakt_prov") else null, if (t.getInt("andre") == 0) gi("vakt_alene") else null, svarte?.let { gi("vakt_sjekket", "kl" to it) }).joinToString(" "))
    }
    val stoppet = ubesvart.any { it.first === o }
    val underveis = !stoppet && sender.any { it.first === o }
    val tittel = if (stoppet) "vakt_ubesvart" else mapOf("hjelp" to "vakt_hjelp", "vei" to "vakt_vei", "borte" to "vakt_mistet", "ute" to "vakt_ute")[a.slag] ?: "vakt_ukjent"
    val barn = a.navn?.takeIf { t.getBoolean("navn") } ?: gi("vakt_barn").let { if (tittel in listOf("vakt_mistet", "vakt_ukjent", "vakt_ubesvart")) it.replaceFirstChar(Char::lowercase) else it }
    val flere = (venter + ubesvart).map { it.second.id }.distinct().size - 1
    return Vaktvarsel(
        gi(tittel, "barn" to barn),
        listOfNotNull(gi(if (stoppet) "vakt_ubesvart_tekst" else if (underveis) "vakt_sender" else if (a.haster) "vakt_vent" else "vakt_gjelder"), if (flere > 0) gi("vakt_flere", "antall" to flere) else null, borte).joinToString(" "),
        a.id,
        if (underveis) emptyList() else a.svarene,
        true,
    )
}

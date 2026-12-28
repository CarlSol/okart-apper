package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.util.TreeMap
import kotlin.math.cos
import kotlin.math.hypot

/** Hvor hardt GPS-en skal lete. SPAR er når barnet står stille. */
enum class Leting { AV, SPAR, FULL }

/** Det Trygg trening trenger fra telefonen. */
interface TryggVerden {
    /** null når telefonen får vite hvor den er, ellers «posisjon-nei», «posisjon-av» eller «varsler-nei». */
    fun stengt(): String?

    /** Batteriet i prosent. */
    fun batteri(): Int?

    /** Begynner å gå i forgrunnen, med et varsel som synes. Usann når telefonen ikke gir lov. */
    fun folg(): Boolean

    /** Treningen er slutt, og alt er slettet. */
    fun slipp(grunn: String)

    /** Usann når telefonen ikke gir lov. */
    fun leting(hva: Leting): Boolean

    /** Sender teksten til tjeneren uten å vente. Svaret skal til Trygg.svar med det samme nummeret. */
    fun send(nr: Long, sti: String, billett: String?, tekst: String)

    /** Rister: «sendt» når tjeneren har hjelpen, og «kommer» når en trener er på vei. */
    fun rist(navn: String)

    /** Noe barnet skal se, er endret. */
    fun endret()
}

/**
 * Telefonen til et barn på Trygg trening: blir med på en kode, sender hvor den er, og tar vare på det som ikke kom fram.
 * Ren Kotlin uten Android. Alt må kalles fra samme tråd, og tikk() hvert sekund. Avtalen står i felles/trygg/les-meg.md.
 *
 * Det viktigste: ingenting er sendt før tjeneren har svart.
 */
class Trygg(private val lager: TryggLager, private val klokke: Klokke, private val verden: TryggVerden) {
    /** Det som skal tåle at appen stoppes. */
    private class Okt(val billett: String, var svar: JSONObject) {
        var n = 0L
        var h = 0L // når barnet holdt inne hjelpeknappen, eller 0
        var kvittert = false // tjeneren har svart med det samme tallet
        var sistSvar = 0L
        var hvilFra = 0L
        val hva: String get() = svar.getString("hva")
    }

    private class Underveis(val nr: Long, val fra: Long, val m: Melding?)

    private var okt: Okt? = null
    private var ko = TreeMap<Long, Melding>()
    private var slutt: JSONObject? = null

    // Kallet som er på vei
    private var underveis: Underveis? = null
    private var nummer = 0L
    private var blir: ((String?) -> Unit)? = null
    private var feilet = false
    private var sistForsok = 0L
    private var nyesteForst = true

    // Stedene
    private val punkter = mutableListOf<Sted>()
    private var siste: Sted? = null
    private var anker: Sted? = null
    private var sistLagt = 0L
    private var sistSted = 0L // det nyeste stedet tjeneren har
    private var leter = Leting.AV
    private var letForsok = 0L

    private var sistLaget = 0L
    private var haster = false
    private var vist = ""
    private var savnet: String? = null // det barnet sist fikk vite at det mangler

    /** Posisjonen er slått av, eller appen får ikke bruke den. */
    var nektet = false

    init {
        try {
            lager.okt()?.let { o ->
                klokke.les(o.getJSONObject("klokke"))
                okt = Okt(o.getString("billett"), o.getJSONObject("svar")).apply {
                    n = o.getLong("n")
                    h = o.getLong("h")
                    kvittert = o.getBoolean("kvittert")
                    sistSvar = o.getLong("sistSvar")
                    hvilFra = o.getLong("hvilFra")
                }
                ko = lager.koen()
                okt?.let { if (ko.isNotEmpty()) it.n = maxOf(it.n, ko.lastKey()) } // ble den drept rett etter at en melding ble lagt i køen, skal ikke den neste få det samme nummeret
                // Stedene som ikke rakk å komme i en melding før appen ble stoppet. Ble den stoppet mellom de to, ligger de alt i køen
                val alt = ko.values.flatMap { it.p }.maxOfOrNull { it.tid } ?: 0L
                punkter += lager.steder().filter { it.tid > alt && klokke.naa() - it.tid in 0..KO_VARER }
            }
        } catch (e: JSONException) {
            okt = null
            lager.slettAlt(null) // ødelagt. Da må koden skrives på nytt
        }
        slutt = lager.slutt()
    }

    /** Går det en trening på telefonen? */
    val gaar: Boolean get() = okt != null

    /** Må tikk() kalles? */
    val iGang: Boolean get() = okt != null || blir != null

    private val hva: String get() = okt?.hva ?: if (slutt != null) "slutt" else "kode"

    // ---------- det barnet gjør ----------
    /** Blir med på en trening. svar får null når det gikk, ellers et av ordene i felles/trygg/bro.json. */
    fun bli(kode: String, svar: (String?) -> Unit) {
        if (!KODE.matches(kode)) return svar("ugyldig")
        if (okt != null || blir != null) return svar("i-gang")
        verden.stengt()?.let { return svar(it) }
        klokke.nullstill()
        blir = svar
        kall("ny", null, JSONObject().put("kode", kode).toString(), null)
    }

    private fun blittMed(status: Int?, d: JSONObject?) {
        val ferdig = blir ?: return
        blir = null
        val billett = d?.optString("billett").orEmpty()
        val s = d?.optJSONObject("svar")
        if (status != 200 || !BILLETT.matches(billett) || s == null || !riktig(s)) return ferdig(mapOf(404 to "kode", 429 to "mange", 503 to "stengt")[status] ?: "nett")
        glemStedene()
        ko.clear()
        lager.slettAlt(null)
        slutt = null
        feilet = false
        sistLaget = klokke.naa()
        okt = Okt(billett, s)
        if (!lagre()) {
            okt = null
            lager.slettAlt(null)
            return ferdig("fullt")
        }
        if (!verden.folg()) {
            okt = null
            lager.slettAlt(null)
            return ferdig("posisjon-nei")
        }
        taSvar(s)
        ferdig(null)
        meld()
    }

    /** Barnet har holdt inne hjelpeknappen. */
    @Throws(Nei::class)
    fun hjelp() {
        val o = okt ?: throw Nei("finnes-ikke")
        if (o.hva != "send") throw Nei("ugyldig")
        if (o.h != 0L) return
        o.h = klokke.naa()
        o.kvittert = false
        feilet = false
        haster = true
        lagre()
        if (underveis?.m?.h == 0L) underveis = null // den som er på vei, blir liggende i køen. Hjelpen skal ikke vente på den
        tikk()
    }

    /** Barnet har sett at treningen er slutt. */
    fun lukk() {
        if (okt != null) return
        slutt = null
        lager.slettAlt(null)
    }

    // ---------- hvor telefonen er ----------
    /** Et sted fra GPS-en, med tiden fra klokka her. Tas bare vare på mens treneren har koblet telefonen til barnet, og høyst hvert femte sekund. */
    fun sted(p: Sted) {
        val o = okt ?: return
        siste = p
        nektet = false
        if (o.hva != "send") return
        if (anker?.let { meter(it, p) <= RO } != true) anker = p
        if (p.tid - sistLagt < TETTEST) return
        if (sistLagt == 0L) haster = true // det første stedet skal fram med en gang
        sistLagt = p.tid
        punkter += p
        try { lager.leggSted(p) } catch (e: IOException) { return } // full telefon. Det ligger fortsatt i minnet
    }

    private fun glemStedene() {
        punkter.clear()
        lager.glemSteder()
        siste = null
        anker = null
        sistLagt = 0L
        sistSted = 0L
    }

    private val stille: Boolean get() = siste?.let { s -> anker?.let { s.tid - it.tid > STILLE } } == true

    private fun gps(naa: Long): String {
        val s = siste
        return if (nektet) "av" else if (s == null || naa - s.tid > BORTE) "borte" else if (s.feil > GROV) "grov" else "god"
    }

    private fun let(naa: Long) {
        val o = okt
        val skal = when {
            o == null || o.hva == "hvil" -> Leting.AV
            o.hva == "send" && o.h == 0L && stille && gps(naa) == "god" && sekunder(o, "om") > FORT -> Leting.SPAR
            else -> Leting.FULL
        }
        val igjen = naa - letForsok >= LET_IGJEN
        if (if (skal == leter) !nektet || !igjen else nektet && skal != Leting.AV && !igjen) return // et nei fra telefonen prøves igjen, men ikke hvert sekund
        letForsok = naa
        if (verden.leting(skal)) leter = skal else nektet = true
    }

    // ---------- sendingen ----------
    fun tikk() {
        val naa = klokke.naa()
        underveis?.let { if (naa - it.fra >= VENT_SVAR) svar(it.nr, null, null) }
        rydd()
        okt?.let { o ->
            val hver = sekunder(o, if (stille) "stille" else "om").let { if (o.h != 0L) minOf(it, FORT) else it } * 1000
            val ny = haster || naa - sistLaget >= hver
            if (underveis == null) {
                if (ny) nyMelding(o, naa)
                if (ny || !feilet || naa - sistForsok >= IGJEN) tom()
            }
        }
        let(naa)
        meld()
    }

    private fun nyMelding(o: Okt, naa: Long) {
        haster = false
        sistLaget = naa
        nyesteForst = true
        if (o.hva != "send") fjern { true } // mens den venter, er det bare den siste som betyr noe
        do {
            val p = punkter.take(MANGE)
            legg(Melding(++o.n, p.firstOrNull()?.let { minOf(it.tid, naa) } ?: naa, p, verden.batteri(), gps(naa), o.h)) // stedene kan være fra før appen ble stoppet, og slettes når de er for gamle
            punkter.subList(0, p.size).clear()
        } while (punkter.isNotEmpty())
        lager.glemSteder()
        lagre() // nummeret må være lagret før det brukes, så det aldri brukes to ganger
    }

    private fun legg(m: Melding) {
        ko[m.n] = m
        try { lager.legg(m) } catch (e: IOException) { return } // full telefon. Den ligger fortsatt i minnet
    }

    private fun fjern(hvilke: (Melding) -> Boolean) {
        for (m in ko.values.filter(hvilke)) {
            ko.remove(m.n)
            lager.fjern(m.n)
        }
    }

    /** Den nyeste først, så treneren med en gang ser hvor barnet er. Så resten fra den eldste, én i sekundet, så tjeneren aldri sier at det blir for mange. */
    private fun tom() {
        val o = okt ?: return
        val m = (if (nyesteForst) ko.lastEntry() else ko.firstEntry())?.value ?: return
        nyesteForst = false
        sistForsok = klokke.naa()
        kall("send", o.billett, m.sendes(sistForsok, ko.size - 1), m)
    }

    private fun kall(sti: String, billett: String?, tekst: String, m: Melding?) {
        val u = Underveis(++nummer, klokke.naa(), m)
        underveis = u
        verden.send(u.nr, sti, billett, tekst)
    }

    /** Svaret fra tjeneren. status er null når det ikke kom noe. Et svar vi har sluttet å vente på, teller ikke. */
    fun svar(nr: Long, status: Int?, tekst: String?) {
        val u = underveis?.takeIf { it.nr == nr } ?: return
        underveis = null
        val d = try { tekst?.let(::JSONObject) } catch (e: JSONException) { null }
        if (u.m == null) blittMed(status, d) else sendt(u.m, status, d)
        let(klokke.naa())
        meld()
    }

    private fun sendt(m: Melding, status: Int?, d: JSONObject?) {
        val o = okt ?: return
        when {
            status == 200 && d != null && riktig(d) && d.optLong("fikk") == m.n -> {
                fjern { it.n == m.n }
                feilet = false
                if (d.getString("hva") == "send") m.p.lastOrNull()?.let { sistSted = maxOf(sistSted, it.tid) }
                taSvar(d)
            }
            status == 401 -> avslutt("gammel")
            status == 413 && m.p.size > 1 -> {
                fjern { it.n == m.n }
                for (del in m.p.chunked((m.p.size + 1) / 2)) legg(Melding(++o.n, m.laget, del, m.b, m.g, m.h))
                nyesteForst = true
                lagre()
            }
            status == 400 || status == 413 -> {
                fjern { it.n == m.n } // kan ikke leses. Den blir ikke bedre av å sendes igjen
                feilet = true
            }
            else -> {
                feilet = true
                nyesteForst = true // sistForsok er da vi begynte, så et kall som hang i åtte sekunder, prøves igjen med en gang
            }
        }
    }

    /** Er det et svar fra tjeneren vår, og ikke fra et hotellnett? */
    private fun riktig(d: JSONObject): Boolean = when (d.optString("hva")) {
        "slutt" -> true
        "vent", "send", "hvil" -> d.has("hjelp") && d.optInt("om") > 0 && d.optInt("stille") > 0
        else -> false
    }

    private fun taSvar(d: JSONObject) {
        val o = okt ?: return
        val naa = klokke.naa()
        if (d.getString("hva") == "slutt") return avslutt(d.optString("grunn"))
        val hjelp = d.optJSONObject("hjelp")
        if (o.h != 0L) {
            if (hjelp != null && hjelp.optLong("id") == o.h) {
                if (!o.kvittert) verden.rist("sendt")
                o.kvittert = true
                if (sett(d) && !sett(o.svar)) verden.rist("kommer")
            } else if (hjelp == null && o.kvittert) { // treneren er ferdig med hjelpen
                o.h = 0
                o.kvittert = false
            }
        }
        if (d.getString("hva") != "send") {
            glemStedene()
            fjern { it.p.isNotEmpty() }
        }
        o.hvilFra = if (d.getString("hva") != "hvil") 0 else if (o.hvilFra != 0L) o.hvilFra else naa
        if (d.isNull("telefon")) d.put("telefon", o.svar.opt("telefon") ?: JSONObject.NULL)
        o.svar = d
        o.sistSvar = naa
        lagre()
    }

    private fun sett(d: JSONObject) = d.optJSONObject("hjelp")?.isNull("sett") == false

    private fun sekunder(o: Okt, navn: String): Long = o.svar.optLong(navn, 20).coerceIn(1, 120)

    /** Telefonen har fått nett igjen. */
    fun nettet() {
        sistForsok = 0
        tikk()
    }

    /** Appen er åpnet, eller får bruke posisjonen igjen. */
    fun vekket() {
        letForsok = 0
        haster = true
        tikk()
    }

    // ---------- når det er slutt ----------
    /** Det som er for gammelt, skal ikke ligge på telefonen, heller ikke når den aldri får nett igjen. */
    private fun rydd() {
        val naa = klokke.naa()
        slutt?.let { if (naa - it.optLong("tid") !in 0..SLUTT_SYNES) lukk() }
        val o = okt ?: return
        fjern { naa - it.laget > KO_VARER }
        if (o.hvilFra != 0L && naa - o.hvilFra > HVIL_VARER) avslutt("ferdig")
        else if (o.h == 0L && naa - o.sistSvar > GLEMT) avslutt("gammel")
    }

    private fun avslutt(grunn: String) {
        val o = okt ?: return
        val s = JSONObject().put("grunn", if (grunn in GRUNNER) grunn else "gammel").put("tid", klokke.naa())
        slutt = s
        okt = null
        ko.clear()
        glemStedene()
        haster = false
        feilet = false
        lager.slettAlt(s)
        let(klokke.naa())
        verden.slipp(s.getString("grunn"))
    }

    // ---------- det barnet ser ----------
    /** null, «sender», «ikke», «sendt» eller «kommer». Er barnet inne, er det ikke noe å hjelpe med, men ropet er ikke glemt hvis treneren trykket feil. */
    private fun ropet(naa: Long): String? {
        val o = okt?.takeIf { it.h != 0L && it.hva != "hvil" } ?: return null
        return if (o.kvittert) { if (sett(o.svar)) "kommer" else "sendt" } else if (feilet || naa - o.h > VENT_SVAR) "ikke" else "sender"
    }

    /** Ett minutt etter et rop: «fatt» når ingen trener har fått det, «svar» når ingen har svart. null når alt er som det skal, og når tjeneren ikke sier noe om det. */
    private fun mangler(naa: Long): String? {
        val o = okt?.takeIf { it.h != 0L && it.kvittert && it.hva == "send" && naa - it.h >= MANGLER } ?: return null
        val h = o.svar.optJSONObject("hjelp")?.takeIf { it.has("fatt") && it.isNull("sett") } ?: return null
        return if (h.isNull("fatt")) "fatt" else "svar"
    }

    /** Slik siden og varselet får det. Feltene er forklart i felles/trygg/les-meg.md. */
    fun tilstand(): JSONObject {
        val naa = klokke.naa()
        val o = okt
        val s = o?.svar
        val nul = JSONObject.NULL
        return JSONObject()
            .put("hva", hva)
            .put("grunn", if (o == null) slutt?.optString("grunn") ?: nul else nul)
            .put("navn", s?.tekst("navn") ?: nul)
            .put("barn", s?.tekst("barn") ?: nul)
            .put("folger", s?.optInt("folger") ?: 0)
            .put("ser", s?.optJSONArray("ser") ?: JSONArray())
            .put("hjelp", ropet(naa) ?: nul)
            .put("mangler", mangler(naa) ?: nul)
            .put("vakt", s?.tall("vakt") ?: nul)
            .put("telefon", s?.tekst("telefon") ?: nul)
            .put("kart", s?.optBoolean("kart") ?: false)
            .put("kontakt", o != null && naa - o.sistSvar < KONTAKT)
            .put("svarFor", o?.let { naa - it.sistSvar } ?: nul)
            .put("nytt", o != null && naa - sistSted < NYTT)
            .put("gps", o?.let { gps(naa) } ?: nul)
            .put("venter", ko.size)
            .put("billett", o?.billett ?: nul)
    }

    private fun meld() {
        val t = tilstand().apply { for (k in listOf("svarFor", "venter")) remove(k) }.toString()
        if (t == vist) return
        val m = mangler(klokke.naa())
        if (m != null && m != savnet) verden.rist("mangler")
        savnet = m
        vist = t
        verden.endret()
    }

    private fun lagre(): Boolean {
        val o = okt ?: return true
        return try {
            lager.skrivOkt(
                JSONObject().put("billett", o.billett).put("svar", o.svar).put("n", o.n).put("h", o.h).put("kvittert", o.kvittert)
                    .put("sistSvar", o.sistSvar).put("hvilFra", o.hvilFra).put("klokke", klokke.lagres()),
            )
            true
        } catch (e: IOException) {
            false
        }
    }

    companion object {
        const val VENT_SVAR = 8_000L // ms vi venter på et svar
        const val IGJEN = 5_000L // ms til neste forsøk
        const val MANGLER = 60_000L // ms fra ropet til barnet får vite at ingen har svart
        const val KONTAKT = 60_000L // ms uten svar før skjermen sier fra
        const val NYTT = 90_000L // så gammelt kan det siste stedet hos tjeneren være når det står at treneren ser barnet
        const val BORTE = 30_000L // ms uten en måling
        const val GROV = 25 // meter
        const val STILLE = 60_000L
        const val RO = 15.0 // meter
        const val TETTEST = 5_000L // ms mellom to steder
        const val FORT = 10L // sekunder mellom meldingene når barnet trenger hjelp
        const val MANGE = 120 // steder i en melding
        const val LET_IGJEN = 10_000L
        const val KO_VARER = 2 * 3_600_000L
        const val HVIL_VARER = 11 * 60_000L // tjeneren slutter etter ti minutter. Det siste er til å få svaret
        const val GLEMT = 24 * 3_600_000L // uten et eneste svar. En trening varer aldri lenger, og da er billetten død
        const val SLUTT_SYNES = 10 * 60_000L
        private val KODE = Regex("\\d{6}")
        private val BILLETT = Regex("b[0-9a-z-]{20,120}")
        private val GRUNNER = listOf("ferdig", "nei", "fjernet", "gammel")

        /** Meter mellom to steder. Nøyaktig nok på korte avstander. */
        fun meter(a: Sted, b: Sted): Double = hypot(b.lat - a.lat, (b.lon - a.lon) * cos(Math.toRadians(a.lat))) * 111_195
    }
}

/** Tittel og tekst til varselet og skjermen. skjermen: med navnene på foresatte, som ikke skal stå på en låst telefon, og med det som hører til knappene. */
fun Ord.trygg(t: JSONObject, skjermen: Boolean = false): Pair<String, String> {
    val ser = t.getJSONArray("ser").let { a -> (0 until a.length()).map { a.getString(it) } }
    val hvem = if (ser.isEmpty()) null else if (!skjermen) gi("trygg_foresatte") else if (ser.size == 1) ser[0] else "${ser.dropLast(1).joinToString(", ")} og ${ser.last()}"
    val hjelp = t.tekst("hjelp")
    return when {
        t.getString("hva") == "slutt" -> t.getString("grunn").let { g -> if (g == "nei" || g == "fjernet") gi("trygg_$g") to gi("trygg_${g}_tekst") else gi("trygg_ferdig") to gi("trygg_ferdig_tekst") }
        hjelp != null -> gi(t.tekst("mangler")?.let { "trygg_mangler_$it" } ?: "trygg_hjelp_$hjelp") to gi(if ((hjelp == "ikke" || t.tekst("mangler") != null) && skjermen && t.tekst("telefon") != null) "trygg_ikke_tekst" else "trygg_bli") // «Ring treneren» står bare der knappen er
        t.getString("hva") == "hvil" -> gi("trygg_inne") to gi("trygg_inne_tekst")
        t.getString("hva") == "vent" -> gi("trygg_navn", "navn" to t.tekst("navn").orEmpty()) to gi(if (t.getString("gps") == "av") "trygg_av" else if (t.getBoolean("kontakt")) "trygg_navn_tekst" else "trygg_vent_borte")
        !t.getBoolean("kontakt") -> gi("trygg_borte") to gi("trygg_ser_ikke")
        t.getString("gps") == "av" -> gi("trygg_av") to gi("trygg_av_tekst")
        !t.getBoolean("nytt") -> gi("trygg_leter") to gi("trygg_ser_ikke")
        t.getInt("folger") > 0 -> gi("trygg_ser") to (hvem?.let { gi("trygg_ser_og", "hvem" to it) } ?: gi("trygg_ser_tekst"))
        t.tall("vakt") != null -> gi("trygg_sender") to gi(if (t.getLong("vakt") > 0) "trygg_vakt_tekst" else "trygg_ingen_tekst")
        else -> gi("trygg_sender") to (hvem?.let { gi("trygg_sender_og", "hvem" to it) } ?: gi("trygg_sender_tekst"))
    }
}

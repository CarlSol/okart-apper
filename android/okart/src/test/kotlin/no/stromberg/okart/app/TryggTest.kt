package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

private const val T0 = 1_766_660_400_000L
private const val BILLETT = "b7-0000prove0000prove0000pro0-00000000000000000000000000000abc"

private fun les(fil: String) = JSONObject(File("../../felles/$fil").readText())

private fun JSONArray.alle(): List<Any> = (0 until length()).map { get(it) }

/** En liksom-tjener som gjør det avtalen sier. Den har sin egen klokke, som alltid går riktig. */
private class Tjener(private val naa: () -> Long) {
    var koblet = false
    var hvor = "ute"
    var slutt: String? = null
    var folger = 1
    var hjelp: JSONObject? = null
    var sett = false
    val rop = mutableListOf<Long>()
    val ferdige = mutableSetOf<Long>()
    val fikk = mutableListOf<JSONObject>()
    val steder = sortedMapOf<Long, Sted>() // tiden er rettet til klokka her
    private val numre = mutableSetOf<Long>()
    private var rett: Long? = null

    fun svar(sti: String, billett: String?, inn: JSONObject): Pair<Int, JSONObject> {
        if (sti == "ny") {
            if (inn.getString("kode") != "135790") return 404 to JSONObject().put("feil", "gal")
            return 200 to JSONObject().put("billett", BILLETT).put("svar", bilde(0, 0))
        }
        if (billett != BILLETT) return 401 to JSONObject().put("feil", "falsk")
        fikk += inn
        val v = naa() - inn.getLong("naa")
        rett = minOf(rett ?: v, v)
        val h = inn.getLong("h")
        if (koblet && hvor == "ute" && slutt == null) {
            if (numre.add(inn.getLong("n"))) inn.getJSONArray("p").alle().map { Sted.fra(it as JSONArray) }.forEach { steder[it.tid + rett!!] = it }
            if (h != 0L && h !in ferdige && hjelp == null) {
                rop += h
                hjelp = JSONObject().put("id", h)
            }
        }
        return 200 to bilde(inn.getLong("n"), h)
    }

    fun ferdigMedHjelpen() {
        hjelp?.let { ferdige += it.getLong("id") }
        hjelp = null
        sett = false
    }

    private fun bilde(n: Long, h: Long): JSONObject {
        slutt?.let { return JSONObject().put("hva", "slutt").put("grunn", it).put("fikk", n).put("naa", naa()) }
        val hva = if (!koblet) "vent" else if (hvor == "ute") "send" else "hvil"
        val (om, stille) = if (hva == "vent") 3 to 3 else if (hva == "hvil") 20 to 20 else if (hjelp != null) 10 to 10 else 20 to 45
        val hj = hjelp?.takeIf { hva == "send" }?.let { JSONObject().put("id", if (h in rop) h else it.getLong("id")).put("sett", if (sett) naa() else JSONObject.NULL).also { h -> if (hjelp!!.has("fatt")) h.put("fatt", hjelp!!.get("fatt")) }.put("navn", if (sett) "Berit" else JSONObject.NULL) }
        return JSONObject().put("hva", hva).put("fikk", n).put("naa", naa()).put("om", om).put("stille", stille).put("navn", "Gul 3").put("barn", if (koblet) "Ulv" else JSONObject.NULL).put("folger", folger)
            .put("ser", JSONArray(if (hva == "send") listOf("Far") else emptyList<String>())).put("hjelp", hj ?: JSONObject.NULL).put("telefon", if (koblet) "+47 000 00" else JSONObject.NULL).put("kart", koblet)
    }
}

class TryggTest {
    @get:Rule
    val mappe = TemporaryFolder()

    /** Telefonen: klokkene, GPS-en og nettet. */
    private inner class Prove : TryggVerden {
        var ekte = T0 // tiden slik den er
        var skjev = 0L // så mye går klokka på telefonen feil
        var slaattPaa = T0 - 5_000_000
        var oppstart = 4
        val klokke get() = Klokke({ ekte + skjev }, { ekte - slaattPaa }, { oppstart })

        var stengt: String? = null
        var gir = true
        var harLov = true
        var nett = "ja" // «nei»: når ikke fram. «taus»: når fram, men svaret blir borte. «henger»: ingenting skjer. Ellers et tall: tjeneren svarer det
        val tjener = Tjener { ekte }
        val sendt = mutableListOf<JSONObject>()
        val svar = ArrayDeque<() -> Unit>()
        val slutt = mutableListOf<String>()
        val rist = mutableListOf<String>()
        var leter = Leting.AV
        val letet = mutableListOf<Leting>()
        lateinit var trygg: Trygg

        override fun stengt() = stengt
        override fun batteri() = 71
        override fun folg() = gir
        override fun slipp(grunn: String) { slutt += grunn }
        override fun leting(hva: Leting): Boolean {
            if (hva != Leting.AV && !harLov) return false
            leter = hva
            letet += hva
            return true
        }
        override fun rist(navn: String) { rist += navn }
        override fun endret() = Unit
        override fun send(nr: Long, sti: String, billett: String?, tekst: String) {
            val inn = JSONObject(tekst)
            if (sti == "send") sendt += inn
            val ut: Pair<Int?, String?>? = when (nett) {
                "ja" -> tjener.svar(sti, billett, inn).let { it.first to it.second.toString() }
                "nei" -> null to null
                "taus" -> tjener.svar(sti, billett, inn).let { null to null }
                "hotell" -> 200 to "<html>Logg inn</html>"
                "annet" -> 200 to "{}"
                "henger" -> null
                else -> nett.toInt() to "{\"feil\":\"x\"}"
            }
            if (ut != null) svar.addLast { trygg.svar(nr, ut.first, ut.second) }
        }
    }

    private val v = Prove()
    private lateinit var klokka: Klokke
    private var gaatt = 0.0 // meter barnet har gått

    @Before
    fun start() = begynn()

    /** Appen starter, med bare det som ligger på telefonen. */
    private fun begynn() {
        v.svar.clear()
        v.leter = Leting.AV
        klokka = v.klokke
        v.trygg = Trygg(TryggLager(File(mappe.root, "trygg")), klokka, v)
    }

    private fun svarene() { while (v.svar.isNotEmpty()) v.svar.removeFirst()() }

    /** Så mange sekunder går. fart er meter i sekundet. */
    private fun gaa(sekunder: Int, fart: Double = 2.0, gps: Boolean = true) = repeat(sekunder) {
        v.ekte += 1000
        gaatt += fart
        if (gps && v.leter != Leting.AV && (v.leter == Leting.FULL || (v.ekte / 1000) % 20 == 0L)) v.trygg.sted(Sted(naa(), 65.117 + gaatt / 111_195, -27.479, 8))
        v.trygg.tikk()
        svarene()
    }

    private fun naa(): Long = klokka.naa()

    private fun bli(kode: String = "135790"): String? {
        var ut: String? = "ingen svar"
        v.trygg.bli(kode) { ut = it }
        svarene()
        return ut
    }

    private fun ute() {
        assertNull(bli())
        v.tjener.koblet = true
        gaa(5)
        assertEquals("send", stand("hva"))
    }

    private fun stand(felt: String): Any? = v.trygg.tilstand().get(felt).takeIf { it != JSONObject.NULL }

    private fun filer(): List<String> = File(mappe.root, "trygg").walk().filter { it.isFile }.map { it.name }.toList()

    private fun form(eksempel: Any, svar: Any?, sted: String) {
        if (eksempel == JSONObject.NULL || svar == JSONObject.NULL) return
        when (eksempel) {
            is JSONObject -> {
                assertEquals(sted, eksempel.keys().asSequence().toSet(), (svar as JSONObject).keys().asSequence().toSet())
                for (k in eksempel.keys()) form(eksempel.get(k), svar.get(k), "$sted.$k")
            }
            is JSONArray -> assertTrue(sted, svar is JSONArray)
            is Number -> assertTrue("$sted: $svar", svar is Number)
            else -> assertEquals(sted, eksempel.javaClass, svar!!.javaClass)
        }
    }

    // ---------- avtalen ----------
    @Test
    fun `meldingene og svarene har samme form som i avtalen`() {
        val kall = les("trygg/tjener.json").getJSONArray("kall").alle().map { it as JSONObject }.associateBy { it.getString("navn") }
        fun send(navn: String): JSONObject {
            val k = kall.getValue(navn)
            val fikk = k.getJSONObject("inn").getLong("n")
            // Kjør til appen er ved det samme nummeret, og gi den svaret fra eksemplet
            var svarte = false
            val test = object : TryggVerden by v {
                override fun send(nr: Long, sti: String, billett: String?, tekst: String) {
                    form(k.getJSONObject("inn"), JSONObject(tekst), navn)
                    svarte = true
                    v.svar.addLast { v.trygg.svar(nr, k.getInt("status"), k.getJSONObject("svar").toString()) }
                }
            }
            val okt = JSONObject().put("billett", BILLETT).put("svar", kall.getValue("sender").getJSONObject("svar")).put("n", fikk - 1).put("h", k.getJSONObject("inn").getLong("h")).put("kvittert", false)
                .put("sistSvar", T0).put("hvilFra", 0).put("klokke", v.klokke.lagres())
            File(mappe.root, "trygg").deleteRecursively()
            TryggLager(File(mappe.root, "trygg")).skrivOkt(okt)
            v.trygg = Trygg(TryggLager(File(mappe.root, "trygg")), v.klokke, test)
            v.trygg.tikk()
            svarene()
            assertTrue(navn, svarte)
            return v.trygg.tilstand()
        }
        assertEquals("vent", send("venter").getString("hva"))
        assertEquals("Ulv", send("sender").getString("barn"))
        assertEquals("sendt", send("hjelp").getString("hjelp"))
        assertEquals("kommer", send("en trener kommer").getString("hjelp"))
        assertTrue("Uten kvittering for vårt eget rop er det ikke sendt", send("ferdig med hjelpen").getString("hjelp") != "sendt")
        assertEquals("hvil", send("inne").getString("hva"))
        assertEquals("nei", send("slutt").getString("grunn"))
        assertEquals("gammel", send("ikke en ekte billett").getString("grunn"))
        for ((navn, feil) in listOf("gal kode" to "kode", "for mange koder" to "mange", "delen er av" to "stengt")) {
            v.trygg.lukk()
            v.nett = kall.getValue(navn).getInt("status").toString()
            begynn()
            v.trygg.lukk()
            assertEquals(feil, bli())
            assertEquals("Ingenting er lagret når $navn", emptyList<String>(), filer())
        }
    }

    @Test
    fun `svarene til siden har samme form som i broen`() {
        val bro = les("trygg/bro.json")
        val ord = bro.getJSONObject("ord")
        val eksempel = (bro.getJSONArray("kall").get(1) as JSONObject).getJSONObject("svar").getJSONObject("data")
        fun prov() = v.trygg.tilstand().let { t ->
            form(eksempel, t, "tilstand")
            for (k in ord.keys()) if (!t.isNull(k)) assertTrue("$k ${t.get(k)}", t.get(k) in ord.getJSONArray(k).alle())
        }
        prov()
        ute()
        prov()
        v.trygg.hjelp()
        prov()
        v.tjener.slutt = "ferdig"
        gaa(12)
        prov()
        v.trygg.lukk()
        assertEquals("kode", stand("hva"))
        assertTrue("trygg" in Bro.KAN)
    }

    @Test
    fun `svarer ingen trener på ett minutt, får barnet vite det, og det skiller mellom ikke fått og ikke svart`() {
        val ord = Ord(File("../../felles/tekster/nb.json").readText())
        ute()
        v.trygg.hjelp()
        gaa(70)
        assertNull("En tjener som ikke sier noe om det, gir ingen ny påstand", stand("mangler"))
        v.tjener.hjelp!!.put("fatt", JSONObject.NULL)
        v.rist.clear()
        gaa(12)
        assertEquals("fatt", stand("mangler"))
        assertEquals("Treneren har ikke fått beskjeden ennå" to "Bli der du er. Ring treneren.", ord.trygg(v.trygg.tilstand(), true))
        v.tjener.hjelp!!.put("fatt", v.ekte)
        gaa(12)
        assertEquals("svar", stand("mangler"))
        assertEquals("Treneren har ikke svart ennå", ord.trygg(v.trygg.tilstand()).first)
        assertEquals("Rister én gang for hver", listOf("mangler", "mangler"), v.rist)
        v.tjener.sett = true
        gaa(12)
        assertNull(stand("mangler"))
        assertEquals("kommer", stand("hjelp"))
    }

    // ---------- det vanlige ----------
    @Test
    fun `fra kode til sending, og ingen steder før treneren har koblet telefonen`() {
        assertEquals("ugyldig", bli("12345"))
        assertEquals("ugyldig", bli("13579a"))
        assertEquals("kode", bli("000000"))
        v.nett = "nei"
        assertEquals("nett", bli())
        v.nett = "ja"
        v.stengt = "posisjon-nei"
        assertEquals("posisjon-nei", bli())
        v.stengt = null
        v.gir = false
        assertEquals("posisjon-nei", bli())
        assertEquals("Får den ikke gå i forgrunnen, ligger ingenting igjen", emptyList<String>(), filer())
        v.gir = true
        assertNull(bli())
        assertEquals("i-gang", bli())
        gaa(20)
        assertTrue(v.sendt.size >= 5 && v.sendt.all { it.getJSONArray("p").length() == 0 })
        v.tjener.koblet = true
        gaa(5)
        assertEquals(1, v.tjener.steder.size)
        assertEquals("Det første stedet kommer med en gang", true, stand("nytt"))
        v.sendt.clear()
        gaa(60)
        assertEquals(3, v.sendt.size)
        assertTrue(v.sendt.all { it.getJSONArray("p").length() in 3..5 })
        val tider = v.tjener.steder.keys.toList()
        assertTrue("Minst fem sekunder mellom stedene", tider.zipWithNext().all { (a, b) -> b - a in 5000..6000 })
        assertEquals("Numrene er 1, 2, 3 …", (1L..v.tjener.fikk.size).toList(), v.tjener.fikk.map { it.getLong("n") })
    }

    @Test
    fun `står barnet stille, sender og måler telefonen sjeldnere, og aldri når det trenger hjelp`() {
        ute()
        gaa(80, fart = 0.0)
        assertEquals(Leting.SPAR, v.leter)
        v.sendt.clear()
        gaa(180, fart = 0.0)
        assertTrue("${v.sendt.size}", v.sendt.size in 4..5)
        assertEquals("Et barn i ro ser ikke ut som en telefon uten GPS", "god", stand("gps"))
        assertEquals(true, stand("nytt"))
        gaa(45)
        assertEquals("Full fart igjen når barnet går", Leting.FULL, v.leter)
        gaa(80, fart = 0.0)
        assertEquals(Leting.SPAR, v.leter)
        v.trygg.hjelp()
        gaa(2, fart = 0.0)
        assertEquals(Leting.FULL, v.leter)
    }

    // ---------- uten dekning ----------
    @Test
    fun `ti minutter uten dekning, og appen drept midt i`() {
        ute()
        gaa(30)
        v.nett = "nei"
        gaa(35)
        assertEquals(true, stand("kontakt"))
        gaa(30)
        assertEquals("Etter ett minutt sier skjermen fra", false, stand("kontakt"))
        gaa(235)
        val ko = stand("venter") as Int
        assertTrue("$ko", ko >= 14)
        begynn()
        assertFalse(klokka.omstartet)
        assertEquals("Køen er der når appen starter igjen", ko, stand("venter"))
        assertEquals("send", stand("hva"))
        gaa(300)
        v.tjener.fikk.clear()
        val nyeste = v.sendt.last().getLong("n")
        v.nett = "ja"
        v.trygg.nettet()
        svarene()
        assertTrue("Den nyeste først", v.tjener.fikk[0].getLong("n") >= nyeste)
        gaa(60)
        assertEquals(0, stand("venter"))
        assertEquals("Ingen filer ligger igjen i køen", listOf("okt"), filer() - "steder")
        val rest = v.tjener.fikk.drop(1).map { it.getLong("n") }.filter { it < nyeste }
        assertEquals("Så resten fra den eldste", rest.sorted(), rest)
        val hull = v.tjener.steder.keys.toList().zipWithNext().maxOf { (a, b) -> b - a }
        assertTrue("Ingen steder mangler, heller ikke de som ikke var lagt i køen da appen ble drept: $hull", hull <= 6_000)
        assertTrue("Tjeneren tar 120 i minuttet", v.tjener.fikk.size <= 70)
    }

    @Test
    fun `appen kan drepes når som helst uten at mer enn det siste stedet blir borte`() {
        ute()
        v.nett = "nei"
        val foer = mutableListOf<Long>()
        for (sekund in 2..27) { // det går en melding når appen starter, og så hvert 20. sekund. Den drepes i hvert sekund mellom dem. GPS-en er i gang etter ett
            gaa(sekund)
            foer += naa()
            begynn()
        }
        v.nett = "ja"
        gaa(120)
        val tider = v.tjener.steder.keys.toList()
        val hull = tider.zipWithNext().maxOf { (a, b) -> b - a }
        assertTrue("Lengst mellom to steder: $hull", hull <= 6_000)
        for (t in foer) assertTrue("Drept $t", tider.any { t - it in 0..5_000 })
        assertEquals("Ingen steder ligger igjen", 0, stand("venter"))
        assertFalse("steder" in filer() && File(mappe.root, "trygg/steder").readLines().size > 4)
    }

    @Test
    fun `stedene som ikke er sendt, slettes når de er for gamle eller barnet er inne`() {
        ute()
        v.nett = "nei"
        gaa(12)
        assertTrue("steder" in filer())
        val linjer = File(mappe.root, "trygg/steder").readText()
        File(mappe.root, "trygg/steder").writeText(linjer + "[17,6") // strømmen gikk midt i
        v.ekte += 2 * 3_600_000 + 60_000
        begynn()
        v.tjener.steder.clear()
        v.nett = "ja"
        gaa(30)
        assertTrue("Ingen gamle steder ble sendt", v.tjener.steder.keys.all { v.ekte - it < 60_000 })
        v.tjener.hvor = "inne"
        gaa(30)
        assertEquals("hvil", stand("hva"))
        assertEquals(listOf("okt"), filer())
    }

    @Test
    fun `et svar som blir borte, gir ikke stedet to ganger og ikke noe tapt`() {
        ute()
        v.nett = "taus"
        gaa(60)
        assertTrue(stand("venter") as Int >= 3)
        v.nett = "henger"
        gaa(30)
        v.nett = "ja"
        gaa(30)
        assertEquals(0, stand("venter"))
        assertTrue("Samme nummer er sendt flere ganger", v.tjener.fikk.groupBy { it.getLong("n") }.any { it.value.size > 1 })
        assertTrue(v.tjener.steder.keys.toList().zipWithNext().all { (a, b) -> b - a in 5000..6000 })
    }

    @Test
    fun `et hotellnett, en feil hos tjeneren og for mange meldinger er ikke svar`() {
        ute()
        gaa(20)
        for (nett in listOf("hotell", "annet", "429", "500", "503", "404")) {
            v.nett = nett
            val foer = stand("venter") as Int
            gaa(70)
            assertEquals(nett, false, stand("kontakt"))
            assertTrue(nett, stand("venter") as Int > foer)
            assertEquals("Ingenting stopper av at tjeneren er nede", "send", stand("hva"))
        }
        v.nett = "ja"
        gaa(60)
        assertEquals(0, stand("venter"))
    }

    @Test
    fun `en for stor melding deles, og en som ikke kan leses, kastes`() {
        ute()
        gaa(30)
        v.nett = "413"
        gaa(20)
        assertTrue(v.sendt.takeLast(3).any { it.getJSONArray("p").length() < 4 })
        v.nett = "400"
        gaa(60)
        assertEquals(0, stand("venter"))
        v.nett = "ja"
        gaa(25)
        assertEquals(true, stand("kontakt"))
    }

    @Test
    fun `køen holder to timer, og aldri lenger`() {
        ute()
        v.nett = "nei"
        gaa(7100)
        val eldst = File(mappe.root, "trygg/ko").list()!!.minOf { it.toLong() }
        assertEquals("Alt fra de to første timene er der", 1L, eldst - v.tjener.fikk.maxOf { it.getLong("n") })
        gaa(1200)
        val naa = naa()
        assertTrue(File(mappe.root, "trygg/ko").listFiles()!!.all { naa - JSONObject(it.readText()).getLong("laget") <= 2 * 3_600_000 })
    }

    // ---------- hjelp ----------
    @Test
    fun `hjelp er aldri sendt før tjeneren har svart`() {
        ute()
        gaa(25)
        for (nett in listOf("nei", "taus", "hotell", "annet", "429", "500", "503", "henger", "400")) {
            v.nett = nett
            v.trygg.hjelp()
            if (nett == "henger") assertEquals("sender", stand("hjelp"))
            repeat(40) {
                gaa(1)
                assertTrue("$nett: ${stand("hjelp")}", stand("hjelp") in listOf("sender", "ikke"))
            }
            assertEquals(nett, "ikke", stand("hjelp"))
            begynn()
            v.trygg.tikk()
            assertEquals("Ropet er der når appen starter igjen", "ikke", stand("hjelp"))
            v.nett = "ja"
            gaa(if (nett == "henger") 10 else 6)
            assertEquals(nett, "sendt", stand("hjelp"))
            v.tjener.sett = true
            gaa(11)
            assertEquals("kommer", stand("hjelp"))
            v.tjener.ferdigMedHjelpen()
            gaa(12)
            assertNull("Treneren er ferdig", stand("hjelp"))
            gaa(30)
            assertNull("Den kommer ikke tilbake av seg selv", v.tjener.hjelp)
        }
        assertEquals(9, v.tjener.rop.size)
        assertEquals(List(9) { listOf("sendt", "kommer") }.flatten(), v.rist)
    }

    @Test
    fun `hjelpen går foran det som er på vei, og prøves hvert femte sekund uten dekning`() {
        ute()
        v.nett = "henger"
        gaa(22)
        v.nett = "ja"
        v.trygg.hjelp()
        svarene()
        assertEquals("Den ventet ikke på meldingen som hang", "sendt", stand("hjelp"))
        v.tjener.ferdigMedHjelpen()
        gaa(12)
        v.nett = "nei"
        gaa(20)
        v.sendt.clear()
        v.trygg.hjelp()
        gaa(30, gps = false)
        assertTrue("${v.sendt.size}", v.sendt.size >= 6)
        assertTrue("Det er alltid den nyeste som prøves", v.sendt.all { it.getLong("h") != 0L })
    }

    @Test
    fun `et svar på et annet rop er ikke et svar på dette`() {
        ute()
        v.tjener.hjelp = JSONObject().put("id", 5)
        v.trygg.hjelp()
        svarene()
        gaa(2)
        assertTrue(stand("hjelp") != "sendt")
        gaa(10)
        assertEquals("ikke", stand("hjelp"))
    }

    @Test
    fun `hjelp uten posisjon, og bare når telefonen er koblet til barnet`() {
        try {
            v.trygg.hjelp()
            fail()
        } catch (e: Nei) {
            assertEquals("finnes-ikke", e.feil)
        }
        assertNull(bli())
        try {
            v.trygg.hjelp()
            fail()
        } catch (e: Nei) {
            assertEquals("ugyldig", e.feil)
        }
        v.tjener.koblet = true
        v.harLov = false
        gaa(5, gps = false)
        v.trygg.nektet = true
        v.trygg.hjelp()
        svarene()
        assertEquals("sendt", stand("hjelp"))
        assertEquals("av", v.sendt.last().getString("g"))
    }

    @Test
    fun `trykker treneren inne ved en feil, er ropet ikke glemt`() {
        ute()
        v.nett = "nei"
        v.trygg.hjelp()
        gaa(10)
        v.tjener.hvor = "inne"
        v.nett = "ja"
        gaa(15)
        assertNull("Skjermen sier at barnet er inne", stand("hjelp"))
        assertEquals("hvil", stand("hva"))
        v.tjener.hvor = "ute"
        gaa(12)
        assertEquals("sendt", stand("hjelp"))
    }

    // ---------- når det er slutt ----------
    @Test
    fun `inne, angre og slutt`() {
        ute()
        gaa(30)
        v.nett = "nei"
        gaa(60)
        v.tjener.hvor = "inne"
        v.nett = "ja"
        gaa(6)
        assertEquals("hvil", stand("hva"))
        assertEquals(Leting.AV, v.leter)
        assertTrue("Stedene i køen er slettet", File(mappe.root, "trygg/ko").listFiles().orEmpty().none { "65.1" in it.readText() })
        v.sendt.clear()
        gaa(60)
        assertTrue(v.sendt.size in 2..4 && v.sendt.all { it.getJSONArray("p").length() == 0 })
        v.tjener.hvor = "ute"
        gaa(25)
        assertEquals("send", stand("hva"))
        assertEquals(Leting.FULL, v.leter)
        v.tjener.hvor = "inne"
        gaa(25)
        v.nett = "nei"
        gaa(11 * 60 + 5)
        assertEquals("Uten nett slutter den av seg selv når barnet er inne", "slutt", stand("hva"))
        assertEquals(listOf("ferdig"), v.slutt)
    }

    @Test
    fun `nei fra foresatte midt i stopper sendingen innen ett minutt og sletter alt`() {
        ute()
        gaa(80, fart = 0.0)
        v.tjener.slutt = "nei"
        v.sendt.clear()
        var s = 0
        while (stand("hva") != "slutt" && s < 100) { gaa(1, fart = 0.0); s++ }
        assertTrue("$s sekunder", s <= 60)
        assertEquals("nei", stand("grunn"))
        assertEquals("Bare hvorfor det sluttet, er igjen", listOf("slutt"), filer())
        assertFalse(File(mappe.root, "trygg/slutt").readText().contains(Regex("Ulv|Far|Gul|65\\.|b7-|\\+47")))
        assertEquals(Leting.AV, v.leter)
        for (felt in listOf("barn", "billett", "navn", "telefon")) assertNull(felt, stand(felt))
        v.sendt.clear()
        gaa(120)
        assertEquals("Ingenting sendes etterpå", 0, v.sendt.size)
        begynn()
        assertEquals("slutt", stand("hva"))
        v.ekte += 11 * 60_000
        v.trygg.tikk()
        assertEquals("kode", stand("hva"))
        assertEquals(emptyList<String>(), filer())
    }

    @Test
    fun `en utløpt trening, og en telefon som aldri får svar`() {
        ute()
        v.nett = "401"
        gaa(25)
        assertEquals("gammel", stand("grunn"))
        v.trygg.lukk()
        v.nett = "ja"
        ute()
        v.ekte += 24 * 3_600_000 + 60_000
        begynn()
        v.trygg.tikk()
        assertEquals("gammel", stand("grunn"))
        assertEquals(listOf("slutt"), filer())
        v.trygg.lukk()
        ute()
        v.nett = "nei"
        v.trygg.hjelp()
        v.ekte += 25 * 3_600_000
        begynn()
        v.trygg.tikk()
        assertEquals("Et barn som har ropt om hjelp, gir den aldri opp", "ikke", stand("hjelp"))
    }

    // ---------- klokka og omstart ----------
    /** Alle stedene hos tjeneren skal ha en tid som er riktig, uansett hva telefonen trodde. */
    private fun riktigeTider(fra: Long) {
        val tider = v.tjener.steder.keys.filter { it > fra }
        assertTrue(tider.isNotEmpty() && tider.all { it <= v.ekte + 1000 })
        assertTrue("$tider", tider.zipWithNext().all { (a, b) -> b - a >= 4000 })
    }

    @Test
    fun `noen stiller klokka midt i`() {
        v.skjev = -3 * 3_600_000
        ute()
        gaa(40)
        v.nett = "nei"
        gaa(60)
        v.skjev = 5 * 3_600_000
        gaa(60)
        v.nett = "ja"
        gaa(30)
        riktigeTider(T0)
        assertTrue("Ingen hull og ingen hopp", v.tjener.steder.keys.toList().zipWithNext().all { (a, b) -> b - a in 5000..6000 })
        assertEquals(true, stand("nytt"))
    }

    @Test
    fun `telefonen slås av og på uten dekning, og klokka har glemt året`() {
        for (skjev in listOf(0L, 7_200_000L, -T0)) {
            v.tjener.steder.clear()
            v.trygg.lukk()
            v.skjev = 0
            if (stand("hva") == "kode") ute()
            v.nett = "nei"
            gaa(60)
            val ko = stand("venter") as Int
            v.ekte += 90_000
            v.slaattPaa = v.ekte - 20_000
            v.oppstart++
            v.skjev = skjev
            begynn()
            assertTrue(klokka.omstartet)
            assertEquals(ko, stand("venter"))
            v.sendt.clear()
            gaa(40)
            assertTrue("Tjeneren tar ikke imot en tid fra før 2001", v.sendt.all { it.getLong("naa") > 1_750_000_000_000 })
            v.nett = "ja"
            gaa(30)
            assertEquals(0, stand("venter"))
            assertTrue("Et sted blir aldri nyere enn det er", v.tjener.steder.keys.all { it <= v.ekte + 1000 })
            if (skjev == 0L) riktigeTider(T0)
            v.tjener.slutt = "ferdig"
            gaa(25)
            assertEquals("slutt", stand("hva"))
            v.tjener.slutt = null
        }
    }

    @Test
    fun `en ny app uten lov til posisjonen sier det til treneren`() {
        ute()
        gaa(20)
        begynn()
        v.harLov = false
        v.sendt.clear()
        gaa(25, gps = false)
        assertEquals("av", v.sendt.last().getString("g"))
        assertEquals("av", stand("gps"))
        v.harLov = true
        gaa(30)
        assertEquals("god", stand("gps"))
    }

    @Test
    fun `ødelagte filer stopper ikke appen`() {
        ute()
        v.nett = "nei"
        gaa(60)
        File(mappe.root, "trygg/ko/7").writeText("{\"n\":")
        File(mappe.root, "trygg/ko/99.ny").writeText("x")
        begynn()
        v.nett = "ja"
        gaa(30)
        assertEquals("send", stand("hva"))
        File(mappe.root, "trygg/okt").writeText("{\"billett\":\"b7\"}")
        begynn()
        assertEquals("kode", stand("hva"))
        assertEquals(emptyList<String>(), filer())
    }

    @Test
    fun `drept før nummeret ble lagret, og ingen melding skriver over en annen`() {
        ute()
        v.nett = "nei"
        gaa(45)
        val okt = File(mappe.root, "trygg/okt")
        val gammel = JSONObject(okt.readText())
        okt.writeText(gammel.put("n", gammel.getLong("n") - 1).toString())
        val foer = File(mappe.root, "trygg/ko").list()!!.toSet()
        val siste = File(mappe.root, "trygg/ko/${foer.maxOf { it.toLong() }}").readText()
        begynn()
        gaa(45)
        val etter = File(mappe.root, "trygg/ko").list()!!.toSet()
        assertTrue(etter.containsAll(foer) && etter.size > foer.size)
        assertEquals(siste, File(mappe.root, "trygg/ko/${foer.maxOf { it.toLong() }}").readText())
    }

    // ---------- ordene ----------
    @Test
    fun `skjermen og varselet sier bare det vi vet`() {
        val ord = Ord(File("../../felles/tekster/nb.json").readText())
        fun tittel() = ord.trygg(v.trygg.tilstand()).first
        fun tekst(navnene: Boolean = false) = ord.trygg(v.trygg.tilstand(), navnene).second
        assertNull(bli())
        gaa(1)
        assertEquals("Denne telefonen heter Gul 3", tittel())
        v.tjener.koblet = true
        gaa(5)
        assertEquals("Treneren ser hvor du er", tittel())
        assertEquals("Navn står ikke på en låst skjerm", "Foresatte også. Slutter når du er inne.", tekst())
        assertEquals("Far også. Slutter når du er inne.", tekst(true))
        v.tjener.folger = 0
        gaa(25)
        assertEquals("Telefonen sender hvor du er", tittel())
        v.tjener.folger = 1
        gaa(120, gps = false)
        assertEquals("Telefonen leter etter stedet", tittel())
        gaa(25)
        v.nett = "nei"
        gaa(61)
        assertEquals("Ikke kontakt", tittel())
        v.trygg.hjelp()
        svarene()
        assertEquals("Ikke sendt" to "Bli der du er. Ring treneren.", tittel() to tekst(true))
        assertEquals("Varselet har ingen knapp", "Bli der du er.", tekst())
        assertEquals("Uten et nummer er det ikke noe å ringe", "Bli der du er.", ord.trygg(v.trygg.tilstand().put("telefon", JSONObject.NULL), true).second)
        v.nett = "ja"
        gaa(6)
        assertEquals("Sendt" to "Bli der du er.", tittel() to tekst())
        v.tjener.hvor = "inne"
        gaa(11)
        assertEquals("Du er inne", tittel())
        for (grunn in listOf("ferdig", "nei", "fjernet", "gammel")) assertTrue(ord.trygg(JSONObject(v.trygg.tilstand().toString()).put("hva", "slutt").put("grunn", grunn)).second.isNotEmpty())
    }
}

package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

private fun felles(fil: String) = JSONObject(File("../../felles/$fil").readText())

private fun JSONObject.navn(): Set<String> = keys().asSequence().toSet()

private fun JSONArray.liste(): List<Any?> = (0 until length()).map { get(it) }

/** En telefon som bare skriver ned det løpet ber om. */
private class Prove(var klokke: Long = 1_766_660_400_000) : Verden {
    var stengt: String? = null
    var gir = true
    val signaler = mutableListOf<String>()
    val sendt = mutableListOf<Pair<String, JSONObject>>()
    var slutt = mutableListOf<Boolean>()
    override fun naa() = klokke
    override fun stengt() = stengt
    override fun folg(lop: Lop) = gir
    override fun slipp(lop: Lop, ferdig: Boolean) { slutt += ferdig }
    override fun signal(navn: String) { signaler += navn }
    override fun vis(lop: Lop) = Unit
    override fun send(hva: String, data: JSONObject) { sendt += hva to data }
}

class LopeneTest {
    @get:Rule
    val mappe = TemporaryFolder()
    private val bro = felles("bro/bro.json")
    private val start get() = JSONObject(kall("lop.start").getJSONObject("send").getJSONObject("data").toString())
    private val id = "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64"
    private val verden = Prove()
    private lateinit var lopene: Lopene

    @Before
    fun klar() {
        lopene = Lopene(Lager(mappe.root), verden)
    }

    private fun kall(hva: String) = bro.getJSONArray("kall").liste().map { it as JSONObject }.first { it.getString("hva") == hva }

    private fun be(hva: String, vararg felt: Pair<String, Any?>): JSONObject = lopene.kall(hva, JSONObject().apply { put("id", id); felt.forEach { (n, v) -> put(n, v) } }) as JSONObject

    private fun nei(feil: String, f: () -> Unit) = try {
        f()
        fail("Skulle fått «$feil»")
    } catch (e: Nei) {
        assertEquals(feil, e.feil)
    }

    /** Appen er stoppet av telefonen, og starter på nytt med bare det som er lagret. */
    private fun stopp() {
        lopene = Lopene(Lager(mappe.root), verden)
    }

    /** Har svaret de samme feltene, av samme slag, som eksemplet? */
    private fun lik(eksempel: Any?, svar: Any?, sted: String) {
        val tom = sted.substringAfterLast('.') in listOf("slutt", "hendt", "gps", "feil", "m", "hvem")
        if (tom && (svar == null || svar == JSONObject.NULL || eksempel == JSONObject.NULL)) return
        when (eksempel) {
            is JSONObject -> {
                if (sted.endsWith("side") || sted.endsWith("tatt")) return
                assertTrue("$sted skal være et objekt", svar is JSONObject)
                for (k in eksempel.keys()) lik(eksempel.get(k), (svar as JSONObject).opt(k), "$sted.$k")
            }
            is JSONArray -> assertTrue("$sted skal være en liste", svar is JSONArray)
            is Number -> assertTrue("$sted skal være et tall, men er $svar", svar is Number)
            is String -> assertTrue("$sted skal være tekst, men er $svar", svar is String)
            is Boolean -> assertTrue("$sted skal være ja eller nei", svar is Boolean)
        }
    }

    @Test
    fun `svarene har samme form som eksemplene i broen`() {
        fun prov(hva: String) {
            val k = kall(hva)
            lik(k.getJSONObject("svar").get("data"), lopene.kall(hva, k.getJSONObject("send").getJSONObject("data")), hva)
        }
        for (hva in listOf("lop.start", "lop.tilstand", "lop.knapp", "lop.hopp", "lop.hjelp", "lop.videre", "lop.spor", "lop.avslutt", "lop.alle")) prov(hva)
        assertEquals(start.getJSONObject("side").toString(), (lopene.kall("lop.tilstand", JSONObject()) as JSONObject).getJSONObject("side").toString())
        assertNull(lopene.kall("lop.slett", JSONObject().put("id", id)))
        assertNull(lopene.kall("lop.tilstand", JSONObject()))
        assertEquals(emptyList<String>(), mappe.root.list()!!.toList())
        nei("ukjent") { be("lop.finnesikke") }
    }

    @Test
    fun `det som er galt, blir avvist`() {
        nei("finnes-ikke") { be("lop.spor") }
        nei("ugyldig") { lopene.kall("lop.knapp", JSONObject()) }
        nei("ugyldig") { lopene.kall("lop.start", start.put("id", "../x")) }
        nei("ugyldig") { lopene.kall("lop.start", start.put("sti", "//eksempel.no/")) }
        nei("ugyldig") { lopene.kall("lop.start", start.apply { getJSONObject("pakke").put("v", 2) }) }
        nei("ugyldig") { lopene.kall("lop.start", start.apply { getJSONObject("pakke").getJSONObject("r").remove("ring") }) }
        verden.stengt = "posisjon-av"
        nei("posisjon-av") { lopene.kall("lop.start", start) }
        verden.stengt = null
        verden.gir = false
        nei("posisjon-nei") { lopene.kall("lop.start", start) }
        assertEquals("Et løp som ikke kom i gang, blir ikke liggende", emptyList<String>(), mappe.root.list()!!.toList())
        assertNull(lopene.sti())
    }

    @Test
    fun `det samme løpet starter ikke to ganger, og et nytt avslutter det gamle`() {
        lopene.kall("lop.start", start)
        verden.klokke += 5000
        assertEquals(verden.klokke - 5000, (lopene.kall("lop.start", start) as JSONObject).getJSONObject("tilstand").getLong("start"))
        val annet = id.replace('3', '4')
        assertTrue((lopene.kall("lop.start", start.put("id", annet)) as JSONObject).getBoolean("gaar"))
        val gammelt = be("lop.tilstand")
        assertFalse(gammelt.getBoolean("gaar"))
        assertEquals(verden.klokke, gammelt.getJSONObject("tilstand").getLong("slutt"))
    }

    /** Spiller av et spor. stoppVed: etter så mange målinger stopper telefonen appen, og den er borte i pause sekunder mens løperen står stille. */
    private fun spill(nr: Int, stoppVed: Int = -1, pause: Int = 0): List<String> {
        val lop = felles("spor/lop.json").getJSONArray("lop").getJSONObject(nr)
        lopene.kall("lop.start", start)
        val t0 = verden.klokke
        var etter = 0L
        lop.getJSONArray("punkter").liste().map { it as JSONArray }.forEachIndexed { i, q ->
            if (i == stoppVed) {
                stopp()
                assertFalse("Ingen følger løpet før siden ber om det", be("lop.tilstand").getBoolean("gaar"))
                assertEquals("/vis?k=12&l=8b1d6f0e-2a47-4c39-b0f8-5e6a9d3c7f12", lopene.sti())
                etter = pause * 1000L
                verden.klokke += etter
                be("lop.videre")
            }
            verden.klokke = t0 + q.getLong(0) + etter
            lopene.sted(q.getDouble(1), q.getDouble(2), q.getDouble(3), verden.klokke)
            lopene.tikk()
        }
        return verden.sendt.filter { it.first == "lop.hendelse" }.map { "${it.second.getString("hva")} ${it.second.getInt("i")}" }
    }

    @Test
    fun `løpene i sporene gir riktige svar, og lyden til hver av dem`() {
        assertEquals(listOf("post 1", "post 2", "post 3", "mål 4"), spill(0))
        assertEquals(listOf("start", "post", "post", "post", "mål"), verden.signaler)
        assertEquals("Løpet er slutt, og ikke bare avbrutt", listOf(true), verden.slutt)
        assertNotNull("Resultatet er ikke sett ennå", lopene.sti())
        assertEquals(4, be("lop.tilstand").getJSONObject("tilstand").getJSONObject("tatt").length())
        assertNull("Nå er det sett", lopene.sti())
        assertTrue((lopene.kall("lop.spor", JSONObject().put("id", id).put("fra", 0)) as JSONArray).length() > 100)
        assertEquals(0, (lopene.kall("lop.spor", JSONObject().put("id", id).put("fra", 5000)) as JSONArray).length())
    }

    @Test
    fun `feil post gir en dyp tone, og posten kan tas etterpå`() {
        assertEquals(listOf("annen 2", "post 1", "post 2", "post 3", "mål 4"), spill(1))
        assertEquals(listOf("start", "feil", "post", "post", "post", "mål"), verden.signaler)
    }

    @Test
    fun `løpet tåler at appen stoppes når som helst`() {
        val alle = listOf("post 1", "post 2", "post 3", "mål 4")
        spill(0)
        val maal = be("lop.tilstand").getJSONObject("tilstand").let { (it.getLong("slutt") - it.getLong("start")) / 1000 }.toInt()
        assertTrue("$maal", maal > 80)
        for (i in 1 until maal step 3) {
            klar()
            lopene.kall("lop.slett", JSONObject().put("id", id))
            verden.sendt.clear()
            verden.klokke += 1_000_000
            val hendt = spill(0, stoppVed = i, pause = 30)
            assertEquals("stoppet etter $i målinger", alle, hendt)
            val t = be("lop.tilstand").getJSONObject("tilstand")
            val hull = t.getJSONArray("hull").getJSONArray(0)
            assertTrue("Hullet er der appen var borte: $hull", hull.getLong(1) - hull.getLong(0) in 30_000..36_000)
            assertEquals(4, t.getJSONObject("tatt").length())
        }
    }

    @Test
    fun `ødelagte filer stopper ikke appen, og en halv linje i sporet tas bort`() {
        lopene.kall("lop.start", start)
        lopene.stoppet()
        File(mappe.root, "$id.spor").writeText("1766660400000 1.0 2.0 5.0\n17666604")
        File(mappe.root, "4f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64.lop").writeText("{\"id\":")
        stopp()
        be("lop.videre")
        assertEquals("1766660400000 1.0 2.0 5.0\n", File(mappe.root, "$id.spor").readText())
    }

    @Test
    fun `posisjonen blir borte, og telefonen rister én gang`() {
        lopene.kall("lop.start", start)
        lopene.sted(-27.48, 65.1175, 5.0, verden.klokke)
        assertEquals("god", be("lop.tilstand").getJSONObject("gps").getString("slag"))
        lopene.sted(-27.48, 65.1175, 60.0, verden.klokke + 1000)
        assertEquals("grov", be("lop.tilstand").getJSONObject("gps").getString("slag"))
        repeat(300) { verden.klokke += 1000; lopene.tikk() }
        assertEquals("borte", be("lop.tilstand").getJSONObject("gps").getString("slag"))
        assertEquals(1, verden.signaler.count { it == "borte" })
        assertTrue(lopene.borte)
        assertEquals(listOf("god", "grov", "borte"), verden.sendt.filter { it.first == "lop.gps" }.map { it.second.getString("slag") })
    }

    @Test
    fun `et glemt løp avsluttes, og de eldste ryddes bort`() {
        for (i in 10..34) {
            verden.klokke += 10_000
            lopene.kall("lop.start", start.put("id", id.replaceRange(0, 2, "$i")))
        }
        assertEquals(Lager.BEHOLD, (lopene.kall("lop.alle", JSONObject().put("hvem", "1-7")) as JSONArray).length())
        assertEquals(0, (lopene.kall("lop.alle", JSONObject().put("hvem", "1-8")) as JSONArray).length())
        verden.klokke += Lopene.LENGST + 1000
        lopene.tikk()
        assertNull(lopene.aktiv)
        assertNull("Etter så lang tid begynner ingen på nytt av seg selv", lopene.avbrutt())
    }

    @Test
    fun `sagt slutt etter at appen var stoppet, gjelder tiden den stoppet`() {
        lopene.kall("lop.start", start)
        val da = verden.klokke + 5000
        verden.klokke = da
        lopene.tikk()
        stopp()
        verden.klokke += 8 * 3_600_000L
        assertNull(lopene.avbrutt())
        assertEquals(da, be("lop.avslutt", "tid" to da).getJSONObject("tilstand").getLong("slutt"))
    }

    @Test
    fun `ordene i varselet`() {
        val ord = Ord(File("../../felles/tekster/nb.json").readText())
        val lop = checkNotNull(Lop.nytt(start))
        lop.begynn(0)
        assertEquals("12:34 · Neste: post 1 (31)", ord.underveis(lop, 754_000, false))
        lop.knapp(1, 1000)
        lop.hopp(2, 2000)
        assertEquals("1:02:33 · Neste: post 3 (33)", ord.underveis(lop, 3_753_000, false))
        assertEquals("0:05 · Posisjonen er borte", ord.underveis(lop, 5000, true))
        lop.knapp(3, 3000)
        assertEquals("0:05 · Løp til mål", ord.underveis(lop, 5000, false))
        lop.knapp(4, 65_000)
        assertEquals("I mål på 1:05", ord.slutt(lop).first)
        val plukk = checkNotNull(Lop.nytt(start.apply { getJSONObject("pakke").put("rekke", 0) }))
        plukk.begynn(0)
        plukk.knapp(2, 1000)
        assertEquals("0:05 · 1 av 3 poster", ord.underveis(plukk, 5000, false))
        plukk.avslutt(6000)
        assertEquals("Løpet er slutt", ord.slutt(plukk).first)
    }

    @Test
    fun `ristingen er den samme som i broen`() {
        val lyder = bro.getJSONObject("lyder")
        assertEquals(lyder.navn(), RIST.keys - "borte")
        for (navn in lyder.navn()) assertEquals(lyder.getJSONObject(navn).getJSONArray("rist").liste().map { (it as Number).toLong() }, RIST.getValue(navn))
    }

    @Test
    fun `appen sier at den kan alt i eksemplet`() {
        assertEquals(kall("app.hei").getJSONObject("svar").getJSONObject("data").getJSONObject("kan").navn() + "trygg", Bro.KAN.toSet()) // trygg er forklart i felles/trygg
    }
}

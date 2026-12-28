package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class TurerTest {
    @get:Rule
    val mappe = TemporaryFolder()

    private class Verden : Turverden {
        var klokke = 1_766_660_400_000L
        var stengt: String? = null
        var folger = false
        val sendt = ArrayList<Pair<String, JSONObject>>()
        val ristet = ArrayList<Boolean>()
        override fun naa() = klokke
        override fun stengt() = stengt
        override fun folg(tur: Tur) = true.also { folger = true }
        override fun slipp() { folger = false }
        override fun send(hva: String, data: JSONObject) { sendt += hva to data }
        override fun gpsEndret(borte: Boolean) { ristet += borte }
    }

    private val verden = Verden()
    private val id = "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64"
    private fun turer() = Turer(File(mappe.root, "tur"), verden)
    private fun data(id: String = this.id) = JSONObject().put("id", id).put("hvem", "1-7").put("sti", "/vis?k=12").put("side", JSONObject().put("kart", 12))
    private val den = JSONObject().put("id", id)

    private fun Turer.gaa(sekunder: Int, feil: Double = 5.0) = repeat(sekunder) {
        verden.klokke += 1000
        sted(-27.4 + it * 1e-5, 65.1, feil, verden.klokke)
        tikk()
    }

    private fun Turer.hent(): List<JSONArray> {
        val ut = ArrayList<JSONArray>()
        while (true) (kall("logg.punkter", JSONObject().put("id", id).put("fra", ut.size)) as JSONArray).let { d -> if (d.length() == 0) return ut else for (i in 0 until d.length()) ut += d.getJSONArray(i) }
    }

    @Test
    fun `alle stedene er med når siden våkner, også de grove`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(2500)
        t.gaa(1, 60.0)
        val p = t.hent()
        assertEquals(2501, p.size)
        assertTrue(p.zipWithNext().all { (a, b) -> b.getLong(0) - a.getLong(0) == 1000L })
        assertEquals(60.0, p.last().getDouble(3), 0.0)
        assertEquals("grov", (t.kall("logg.tilstand", den) as JSONObject).getJSONObject("gps").getString("slag"))
    }

    @Test
    fun `en drept app mister høyst fem sekunder, og turen går videre i det samme sporet`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(63)
        File(mappe.root, "tur/$id.steder").appendText("17666604") // stoppet midt i en linje
        val ny = turer()
        val avbrutt = ny.avbrutt()!!
        assertEquals("/vis?k=12", avbrutt.sti)
        assertTrue(ny.fortsett(avbrutt))
        ny.gaa(10)
        val antall = ny.hent().size
        assertTrue("$antall", antall in 68..73)
        val s = ny.kall("logg.tilstand", JSONObject()) as JSONObject
        assertTrue(s.getBoolean("gaar"))
        assertEquals(12, s.getJSONObject("side").getInt("kart"))
    }

    @Test
    fun `er telefonen full, går turen likevel videre etter at appen ble drept`() {
        turer().apply { kall("logg.start", data()); gaa(10) }
        val ny = turer()
        File(mappe.root, "tur/$id.ny").mkdir() // filen kan ikke skrives
        assertTrue(ny.fortsett(ny.avbrutt()!!))
        assertEquals(id, ny.aktiv?.id)
    }

    @Test
    fun `Stopp i varselet sier fra til siden, og sporet ligger der til siden sletter det`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(7)
        t.stopp()
        assertFalse(verden.folger)
        assertEquals("logg.endret", verden.sendt.last().first)
        assertEquals(7, turer().hent().size)
        assertFalse((t.kall("logg.tilstand", den) as JSONObject).getBoolean("gaar"))
        t.kall("logg.slett", den)
        assertEquals(0, File(mappe.root, "tur").list()!!.size)
        assertNull(t.kall("logg.tilstand", JSONObject()))
        assertEquals("finnes-ikke", assertThrows(Nei::class.java) { t.kall("logg.punkter", den) }.feil)
    }

    @Test
    fun `det siden husker, blir med til den er lastet på nytt`() {
        val t = turer()
        t.kall("logg.start", data())
        t.kall("logg.merk", JSONObject().put("id", id).put("side", JSONObject().put("logger", "sti")))
        assertEquals("sti", (turer().kall("logg.tilstand", JSONObject()) as JSONObject).getJSONObject("side").getString("logger"))
    }

    @Test
    fun `telefonen sier fra én gang når posisjonen er borte, og når den er tilbake`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(3)
        repeat(30) { verden.klokke += 1000; t.tikk() }
        t.gaa(2)
        assertEquals(listOf(true, false), verden.ristet)
        assertEquals(listOf("borte", "god"), verden.sendt.filter { it.first == "logg.gps" }.map { it.second.getString("slag") })
    }

    @Test
    fun `det siden sender, kan være feil`() {
        val t = turer()
        for (d in listOf(data("../x"), data().put("sti", "//eksempel.no"), data().put("sti", "/rediger?k=1"))) assertEquals("ugyldig", assertThrows(Nei::class.java) { t.kall("logg.start", d) }.feil)
        verden.stengt = "posisjon-nei"
        assertEquals("posisjon-nei", assertThrows(Nei::class.java) { t.kall("logg.start", data()) }.feil)
        assertNull(t.aktiv)
    }

    @Test
    fun `to start er som én, og en ny tur avslutter den forrige`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(5)
        assertEquals(5, (t.kall("logg.start", data()) as JSONObject).getInt("antall"))
        t.kall("logg.start", data("8b1d6f0e-2a47-4c39-b0f8-5e6a9d3c7f12"))
        assertFalse((t.kall("logg.tilstand", den) as JSONObject).getBoolean("gaar"))
    }

    @Test
    fun `et gammelt spor blir ikke liggende`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(5)
        t.stopp()
        verden.klokke += Turer.BEHOLD + 1000
        assertEquals(0, turer().alle().size)
    }

    @Test
    fun `ryddingen i bakgrunnen tar aldri turen som går`() {
        val t = turer()
        t.kall("logg.start", data())
        t.gaa(5)
        verden.klokke += Turer.BEHOLD + 1000
        t.rydd()
        assertEquals(5, t.hent().size)
        t.stopp()
        verden.klokke += Turer.BEHOLD + 1000
        t.rydd()
        assertEquals(0, t.alle().size)
    }

    /** Svarene skal ha de samme feltene som eksemplene nettsiden prøves mot. */
    @Test
    fun `svarene ligner eksemplene i avtalen`() {
        val fasit = JSONObject(File("../../felles/bro/bro.json").readText()).getJSONArray("kall")
        val alle = (0 until fasit.length()).map { fasit.getJSONObject(it) }.filter { it.getString("hva").startsWith("logg.") }
        val t = turer()
        assertEquals(7, alle.size)
        for ((i, k) in alle.withIndex()) {
            val svar = t.kall(k.getString("hva"), JSONObject(k.getJSONObject("send").getJSONObject("data").toString()))
            when (val skal = k.getJSONObject("svar").get("data")) {
                is JSONObject -> assertEquals(k.getString("hva"), skal.keys().asSequence().toSet(), (svar as JSONObject).keys().asSequence().toSet())
                is JSONArray -> assertEquals(skal.getJSONArray(0).length(), (svar as JSONArray).getJSONArray(0).length())
                else -> assertNull(k.getString("hva"), svar)
            }
            if (i == 0) t.gaa(12)
        }
    }
}

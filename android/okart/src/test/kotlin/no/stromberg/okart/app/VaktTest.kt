package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

private const val V = "v3-0000prove0000prove0000prove"
private const val STI = "/trygg/trener?t=3"
private const val FRA = 1_766_660_400_000L

/** Trenerens telefon og en liksom-tjener. Alt er oppdiktet. */
class VaktTest {
    @get:Rule
    val mappe = TemporaryFolder()

    private inner class Prove : VaktVerden {
        var naa = FRA
        var skjev = 7_000L // klokka på telefonen går feil
        var oppstart = 4
        var nett = "ja" // «nei», «henger», «hotell», eller et tall: tjeneren svarer det
        var kanHore = "ja"
        var svarer = true // lyden kunne høres
        val lyder = mutableListOf<Triple<Long, Vaktlyd, String?>>()
        val inn = mutableListOf<Pair<Long, JSONObject>>()
        val slutt = mutableListOf<String>()
        var stille = 0
        val alarmer = linkedMapOf<String, JSONObject>()
        var svar: JSONObject? = null // et ferdig svar
        var nei = false
        private val ko = ArrayDeque<() -> Unit>()

        override fun send(nr: Long, billett: String, tekst: String) {
            val o = JSONObject(tekst)
            inn += naa to o
            if (nett == "henger") return
            if (nett == "nei") return ko.addLast { vakt.svar(nr, null, null) }
            if (nett == "hotell") return ko.addLast { vakt.svar(nr, 200, "<html>Logg inn</html>") }
            nett.toIntOrNull()?.let { return ko.addLast { vakt.svar(nr, it, "{\"feil\":\"x\"}") } }
            o.optJSONArray("fatt")?.let { a -> for (i in 0 until a.length()) alarmer[a.getString(i)]?.put("fatt", naa) }
            val g = o.optJSONObject("gjor")
            if (g != null && !nei) sett(g.getString("id"), "Berit", true, g.getString("svar"))
            val ut = svar ?: JSONObject().put("hva", "vakt").put("naa", naa).put("om", 10).put("ute", 12).put("andre", 1).put("alarmer", JSONArray(alarmer.values.toList())).put("nei", if (g != null && nei) g else JSONObject.NULL)
            val t = ut.toString()
            ko.addLast { vakt.svar(nr, 200, t) }
        }
        fun sett(id: String, navn: String, meg: Boolean, svar: String) {
            val a = alarmer[id] ?: return
            a.put("sett", JSONObject().put("tid", naa).put("navn", navn).put("meg", meg).put("svar", if (svar == "sett" && a.getString("slag") in listOf("hjelp", "vei")) JSONObject.NULL else svar))
        }
        override fun lyd(hva: Vaktlyd, id: String?) {
            lyder += Triple(naa, hva, id)
            if (hva == Vaktlyd.ALARM && svarer) ko.addLast { if (id != null) vakt.spilt(id) else vakt.provSpilt() }
        }
        override fun stille() { stille++ }
        override fun hores() = kanHore
        override fun endret() = Unit
        override fun slipp(grunn: String) { slutt += grunn }
        fun svarene() { while (ko.isNotEmpty()) ko.removeFirst()() }
        fun alarm(slag: String, nr: Int = 7, leder: Boolean = false): String = "$slag-$nr-$naa".also { alarmer[it] = JSONObject().put("id", it).put("slag", slag).put("nr", nr).put("navn", "Rev").put("tid", naa).put("fatt", JSONObject.NULL).put("sett", JSONObject.NULL).put("leder", leder).put("lest", JSONObject.NULL) }
    }

    private val t = Prove()
    private lateinit var vakt: Vakt

    private fun begynn() {
        vakt = Vakt(VaktLager(File(mappe.root, "vakt")), Klokke({ t.naa + t.skjev }, { t.naa - FRA + 5_000_000 }, { t.oppstart }), t)
    }

    private fun gaa(sekunder: Int) = repeat(sekunder) {
        t.naa += 1000
        vakt.tikk()
        t.svarene()
    }

    private fun paa() {
        t.alarmer.clear()
        vakt.start(V, "3", false, STI)
        t.svarene()
        vakt.prov()
        t.svarene()
        vakt.bekreft()
        t.svarene()
        gaa(20)
        t.lyder.clear()
        t.inn.clear()
    }

    private fun hva() = vakt.tilstand().getString("hva")
    private fun lyder(hva: Vaktlyd) = t.lyder.filter { it.second == hva }

    @Before
    fun start() = begynn()

    @Test
    fun `spør hvert tiende sekund, og alarmen høres innen elleve`() {
        paa()
        gaa(60)
        assertEquals(6, t.inn.size)
        assertTrue("Stille når alt er kjent og ingen trenger noe", t.lyder.isEmpty())
        for (etter in 0..10) { // knappen slippes på alle tidspunkter mellom to spørsmål
            gaa(etter)
            t.lyder.clear()
            val da = t.naa
            val id = t.alarm("hjelp", etter + 1)
            gaa(12)
            val l = lyder(Vaktlyd.ALARM).first { it.third == id }
            assertTrue("${l.first - da}", l.first - da <= 11_000)
            assertFalse("Tjeneren får vite at den er spilt", t.alarmer.getValue(id).isNull("fatt"))
            vakt.trykk(id, "kommer")
            t.svarene()
        }
    }

    @Test
    fun `alarmen gjentas til noen har svart, og ett trykk er nok`() {
        paa()
        val id = t.alarm("hjelp")
        gaa(190)
        val mellom = lyder(Vaktlyd.ALARM).map { it.first }.zipWithNext { a, b -> (b - a) / 1000 }
        assertTrue("$mellom", mellom.take(7).all { it == 8L } && mellom.drop(9).let { l -> l.isNotEmpty() && l.all { it == 30L } })
        vakt.trykk(id, "kommer")
        t.svarene()
        t.lyder.clear()
        gaa(300)
        assertTrue("Stille når barnet har fått svar: ${t.lyder}", t.lyder.isEmpty())
        assertEquals("kommer", t.alarmer.getValue(id).getJSONObject("sett").getString("svar"))
    }

    @Test
    fun `ble lyden ikke hørt, får ikke tjeneren vite at den er spilt`() {
        paa()
        t.svarer = false
        val id = t.alarm("hjelp")
        gaa(60)
        assertTrue(t.alarmer.getValue(id).isNull("fatt"))
    }

    @Test
    fun `mistet kontakt og langt utenfor kommer sjeldnere, og «Sett» stopper dem`() {
        paa()
        val a = t.alarm("borte", 3)
        val b = t.alarm("ute", 4)
        gaa(620)
        assertEquals(6, lyder(Vaktlyd.ALARM).size)
        vakt.trykk(a, "sett")
        vakt.trykk(b, "sett")
        t.svarene()
        t.lyder.clear()
        gaa(620)
        assertTrue("Her er det ikke noe barn som venter på svar: ${t.lyder}", t.lyder.isEmpty())
    }

    @Test
    fun `uten svar fra tjeneren sier vakten det, også med lyd`() {
        for (nett in listOf("nei", "henger", "hotell", "500", "503", "429", "400")) {
            t.nett = "ja"
            vakt.stopp()
            paa()
            t.nett = nett
            gaa(20)
            assertEquals(nett, "vakt", hva())
            gaa(20)
            assertEquals(nett, "borte", hva())
            assertTrue(nett, t.lyder.isEmpty())
            gaa(30)
            assertEquals(nett, 1, lyder(Vaktlyd.BORTE).size)
            gaa(240)
            assertEquals(nett, 3, lyder(Vaktlyd.BORTE).size)
            t.nett = "ja"
            gaa(15)
            assertEquals(nett, "vakt", hva())
            assertEquals(nett, 1, lyder(Vaktlyd.IGJEN).size)
        }
    }

    @Test
    fun `treneren kan stoppe lyden når kontakten er borte, men teksten står, og neste gang høres den igjen`() {
        paa()
        t.nett = "nei"
        gaa(75)
        vakt.stopLyden()
        t.lyder.clear()
        gaa(300)
        assertTrue(t.lyder.isEmpty())
        assertEquals("borte", hva())
        t.nett = "ja"
        gaa(10)
        t.nett = "nei"
        gaa(80)
        assertEquals(1, lyder(Vaktlyd.BORTE).size)
    }

    @Test
    fun `en alarm vi vet om, bråker videre når nettet er borte`() {
        paa()
        t.alarm("hjelp")
        gaa(12)
        t.nett = "nei"
        t.lyder.clear()
        gaa(180)
        assertTrue(lyder(Vaktlyd.ALARM).size >= 5)
        assertTrue(lyder(Vaktlyd.BORTE).isNotEmpty())
    }

    @Test
    fun `et svar som ikke kommer fram, er ikke sendt, og treneren får vite det`() {
        paa()
        val id = t.alarm("hjelp")
        gaa(12)
        t.nett = "nei"
        vakt.trykk(id, "kommer")
        t.svarene()
        val a = vakt.tilstand().getJSONArray("alarmer").getJSONObject(0)
        assertEquals("kommer", a.getString("sender"))
        assertTrue("Ikke vist som sett", a.isNull("sett"))
        t.lyder.clear()
        gaa(20)
        assertEquals(1, lyder(Vaktlyd.IKKE_SENDT).size)
        begynn() // appen drepes
        t.nett = "ja"
        gaa(5)
        assertEquals("Svaret er ikke glemt", "kommer", t.alarmer.getValue(id).getJSONObject("sett").getString("svar"))
    }

    @Test
    fun `stoppet lyd uten svar til barnet gir en påminnelse hvert minutt`() {
        paa()
        val id = t.alarm("hjelp")
        gaa(15)
        vakt.stopLyden()
        t.svarene()
        t.lyder.clear()
        gaa(55)
        assertTrue("${t.lyder}", t.lyder.isEmpty())
        gaa(130)
        assertEquals(3, lyder(Vaktlyd.MINN).size)
        vakt.trykk(id, "kommer")
        t.svarene()
        t.lyder.clear()
        gaa(200)
        assertTrue(t.lyder.isEmpty())
        vakt.trykk(id, "sett")
        gaa(12)
        assertEquals("Sett tar aldri bort et svar", "kommer", t.alarmer.getValue(id).getJSONObject("sett").getString("svar"))
    }

    @Test
    fun `kan ikke barnets telefon lede, bråker alarmen igjen til treneren velger noe annet`() {
        paa()
        val id = t.alarm("hjelp", leder = true)
        gaa(12)
        t.nei = true
        t.lyder.clear()
        vakt.trykk(id, "stemmen")
        t.svarene()
        t.alarmer.getValue(id).put("leder", false)
        gaa(12)
        assertTrue(lyder(Vaktlyd.ALARM).isNotEmpty())
        t.nei = false
        assertThrows(Nei::class.java) { vakt.trykk(id, "stemmen") }
        assertThrows(Nei::class.java) { vakt.trykk("hjelp-9-1", "kommer") }
        assertThrows(Nei::class.java) { vakt.trykk(id, "hei") }
    }

    @Test
    fun `en annen trener gjør det bare stille her når barnet har fått svar`() {
        paa()
        val id = t.alarm("hjelp")
        gaa(12)
        t.sett(id, "Anne", false, "sett")
        t.lyder.clear()
        gaa(60)
        assertTrue("Anne stoppet bare lyden hos seg selv", lyder(Vaktlyd.ALARM).size >= 2)
        val foer = t.stille
        t.sett(id, "Anne", false, "kommer")
        gaa(6)
        assertTrue(t.stille > foer)
        t.lyder.clear()
        gaa(120)
        assertTrue(t.lyder.isEmpty())
    }

    @Test
    fun `drept midt i en alarm, den er der og bråker når appen starter igjen, også uten nett`() {
        paa()
        t.alarm("hjelp")
        gaa(12)
        t.nett = "nei"
        begynn()
        assertTrue(vakt.gaar)
        assertEquals("Vet ikke noe før tjeneren har svart", "borte", hva())
        t.lyder.clear()
        gaa(3)
        assertEquals(1, lyder(Vaktlyd.ALARM).size)
        t.oppstart = 5 // telefonen slås av og på
        begynn()
        gaa(70)
        assertTrue(lyder(Vaktlyd.BORTE).isNotEmpty())
    }

    @Test
    fun `når vakten er over, får treneren vite det, og alt er slettet`() {
        for ((nett, svar) in listOf("401" to null, "ja" to "ferdig", "ja" to "gammel")) {
            t.svar = null
            t.nett = "ja"
            paa()
            t.nett = nett
            t.svar = svar?.let { JSONObject().put("hva", "slutt").put("grunn", it) }
            gaa(12)
            assertEquals("slutt", hva())
            assertEquals(svar ?: "gammel", t.slutt.last())
            assertEquals(1, lyder(Vaktlyd.SLUTT).size)
            assertFalse(File(mappe.root, "vakt").exists())
        }
        File(mappe.root, "vakt").mkdirs()
        File(mappe.root, "vakt/okt").writeText("{\"billett\":\"v3\"}")
        begynn()
        assertTrue("En ødelagt fil er ikke stille", vakt.tapt && hva() == "slutt")
    }

    @Test
    fun `vakten teller ikke før prøvealarmen er hørt, og sier fra når telefonen er lydløs`() {
        vakt.start(V, "3", false, STI)
        t.svarene()
        assertFalse(t.inn.last().second.getBoolean("hort"))
        t.kanHore = "lydlos"
        assertEquals("lydlos", assertThrows(Nei::class.java) { vakt.bekreft() }.feil)
        assertFalse(vakt.tilstand().getBoolean("prov"))
        t.kanHore = "ja"
        assertThrows("Ingen har spilt den ennå", Nei::class.java) { vakt.bekreft() }
        t.svarer = false
        vakt.prov()
        t.svarene()
        assertThrows("Telefonen slapp den ikke gjennom", Nei::class.java) { vakt.bekreft() }
        t.svarer = true
        vakt.prov()
        t.svarene()
        vakt.bekreft()
        t.svarene()
        assertTrue(t.inn.last().second.getBoolean("hort"))
        gaa(5)
        t.kanHore = "lydlos"
        gaa(2)
        assertEquals("Tjeneren får vite det med en gang", "lydlos", t.inn.last().second.getString("hores"))
        for (feil in listOf("//annet.no/x", "https://annet.no", "", "/trygg/trenerx", "/styring", "/trygg/trener/a b")) assertThrows(feil, Nei::class.java) { vakt.start(V, "3", false, feil) }
        assertThrows(Nei::class.java) { vakt.start("b3-0000prove0000prove0000prove", "3", false, STI) }
        assertEquals("Et galt kall tar ikke bort vakten som går", "3", vakt.tilstand().getString("id"))
    }

    @Test
    fun `en alarm med ukjent slag eller mangler blir ikke borte`() {
        paa()
        t.alarmer["ny-1"] = JSONObject().put("id", "ny-1").put("slag", "noe-nytt")
        gaa(30)
        assertTrue(lyder(Vaktlyd.ALARM).size >= 2)
        vakt.trykk("ny-1", "sett")
    }

    @Test
    fun `varselet sier aldri mer enn vi vet, og navnet bare når treneren har valgt det`() {
        val ord = Ord(File("../../felles/tekster/nb.json").readText())
        fun v() = ord.vakt(vakt.tilstand(), t.naa) { "14.32" }
        vakt.start(V, "3", false, STI)
        assertEquals("Du får ikke alarmer nå", v().tittel)
        assertEquals("Vakten starter. Du får ikke alarmer ennå.", v().tekst)
        t.svarene()
        assertEquals("Vakt på. 12 ute.", v().tittel)
        assertEquals("Hør prøvealarmen før treningen starter. Sjekket kl. 14.32.", v().tekst)
        vakt.prov()
        t.svarene()
        vakt.bekreft()
        t.svarene()
        val id = t.alarm("hjelp", leder = true)
        t.alarm("borte", 8)
        gaa(12)
        assertEquals("Et barn trenger hjelp", v().tittel)
        assertEquals("Har ikke fått svar. 1 til venter.", v().tekst)
        assertEquals(listOf("kommer", "stemmen", "stien"), v().svar)
        vakt.start(V, "3", true, STI)
        assertEquals("Rev trenger hjelp", v().tittel)
        t.nett = "nei"
        vakt.trykk(id, "kommer")
        assertEquals("Ikke hørt fra Rev på 5 minutter", v().tittel)
        assertEquals(listOf("sett"), v().svar)
        t.svarene()
        t.alarmer.clear()
        t.nett = "ja"
        gaa(6)
        t.nett = "nei"
        gaa(40)
        assertEquals("Du får ikke alarmer nå", v().tittel)
        assertEquals("Ikke kontakt siden kl. 14.32. Se etter barna selv.", v().tekst)
        vakt.stopp()
        assertEquals("Vakten er av", v().tittel)
        assertNull(v().alarm)
    }
}

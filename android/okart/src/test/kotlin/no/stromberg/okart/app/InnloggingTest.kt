package no.stromberg.okart.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class InnloggingTest {
    @get:Rule
    val mappe = TemporaryFolder()
    private var klokke = 1_800_000_000_000L
    private var nr = 0
    private val id = "no.stromberg.okart.prove"
    private val fil by lazy { File(mappe.root, "inn") }
    private fun ny() = Innlogging(fil, id, { klokke }) { n -> ByteArray(n) { (it * 7 + nr).toByte() }.also { nr++ } }
    private val kode = "k".repeat(43)

    @Test
    fun `adressen har avtrykket, og aldri hemmeligheten`() {
        val i = ny()
        val url = i.start("google", "/vis?k=12&l=æ")
        assertTrue(url, Regex("/inn/google\\?id=no\\.stromberg\\.okart\\.prove&app=[\\w-]{43}&til=%2Fvis%3Fk%3D12%26l%3D%C3%A6").matches(url))
        val s = i.svar("$id:/inn?kode=$kode") as Innlogging.Svar.Kode
        assertEquals(43, s.hemmelighet.length)
        assertFalse(s.hemmelighet in url)
        assertEquals("/vis?k=12&l=æ", s.til)
        assertNotEquals(url, i.start("google", "/vis?k=12&l=æ"))
    }

    @Test
    fun `avtrykket er det samme som tjeneren regner ut`() {
        val url = Innlogging(fil, id, { klokke }) { ByteArray(it) }.start("microsoft", "/")
        assertTrue(url, "app=DwBzhbb51LfusnSGBa_hqYSgo7-j8BTQnip4TOnlzRo&" in url) // SHA-256 av 43 A-er
    }

    @Test
    fun `et svar ingen har bedt om, og det samme svaret en gang til, blir oversett`() {
        assertNull(ny().svar("$id:/inn?kode=$kode"))
        val i = ny()
        i.start("google", "/")
        assertTrue(i.svar("$id:/inn?kode=$kode") is Innlogging.Svar.Kode)
        assertNull(i.svar("$id:/inn?kode=$kode"))
        assertFalse(fil.exists())
    }

    @Test
    fun `hemmeligheten er der når appen er startet på nytt, men ikke etter elleve minutter`() {
        ny().start("google", "/vis?k=1")
        assertEquals("/vis?k=1", ny().svar("$id:/inn?kode=$kode")?.til)
        ny().start("google", "/")
        klokke += Innlogging.LENGST + 1
        ny().rydd()
        assertFalse(fil.exists())
        ny().start("google", "/")
        klokke -= 5000 // klokka er stilt tilbake
        assertNull(ny().svar("$id:/inn?kode=$kode"))
    }

    @Test
    fun `noe annet enn avtalen blir oversett, og forsøket som går, er i fred`() {
        val i = ny()
        i.start("google", "/")
        val galt = listOf("no.stromberg.okart:/inn?kode=$kode", "$id:/inn?kode=kort", "$id:/inn?kode=$kode&til=//eksempel.no", "$id://inn?kode=$kode", "$id:/inn", "$id:/inn?feil=noe-annet", "$id:/ut?kode=$kode", "https://omap.stromberg.no/inn?kode=$kode", "$id:/inn?kode=$kode\n", "")
        for (a in galt) assertNull(a, i.svar(a))
        assertEquals("avbrutt", (i.svar("$id:/inn?feil=avbrutt") as Innlogging.Svar.Feil).ord)
    }

    @Test
    fun `siden kan ikke be om et annet sted`() {
        for (til in listOf("//eksempel.no", "/\\eksempel.no", "https://eksempel.no", "", "vis", "/vis k", "/a\nb")) assertEquals(til, "ugyldig", assertThrows(Nei::class.java) { ny().start("google", til) }.feil)
        assertEquals("ugyldig", assertThrows(Nei::class.java) { ny().start("eksempel", "/") }.feil)
        assertFalse(fil.exists())
        assertEquals("/inn?feil=avbrutt&til=%2Fvis%3Fk%3D1", Innlogging.feilside("avbrutt", "/vis?k=1"))
    }
}

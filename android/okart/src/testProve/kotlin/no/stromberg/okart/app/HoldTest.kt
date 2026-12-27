package no.stromberg.okart.app

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class HoldTest {
    private val tall = Hjelpetall(JSONObject(File("../../felles/lyd/hjelp.json").readText()))
    private fun knapp() = Hold(tall).apply { ned(1000) }

    @Test
    fun `ti sekunder er et rop, og kommer bare én gang`() {
        assertEquals(10, tall.sekunder)
        val h = knapp()
        val rop = (1000L..14_000 step 30).filter { h.tikk(it) }
        assertEquals(1, rop.size)
        assertTrue("${rop[0]}", rop[0] in 11_100..11_200)
        assertFalse(h.holder)
        assertFalse(h.opp(11_200))
    }

    @Test
    fun `ett pip i sekundet, og to i sekundet mot slutten`() {
        val h = knapp()
        val pip = (1000L..12_000 step 10).mapNotNull { t -> h.pip(t)?.let { it to t - 1000 } }
        assertEquals((0L..6000 step 1000).toList(), pip.filter { it.first == "pip" }.map { it.second })
        assertEquals((7000L..9500 step 500).toList(), pip.filter { it.first == "slutt" }.map { it.second })
        val treg = knapp()
        treg.pip(1000)
        assertEquals("Pip telefonen ikke rakk, tas ikke igjen", "pip", treg.pip(5400))
        assertNull(treg.pip(5500))
        assertNull(Hold(tall).pip(1000))
    }

    @Test
    fun `nedtellingen går fra ti til én`() {
        val h = knapp()
        assertEquals((10 downTo 1).toList(), (0L..9999 step 50).map { h.igjen(1000 + it) }.distinct())
        assertEquals(1, h.igjen(11_050))
        assertEquals(0.5f, h.andel(6000), 0.01f)
    }

    @Test
    fun `et for kort trykk er ikke et rop, selv om telefonen sto stille da fingeren slapp`() {
        for (slapp in listOf(1300L, 6000, 10_999)) for (vaaknet in listOf(11_000L, 12_500, 20_000)) {
            val h = knapp()
            assertFalse(h.tikk(1030))
            assertFalse("Telefonen våknet, og har ikke lest slippet ennå", h.tikk(vaaknet))
            assertFalse(h.opp(slapp))
            assertFalse(h.tikk(vaaknet + 500))
        }
    }

    @Test
    fun `et langt nok trykk går ikke tapt når telefonen sto stille`() {
        val h = knapp()
        assertFalse(h.tikk(9000))
        assertFalse(h.tikk(14_000))
        assertTrue("Fingeren slapp etter 10,2 sekunder", h.opp(11_200))
        h.ned(20_000)
        assertTrue("Slippet leses før noe annet", h.opp(30_000))
    }

    @Test
    fun `en ny gang begynner på ti`() {
        val h = knapp()
        h.pip(1000)
        h.avbryt()
        assertFalse(h.tikk(15_000))
        assertFalse(h.opp(15_000))
        h.ned(16_000)
        assertEquals(10, h.igjen(16_010))
        assertEquals("pip", h.pip(16_010))
    }

    @Test
    fun `sendt går oppover, og ikke sendt går nedover`() {
        val hz = { navn: String -> tall.lyd(navn).lyd.toner.map { it.hz } }
        assertEquals(hz("sendt").sorted(), hz("sendt"))
        assertEquals(hz("ikke").sortedDescending(), hz("ikke"))
        assertEquals(1050, tall.lyd("sendt").lyd.ms)
        for (navn in listOf("pip", "slutt", "sendt", "ikke")) assertTrue(navn, tall.lyd(navn).lyd.bolge().maxOf { it.toInt() } > 25_000)
    }
}

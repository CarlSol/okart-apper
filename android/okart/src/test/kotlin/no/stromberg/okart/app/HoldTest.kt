package no.stromberg.okart.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HoldTest {
    @Test
    fun `to sekunder er et rop, og kommer bare én gang`() {
        val h = Hold()
        h.ned(1000)
        val rop = (1000L..4000 step 30).filter { h.tikk(it) }
        assertEquals(1, rop.size)
        assertTrue("${rop[0]}", rop[0] in 3100..3200)
        assertFalse(h.holder)
        assertFalse(h.opp(4100))
    }

    @Test
    fun `et kort trykk er ikke et rop, selv om telefonen sto stille da fingeren slapp`() {
        for (slapp in listOf(1300L, 1900, 2999)) for (vaaknet in listOf(3000L, 3500, 9000)) {
            val h = Hold()
            h.ned(1000)
            assertFalse(h.tikk(1030))
            assertFalse("Telefonen våknet, og har ikke lest slippet ennå", h.tikk(vaaknet))
            assertFalse(h.opp(slapp))
            assertFalse(h.tikk(vaaknet + 500))
        }
    }

    @Test
    fun `et langt trykk går ikke tapt når telefonen sto stille`() {
        val h = Hold()
        h.ned(1000)
        assertFalse(h.tikk(1030))
        assertFalse(h.tikk(5000))
        assertTrue("Fingeren slapp etter 2,2 sekunder", h.opp(3200))
        h.ned(6000)
        assertTrue("Slippet leses før noe annet", h.opp(8000))
    }

    @Test
    fun `gled fingeren av, er det ikke et rop`() {
        val h = Hold()
        h.ned(0)
        assertEquals(0.5f, h.andel(1000), 0.01f)
        h.avbryt()
        assertFalse(h.tikk(5000))
        assertFalse(h.opp(5000))
        assertEquals(0f, h.andel(5000), 0f)
    }
}

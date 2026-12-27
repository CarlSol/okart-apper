package no.stromberg.okart.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VidereTest {
    /** En løper rett nordover. Posten tas når sekund er 0. fart er meter i sekundet for hvert sekund. */
    private class Loper(val fart: (Int) -> Double) {
        val v = Videre()
        var meter = 0.0

        fun til(sekund: Int) = v.sted(-27.0, 65.0 + meter / 111_320, sekund * 1000L)

        fun gaa(fra: Int, til: Int) {
            for (s in fra..til) {
                til(s)
                if (s < til) meter += fart(s)
            }
        }
    }

    @Test
    fun `den som løper videre, hører ingenting mer enn 15 meter fra posten`() {
        for (fart in listOf(3.0, 4.0, 5.0, 6.0)) {
            val l = Loper { fart }
            l.gaa(-5, 0)
            l.v.begynn()
            assertEquals("$fart m/s", 15 / fart * 1000, l.v.igjen(0)!!.toDouble(), 30.0)
            l.meter += fart
            l.til(1)
            assertEquals("$fart m/s, ett sekund etter", 15 / fart * 1000 - 1400, l.v.igjen(1400)!!.toDouble(), 30.0)
            assertFalse(l.v.staar())
        }
    }

    @Test
    fun `den som er langt unna, skal ha det stille nå`() {
        val l = Loper { 8.0 }
        l.gaa(-3, 0)
        l.v.begynn()
        l.meter += 16
        l.til(2)
        assertEquals(0L, l.v.igjen(2000))
    }

    @Test
    fun `den som står ved posten, får varselet én gang til, men ikke den som stopper og løper videre`() {
        val staar = Loper { if (it < 0) 3.0 else 0.0 }
        staar.gaa(-5, 0)
        staar.v.begynn()
        staar.gaa(1, 4)
        assertTrue(staar.v.staar())
        assertTrue(staar.v.igjen(4000)!! > 5000)
        val videre = Loper { if (it < 0) 5.0 else if (it < 2) 0.5 else 4.0 }
        videre.gaa(-5, 0)
        videre.v.begynn()
        videre.gaa(1, 4)
        assertFalse(videre.v.staar())
    }

    @Test
    fun `uten posisjon vet vi ingenting`() {
        val v = Videre()
        v.begynn()
        assertNull(v.igjen(0))
        assertFalse(v.staar())
    }
}

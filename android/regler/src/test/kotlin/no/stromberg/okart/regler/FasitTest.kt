package no.stromberg.okart.regler

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Alle appene må svare likt med fasiten. */
class FasitTest {
    private fun prov(slag: String, minst: Int) {
        val alle = les("fasit/fasit.json").getJSONArray(slag)
        assertTrue("Fasiten har bare ${alle.length()} løp i $slag", alle.length() >= minst)
        val feil = (0 until alle.length()).map { Lop(alle.getJSONObject(it)) }.mapNotNull { l ->
            val svar = spill(Postlop(l.loype).apply { begynn(0) }, l.punkter, l.trykk)
            if (svar == l.svar) null else "${l.navn}: skulle vært ${l.svar}, men ble $svar"
        }
        assertEquals("Løp med feil svar:\n${feil.joinToString("\n")}\n", 0, feil.size)
    }

    @Test fun `alle løpene gir samme svar`() = prov("lop", 122)

    @Test fun `løpene med knappetrykk gir samme svar`() = prov("medtrykk", 14)
}

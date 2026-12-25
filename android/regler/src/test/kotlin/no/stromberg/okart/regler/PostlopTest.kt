package no.stromberg.okart.regler

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Det fasiten ikke prøver: å fortsette et løp, spørsmålet før «Jeg er ved posten», trykk som kommer for sent, og løyper som ikke er hele. */
class PostlopTest {
    private val tall = les("fasit/regler.json").tall()
    private val steder = listOf(
        listOf(0.0, 0.0, 3000.0, 4000.0),
        listOf(1.0, 31.0, 3800.0, 4000.0),
        listOf(1.0, 32.0, 3800.0, 3380.0),
        listOf(1.0, 33.0, 4420.0, 3380.0),
        listOf(2.0, 0.0, 4420.0, 4000.0),
    )
    private val loype = checkNotNull(Loype.fra(1, steder, tall))

    private fun begynt() = Postlop(loype).apply { begynn(0) }

    /** Løperen står ved post [i], med én måling i sekundet. */
    private fun staar(i: Int, sekunder: IntRange) = sekunder.map { Maaling(loype.steder[i].x, loype.steder[i].y, 5.0, it * 1000L) }

    private fun fasit(navn: String): Lop {
        val alle = les("fasit/fasit.json").getJSONArray("lop")
        return (0 until alle.length()).map { alle.getJSONObject(it) }.first { it.getString("navn") == navn }.let { Lop(it) }
    }

    @Test fun `løpet fortsetter der det var når appen har stoppet`() {
        val l = fasit("god GPS 1")
        for (k in 0 until l.svar.size - 1) {
            val stopp = l.svar[k].substringBefore(' ').toLong() + 3000
            val (foer, etter) = l.punkter.partition { it.tid <= stopp }
            val gammel = Postlop(l.loype).apply { begynn(0) }
            assertEquals(l.svar.take(k + 1), spill(gammel, foer))
            val ny = Postlop(l.loype, gammel.tilstand)
            assertEquals(k + 2, ny.neste)
            assertEquals(l.svar.drop(k + 1), spill(ny, etter))
            assertEquals(l.svar.size, ny.tilstand.tatt.size)
            assertEquals(0L, ny.tilstand.start)
            assertEquals(ny.tilstand.slutt, ny.tilstand.tatt[4]?.tid)
        }
    }

    @Test fun `det løperen gjorde før den siste posten, teller heller ikke når appen har startet på nytt`() {
        val tatt = begynt().apply { knapp(1, 60_000, null) }
        assertEquals(listOf("62000 post 2"), spill(Postlop(loype, tatt.tilstand), staar(2, 50..70)))
        val hoppet = begynt().apply { hoppOver(1, 60_000) }
        assertEquals(listOf("52000 post 2"), spill(Postlop(loype, hoppet.tilstand), staar(2, 50..70)))
    }

    @Test fun `tilstanden er ferdig når den er hentet, og et ferdig løp fortsetter ikke`() {
        val lop = begynt()
        val foer = lop.tilstand
        lop.knapp(1, 10_000, null)
        lop.hjelp(12_000)
        assertEquals(Tilstand(start = 0), foer)
        assertEquals(Tilstand(start = 0, tatt = mapOf(1 to Tatt(10_000, Hvordan.KNAPP, null, null)), hjelp = listOf(12_000)), lop.tilstand)
        lop.avslutt(20_000)
        lop.avslutt(30_000)
        lop.hjelp(31_000)
        assertEquals(20_000L, lop.tilstand.slutt)
        assertEquals(listOf(12_000L), lop.tilstand.hjelp)
        val ny = Postlop(loype, lop.tilstand)
        assertEquals(emptyList<String>(), spill(ny, staar(2, 40..50)))
        assertEquals(lop.tilstand, ny.tilstand)
    }

    @Test fun `tidene kan være millisekunder siden 1970`() {
        val l = fasit("korte hopp i GPS-en 3")
        val start = 1_700_000_000_000L
        val lop = Postlop(l.loype).apply { begynn(start) }
        val svar = spill(lop, l.punkter.map { it.copy(tid = it.tid + start) })
        assertEquals(l.svar.map { "${it.substringBefore(' ').toLong() + start} ${it.substringAfter(' ')}" }, svar)
        assertEquals(1, lop.tilstand.hull.size)
        assertEquals(start + 61_838, lop.tilstand.hull[0][1])
    }

    @Test fun `appen spør før «Jeg er ved posten» når GPS-en ikke er enig`() {
        val lop = begynt()
        val (_, _, x, y) = loype.steder[1]
        assertEquals(Tvil.UTEN, lop.tviler(1, null))
        assertEquals(Tvil.UTEN, lop.tviler(1, Maaling(x, y, 25.1, 0)))
        assertEquals(Tvil.UTEN, lop.tviler(1, Maaling(x, y, Double.NaN, 0)))
        assertEquals(Tvil.UTEN, lop.tviler(1, Maaling(x, y, -1.0, 0)))
        assertEquals(Tvil.NEI, lop.tviler(1, Maaling(x, y, 25.0, 0)))
        assertEquals(Tvil.NEI, lop.tviler(1, Maaling(x, y + 37.7, 8.0, 0))) // 25 + 1,6 · 8 = 37,8
        assertEquals(Tvil.LANGT, lop.tviler(1, Maaling(x, y + 37.9, 8.0, 0)))
    }

    @Test fun `et trykk som kommer etter at GPS-en tok posten, endrer ingenting`() {
        val lop = begynt()
        assertEquals(listOf("3000 post 1"), spill(lop, staar(1, 1..5)))
        val foer = lop.tilstand
        assertNull(lop.knapp(1, 6000, null))
        lop.hoppOver(1, 6000)
        for (i in listOf(-1, 0, 4, 99)) { // starten, målet før alt er tatt, og plasser som ikke finnes
            assertNull(lop.knapp(i, 6000, null))
            lop.hoppOver(i, 6000)
        }
        assertEquals(foer, lop.tilstand)
        lop.hoppOver(2, 7000)
        assertNull(lop.knapp(2, 8000, null))
        assertNotNull(lop.knapp(3, 9000, null))
        assertEquals(Hendelse(Hva.MAAL, 4, 10_000), lop.knapp(4, 10_000, null))
        assertNull(lop.knapp(4, 11_000, null))
        assertEquals(10_000L, lop.tilstand.slutt)
        assertNull(Postlop(loype).knapp(1, 1000, null))
    }

    @Test fun `resultatet får med hvor langt unna telefonen mente løperen var`() {
        val lop = begynt()
        val post = loype.steder[1]
        lop.knapp(1, 1000, Maaling(post.x + 18.4, post.y, 40.6, 1000)) // for grov til å brukes av reglene, men løperen skal få vite det
        assertEquals(Tatt(1000, Hvordan.KNAPP, 18, 41), lop.tilstand.tatt[1])
        lop.knapp(2, 2000, Maaling(post.x, post.y, Double.NaN, 2000))
        assertEquals(Tatt(2000, Hvordan.KNAPP, null, null), lop.tilstand.tatt[2])
    }

    @Test fun `målinger uten et ekte sted eller en ekte feil brukes ikke`() {
        val (_, _, x, y) = loype.steder[1]
        for (d in listOf(Maaling(x, y, Double.NaN, 0), Maaling(x, y, -1.0, 0), Maaling(x, y, Double.POSITIVE_INFINITY, 0), Maaling(Double.NaN, y, 5.0, 0), Maaling(x, Double.NaN, 5.0, 0))) {
            val lop = begynt()
            assertEquals(emptyList<String>(), spill(lop, (1..10).map { d.copy(tid = it * 1000L) }))
            assertTrue(lop.nye.isEmpty())
            assertEquals(listOf("13000 post 1"), spill(lop, staar(1, 11..15))) // og de ødelegger ikke for dem som kommer etterpå
        }
    }

    @Test fun `alle målingene vi tror på, kommer til sporet én gang`() {
        val l = fasit("GPS-en flytter seg til et nytt sted og blir der")
        val lop = Postlop(l.loype).apply { begynn(0) }
        val nye = l.punkter.map { lop.maaling(it); lop.nye }
        val spor = nye.flatten().map { it.tid }
        assertEquals(spor.distinct().sorted(), spor)
        assertEquals(l.punkter.last().tid, spor.last())
        assertTrue(nye.any { it.size > 3 })
    }

    @Test fun `en løype som ikke er hel, kan ikke brukes`() {
        assertEquals(16, tall.size)
        for (navn in tall.keys) assertNull(navn, Regler.fra(tall - navn))
        assertNull(Loype.fra(1, steder, tall - "hull"))
        assertNull(Loype.fra(1, steder, tall + ("darlig" to tall.getValue("bra"))))
        assertNull(Loype.fra(1, steder.take(1), tall))
        assertNull(Loype.fra(1, steder + listOf(listOf(3.0, 0.0, 1.0, 2.0)), tall))
        assertNull(Loype.fra(1, steder + listOf(listOf(1.0, 34.0, 1.0)), tall))
    }

    @Test fun `GPS blir til plass i utsnittet med under 10 cm feil`() {
        val alle = les("plass/plass.json").getJSONArray("steder")
        assertTrue(alle.length() >= 3)
        for (k in 0 until alle.length()) {
            val sted = alle.getJSONObject(k)
            val g = sted.getJSONArray("g").tall()
            val plass = checkNotNull(Plass.fra(g))
            assertNull(Plass.fra(g.drop(1)))
            for ((lon, lat, x, y) in sted.getJSONArray("punkter").lister().map { it.tall() }) {
                val m = plass.maaling(lon, lat, 4.0, 7000)
                val feil = langt(m, Maaling(x, y, 0.0, 0))
                assertTrue("${sted.getString("navn")}: bommer med $feil m på $lon, $lat", feil < 0.1)
                assertEquals(4.0, m.feil, 0.0)
                assertEquals(7000L, m.tid)
            }
        }
    }
}

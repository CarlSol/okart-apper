package no.stromberg.okart.maal

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Oppdiktede logger fra én time, med én ting galt om gangen. */
class DomTest {
    private val fra = 1_000_000L
    private val til = fra + 3_600_000L

    /** En time der alt går bra. De som prøver noe annet, tar bort eller bytter linjer. */
    private fun time(
        puls: (Long) -> Boolean = { true }, gps: (Long) -> Boolean = { true }, sat: (Long) -> Boolean = { true }, likt: (Long) -> Boolean = { false },
        skjerm: (Long) -> Int = { 0 }, lader: Int = 0, hvile: Int = 0, signal: (Int) -> String? = { "1 1 1 10 15 2" }, flytt: Boolean = true, slutt: String? = "ferdig", lengde: Int = 3610,
    ): List<Hendelse> {
        val l = ArrayList<String>()
        l += "${fra - 20_000} start 1700000000000 3600000 300000"
        l += "$fra gps 40 4.2 0 1"
        l += "$fra funnet"
        l += "$fra batteri 80 4000000"
        for (s in 1L..lengde) {
            val ms = fra + s * 1000
            if (sat(s)) l += "${ms - 100} sat 12"
            if (gps(s)) l += "$ms gps 40 4.2 ${if (likt(s)) 1 else 0} ${s + 1}"
            if (puls(s)) l += "$ms puls $ms ${skjerm(s)} $lader $hvile"
            if (flytt && s % 20 == 0L) l += "$ms flytt"
            if (s % 300 == 0L && s <= 3600) signal((s / 300).toInt())?.let { l += "$ms signal ${s / 300} $ms $it" }
        }
        l += "${fra + lengde * 1000L} batteri 75 3750000"
        if (slutt != null) l += "${fra + lengde * 1000L} slutt $slutt"
        return lesLogg(l)
    }

    /** Nettsiden får alt til og med sekund [til], og så ingenting. */
    private fun side(til: Int = 3610, frys: Boolean = false): List<Hendelse> {
        val l = ArrayList<String>()
        for (s in 1..3610) {
            val ms = fra + s * 1000
            l += "${ms + 1} fikk ${s + 1} $ms"
            if (s <= til) {
                l += "${ms + 5} a ${s + 1} $ms"
                l += "${ms + 6} b ${s + 1} $ms"
                l += "${ms + 500} tikk $s"
            }
        }
        if (frys) l += "${fra + til * 1000L + 600} frys"
        return lesLogg(l)
    }

    private fun svar(t: List<Hendelse>, stopp: Stopp? = null, lyd: Merket = Merket.ALLE, rist: Merket = Merket.ALLE) = dom(regn(t, side()), stopp, lyd, rist)

    @Test fun `alt gikk bra`() {
        val t = regn(time(), side())
        assertEquals(Svar.JA, dom(t, null, Merket.ALLE, Merket.ALLE).svar)
        assertEquals(12, t.signalerPlanlagt)
        assertEquals(12, t.spilt)
        assertEquals(1.0, t.lengsteApp, 0.01)
        assertEquals(1.0, t.lengsteGps, 0.01)
        assertEquals(3609.0, t.skjermAv, 1.0)
        assertTrue(t.hullApp.isEmpty() && t.hullGps.isEmpty())
        assertEquals(4.99, t.batteriPerTime!!, 0.02) // 4 Ah er 80 %, så 0,25 Ah er 5 %, på litt over en time
    }

    @Test fun `telefonen satte appen på vent`() {
        val stille = { s: Long -> s !in 1000L..1039L }
        val d = svar(time(puls = stille, gps = stille, sat = stille))
        assertEquals(Svar.NEI, d.svar)
        assertTrue(d.hvorfor, d.hvorfor.contains("satte appen på vent i 41 s"))
    }

    @Test fun `et opphold på ti sekunder er lov`() = assertEquals(Svar.JA, svar(time(puls = { it !in 1000L..1008L })).svar)

    @Test fun `telefonen slo av GPS-en`() {
        val d = svar(time(gps = { it !in 1000L..1059L }, sat = { it !in 1000L..1059L }))
        assertEquals(Svar.NEI, d.svar)
        assertTrue(d.hvorfor, d.hvorfor.contains("slo av GPS-en"))
    }

    @Test fun `dårlig mottak er ikke telefonens skyld`() {
        val kort = regn(time(gps = { it !in 1000L..1059L }), side())
        assertEquals(Grunn.MOTTAK, kort.hullGps.single().grunn)
        assertEquals(Svar.JA, dom(kort, null, Merket.ALLE, Merket.ALLE).svar)
        assertEquals(Svar.VET_IKKE, svar(time(gps = { it !in 1000L..1700L })).svar)
    }

    @Test fun `det samme stedet om igjen teller ikke når GPS-en er av`() {
        val t = regn(time(likt = { it in 1000L..1300L }, sat = { it !in 1000L..1300L }), side())
        assertEquals(Svar.NEI, dom(t, null, Merket.ALLE, Merket.ALLE).svar)
        assertTrue(t.gjentatt > 280)
        assertEquals(Svar.JA, svar(time(likt = { it in 1000L..1300L })).svar) // men står du stille med GPS-en på, er det helt i orden
    }

    @Test fun `appen ble borte`() {
        val t = time(slutt = null, lengde = 1380)
        assertEquals(Svar.NEI, svar(t, Stopp(Stopp.Hvem.TELEFONEN, "")).svar)
        assertTrue(svar(t, Stopp(Stopp.Hvem.TELEFONEN, "")).hvorfor.contains("23 min"))
        assertEquals(Svar.VET_IKKE, svar(t, Stopp(Stopp.Hvem.BRUKEREN, "")).svar)
        assertEquals(Svar.VET_IKKE, svar(t, Stopp(Stopp.Hvem.FEIL, "")).svar)
        assertEquals(Svar.NEI, svar(time(slutt = "telefonen", lengde = 1380)).svar)
    }

    @Test fun `et signal mangler eller er stumt`() {
        assertEquals(Svar.NEI, svar(time(signal = { if (it == 7) null else "1 1 1 10 15 2" })).svar)
        assertEquals(Svar.NEI, svar(time(signal = { if (it > 3) "1 0 1 10 15 2" else "1 1 1 10 15 2" })).svar) // Android 17: spilt, men uten lov
        assertEquals(Svar.NEI, svar(time(signal = { "0 1 1 10 15 2" })).svar)
    }

    @Test fun `en dårlig måling gir ikke noe svar`() {
        assertEquals(Svar.VET_IKKE, svar(time(slutt = "bruker", lengde = 1200)).svar)
        assertEquals(Svar.VET_IKKE, svar(time(lader = 1)).svar)
        assertEquals(Svar.VET_IKKE, svar(time(skjerm = { if (it < 1500) 1 else 0 })).svar)
        assertEquals(Svar.VET_IKKE, svar(time(flytt = false)).svar)
        assertEquals(Svar.VET_IKKE, svar(lesLogg(listOf("1000 start 1700000000000 3600000 300000", "601000 slutt fantIkke"))).svar)
    }

    @Test fun `en feil fra telefonen teller selv om målingen ellers er dårlig`() = assertEquals(Svar.NEI, svar(time(puls = { it !in 1000L..1100L }, lader = 1, slutt = "bruker", lengde = 1200)).svar)

    @Test fun `løperen må merke signalene`() {
        assertEquals(Svar.JA, svar(time(), lyd = Merket.INGEN, rist = Merket.ALLE).svar)
        assertEquals(Svar.JA, svar(time(), lyd = Merket.ALLE, rist = Merket.VET_IKKE).svar)
        assertEquals(Svar.NESTEN, svar(time(), lyd = Merket.NOEN, rist = Merket.INGEN).svar)
        assertEquals(Svar.VET_IKKE, svar(time(), lyd = Merket.VET_IKKE, rist = Merket.VET_IKKE).svar)
    }

    @Test fun `nettsiden stopper etter ett minutt`() {
        val n = regn(time(), side(til = 65, frys = true)).nettside
        assertEquals(64.5, n.stoppet!!, 1.0)
        assertTrue(n.frosset)
        assertTrue("${n.fikk}", n.fikk in 60..66)
        assertTrue(n.framme > 3500)
        assertTrue(omNettsiden(n), omNettsiden(n).contains("Den stoppet 1 min"))
        assertNull(regn(time(), side()).nettside.stoppet)
    }

    @Test fun `hvile og tid`() {
        assertEquals(3609.0, regn(time(hvile = 2), side()).dypHvile, 1.0)
        assertEquals("1,2 s", tid(1.2))
        assertEquals("45 s", tid(45.0))
        assertEquals("58 min 3 s", tid(3483.0))
        assertEquals("60 min", tid(3600.0))
    }
}

package no.stromberg.okart.posisjon

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.math.sqrt

/** Oppdiktede spor. Feilen har en seig del og en som hopper, slik den har under trær. */
class PosisjonTest {
    private val skog = 5.0 // meter, slik telefonen sier det

    /** Én måling i sekundet langs vei. fast: en feil som aldri går over. */
    private fun spor(sek: Int, fro: Long, feil: Double = skog, fast: Punkt? = null, fart: Double? = null, vei: (Int) -> Punkt): List<Maaling> {
        val r = Random(fro)
        val a = exp(-1 / 300.0)
        val s = 0.9 * feil / Filter.R68
        val h = 0.436 * feil / Filter.R68
        var bx = s * r.nextGaussian()
        var by = s * r.nextGaussian()
        return (0 until sek).map { i ->
            bx = bx * a + s * sqrt(1 - a * a) * r.nextGaussian()
            by = by * a + s * sqrt(1 - a * a) * r.nextGaussian()
            val p = vei(i)
            Maaling(Punkt(p.x + (fast?.x ?: bx) + h * r.nextGaussian(), p.y + (fast?.y ?: by) + h * r.nextGaussian()), feil, i * 1000L, Kilde.GPS, fart)
        }
    }

    private val her = Punkt(0.0, 0.0)

    @Test
    fun `stille - filteret er roligere, og lover aldri mer enn det holder`() {
        var innenfor = 0
        var alle = 0
        for (fro in 1L..60) {
            val m = Motor()
            val l = spor(300, fro, fart = 0.0) { her }
            val ut = l.map { m.maaling(it) }
            fun uro(p: List<Punkt>) = median((1 until p.size).map { p[it].til(p[it - 1]) })
            assertTrue(uro(ut.drop(30).map { it.p }) < 0.3 * uro(l.drop(30).map { it.p }))
            assertTrue("feilen må ikke bli for pen", ut.all { it.feil >= 0.5 * skog })
            for (s in ut.drop(60)) {
                alle++
                if (s.p.til(her) <= s.feil) innenfor++
            }
        }
        assertTrue("${innenfor * 100 / alle} av 100 innenfor", innenfor > 0.62 * alle)
    }

    @Test
    fun `fast feil - filteret tar den ikke bort, og sier det`() {
        val m = Motor()
        val sist = spor(1800, 3, fast = Punkt(5.0, 0.0), fart = 0.0) { her }.map { m.maaling(it) }.last()
        assertEquals(5.0, sist.p.x, 1.5)
        assertTrue("etter en halv time: ${sist.feil}", sist.feil >= 2.5)
    }

    @Test
    fun `hopp - et hopp på 30 meter slipper ikke gjennom, og usikkerheten øker mens det varer`() {
        val m = Motor()
        val l = spor(200, 5, fart = 0.0) { her }.map { if (it.tid in 100_000L..104_000L) it.copy(p = Punkt(it.p.x + 30, it.p.y)) else it }
        val ut = l.map { m.maaling(it) }
        assertTrue(ut[104].p.til(ut[99].p) < 2)
        assertTrue(ut[102].feil > 10)
        assertTrue(ut[120].feil < 7)
    }

    @Test
    fun `hopp som blir værende - filteret gir seg etter noen sekunder`() {
        val m = Motor()
        val ut = spor(200, 6, fart = 0.0) { her }.map { if (it.tid >= 100_000L) it.copy(p = Punkt(it.p.x + 30, it.p.y)) else it }.map { m.maaling(it) }
        assertTrue(ut[115].p.x > 20)
    }

    @Test
    fun `gange - filteret henger med rundt svinger`() {
        val m = Motor()
        val vei = { i: Int -> if (i < 100) Punkt(1.2 * i, 0.0) else Punkt(120.0, 1.2 * (i - 100)) }
        val ut = spor(200, 7, feil = 3.0, fart = 1.2, vei = vei).mapIndexed { i, q ->
            m.skritt(q.tid)
            m.maaling(q.copy(retning = if (i < 100) 90.0 else 0.0, fartsfeil = 0.3))
        }
        assertTrue(median(ut.indices.map { ut[it].p.til(vei(it)) }) < 4.5)
        assertFalse(m.loper)
    }

    @Test
    fun `løp i 5 meter i sekundet - telefonens egen posisjon kommer urørt fram`() {
        for (medFart in listOf(true, false)) {
            val m = Motor()
            val l = spor(120, 8, fart = if (medFart) 5.0 else null) { Punkt(5.0 * it, 0.0) }
            val ut = l.map { m.maaling(it) }
            assertTrue(m.loper)
            for (i in 10 until 120) {
                assertEquals(l[i].p, ut[i].p)
                assertEquals(l[i].feil, ut[i].feil, 0.0)
                assertEquals(Kilde.GPS, ut[i].kilde)
            }
        }
    }

    @Test
    fun `jeg står her nå - retter med en gang, og virkningen går over`() {
        val m = Motor()
        val fast = Punkt(6.0, -4.0)
        val l = spor(1200, 9, fast = fast, fart = 0.0) { her }
        l.take(60).forEach { m.maaling(it) }
        m.fest(her, 1.0, 59_500)
        val rett = m.maaling(l[60])
        assertTrue(rett.p.til(her) < 1.5)
        assertTrue(rett.feil < 1.8)
        val sent = l.drop(61).map { m.maaling(it) }.last()
        assertTrue("usikkerheten vokser igjen", sent.feil > rett.feil + 1)
    }

    @Test
    fun `jeg står her nå - sporet rettes også bakover`() {
        val uten = ArrayList<Double>()
        val med = ArrayList<Double>()
        for (fro in 1L..30) {
            val vei = { i: Int -> Punkt(1.0 * i, 0.0) }
            val l = spor(240, fro, fart = 1.0, vei = vei)
            for (fest in listOf(false, true)) {
                val m = Motor(husk = true)
                l.forEach {
                    m.skritt(it.tid)
                    m.maaling(it.copy(retning = 90.0, fartsfeil = 0.3))
                }
                if (fest) m.fest(vei(239), 1.0, 239_500)
                val s = m.etterpaa().filter { it.tid in 150_000L..230_000L }
                (if (fest) med else uten).add(median(s.map { it.p.til(vei((it.tid / 1000).toInt())) }))
            }
        }
        assertTrue("${median(uten)} til ${median(med)}", median(med) < 0.6 * median(uten))
    }

    @Test
    fun `den beste kilden som er fersk vinner`() {
        val m = Motor()
        fun q(k: Kilde, t: Long, x: Double, f: Double) = Maaling(Punkt(x, 0.0), f, t, k, 0.0)
        assertEquals(Kilde.EXT_FIX, m.maaling(q(Kilde.EXT_FIX, 0, 0.0, 0.02)).kilde)
        assertEquals(Kilde.EXT_FIX, m.maaling(q(Kilde.GPS, 1000, 8.0, 5.0)).kilde)
        assertEquals(Kilde.FILTER, (5L..20L).map { m.maaling(q(Kilde.GPS, it * 1000, 8.0, 5.0)) }.last().kilde)
    }

    @Test
    fun `kamera - bevegelsen holder stedet når GPS-en er borte`() {
        val m = Motor()
        spor(60, 11, fart = 0.0) { her }.forEach { m.maaling(it) }
        m.fest(her, 0.5, 59_500)
        val f = Filter()
        f.fest(her, 0.5, 0)
        for (i in 1..50) f.bevegelse(Punkt(1.0, 0.0), 0.05, (i - 1) * 1000L, i * 1000L)
        assertEquals(50.0, f.svar()!!.p.x, 1.5)
        assertTrue(f.svar()!!.feil < 4)
    }

    @Test
    fun `kamera - dreiningen mot nord blir funnet`() {
        val gps = (0..40).map { Punkt(it.toDouble(), 10 * sin(it / 10.0)) }
        val kamera = gps.map { Innretting.drei(it, -70.0) }
        assertEquals(70.0, Innretting.finn(kamera, gps, 3.0)!!.grader, 0.01)
        assertNull("for kort til å si noe", Innretting.finn(kamera.take(6), gps.take(6), 3.0))
    }

    @Test
    fun `mål punkt - avvikere kastes, og ti sekunder lover ikke mer enn telefonen`() {
        val l = spor(10, 12) { her }.toMutableList()
        l[4] = l[4].copy(p = Punkt(60.0, 0.0))
        val kort = Midling.maal(l)!!
        assertEquals(1, kort.kastet)
        assertTrue(kort.feil > 0.9 * skog)
        val lang = Midling.maal(spor(300, 12) { her })!!
        assertTrue(lang.feil < 0.85 * skog && lang.feil >= 0.5 * skog)
        assertNull(Midling.maal(emptyList()))
    }

    @Test
    fun `mål punkt - lengre måling er bedre, og løftet holder`() {
        fun prov(sek: Int) = (1L..300).map { Midling.maal(spor(sek, it) { her })!! }
        val kort = prov(10)
        val lang = prov(300)
        assertTrue(median(lang.map { it.p.til(her) }) < 0.9 * median(kort.map { it.p.til(her) }))
        for (l in listOf(kort, lang)) assertTrue(l.count { it.p.til(her) <= it.feil } > 0.62 * l.size)
    }

    @Test
    fun `to besøk teller bare når det har gått en stund, og uenighet vises`() {
        val a = Punktmaal(Punkt(2.0, 0.0), 3.0, 120, 0, 120.0, 0)
        assertEquals(1, Midling.slaaSammen(listOf(a, a.copy(p = Punkt(-2.0, 0.0), tid = 200_000)))!!.besok)
        val to = Midling.slaaSammen(listOf(a, a.copy(p = Punkt(-2.0, 0.0), tid = 86_400_000)))!!
        assertEquals(0.0, to.p.x, 1e-9)
        assertEquals(3 / sqrt(2.0), to.feil, 1e-9)
        val uenig = Midling.slaaSammen(listOf(a, a.copy(p = Punkt(40.0, 0.0), tid = 86_400_000)))!!
        assertTrue(uenig.uenig && uenig.feil >= 19)
    }

    @Test
    fun `rammen - Oslo havner der Kartverket har den`() {
        // Kartverket, Referanserammer og transformasjoner (2023), tabell 7.7 og 7.14: ITRF2014 i 2020,0 og offisiell EUREF89, i meter fra jordas sentrum
        val gps = grader(3169981.6677, 579956.9722, 5485936.8535)
        val kart = grader(3169982.1455, 579956.5936, 5485936.4647)
        val pl = Plan(kart)
        assertEquals(0.71, pl.til(gps).til(her), 0.05)
        assertTrue(pl.til(Ramme.tilEuref89(gps, 2020.0)).til(her) < 0.03)
    }

    private fun grader(x: Double, y: Double, z: Double): Grader {
        val e2 = 0.00669438002290
        val r = hypot(x, y)
        var b = kotlin.math.atan2(z, r * (1 - e2))
        repeat(9) { b = kotlin.math.atan2(z + e2 * 6378137.0 / sqrt(1 - e2 * sin(b) * sin(b)) * sin(b), r) }
        return Grader(kotlin.math.atan2(y, x) * 180 / PI, b * 180 / PI)
    }

    @Test
    fun `kjente punkter leses fra UTM og grader`() {
        // Regnet ut med et annet program: 10 nord, 30 vest er til havs, i sone 25
        val utm = Kjent.les("Stein, stor; 25; 828928,736; 1106908,854")!!
        assertEquals("Stein stor", utm.navn)
        assertEquals(-30.0, utm.sted.lon, 1e-7)
        assertEquals(10.0, utm.sted.lat, 1e-7)
        assertEquals(utm.sted, Kjent.les("x; 25; 1106908.854; 828928.736")!!.sted)
        assertEquals(Grader(-30.0, 10.0), Kjent.les("B; 10,0; -30")!!.sted)
        for (feil in listOf("", "x", "x; 1", "x; a; b", "; 1; 2", "x; 99; 1; 2", "x; 91; 0")) assertNull(feil, Kjent.les(feil))
    }

    @Test
    fun `målebåndet gir stedet på riktig side`() {
        val a = Punkt(0.0, 0.0)
        val b = Punkt(0.0, 10.0) // rett nord for A, så høyre er øst
        val p = Baand(5.0, hypot(3.0, 6.0), true).sted(a, b)!!
        assertEquals(3.0, p.x, 1e-6)
        assertEquals(4.0, p.y, 1e-6)
        assertEquals(-3.0, Baand(5.0, hypot(3.0, 6.0), false).sted(a, b)!!.x, 1e-6)
        assertNull("når ikke sammen", Baand(3.0, 3.0, true).sted(a, b))
    }

    @Test
    fun `gga leses bare når sjekksummen er riktig`() {
        fun med(s: String) = "\$$s*" + "%02X".format(s.fold(0) { a, c -> a xor c.code })
        assertEquals(Gga(2, 0.9), gga(med("GNGGA,120000.00,1000.0,N,03000.0,W,2,12,0.9,10.0,M,,M,,")))
        assertNull(gga(med("GNGSA,A,3,01,02,03,,,,,,,,,,1.9,1.1,1.5,1")))
        assertNull(gga("\$GNGGA,120000.00,1000.0,N,03000.0,W,1,12,0.9,10.0,M,,M,,*00"))
        assertEquals(Gga(0, null), gga(med("GNGGA,120000.00,,,,,0,00,99.99,,,,,,")))
        for (rot in listOf("", "$", "*", "\$GNGGA*zz", "\$*")) assertNull(gga(rot))
    }

    @Test
    fun `målene fra båndet leses, og tomme linjer hoppes over`() {
        assertEquals("Gran 2" to Baand(8.4, 11.2, true), Baand.les("Gran 2; 8,4; 11.2; Høyre"))
        assertEquals(false, Baand.les("Gran 2;8;11;v")!!.second.hoyre)
        for (feil in listOf("", "Gran 2; ; ; ", "Gran 2; 8; 11", "Gran 2; 8; 11; x")) assertNull(Baand.les(feil))
    }

    @Test
    fun `turen - tre steder, tolv steiner og god tid igjen av to og en halv time`() {
        val k = listOf("Åpen A", "Åpen B", "Li A", "Li B", "Gran A", "Gran B", "Annet").map { Kjent(it, Grader(-30.0, 10.0)) }
        val t = Tur.lag(k)
        assertEquals(12, t.count { it.slag == "stein" })
        assertEquals(Tur.steiner(k), t.filter { it.slag == "stein" }.map { it.navn })
        assertEquals("bare gran prøves uten full måling", listOf("Gran A"), t.filter { !it.full }.map { it.navn })
        assertTrue("${Tur.minutter(t)} minutter", Tur.minutter(t) in 110..140)
        assertTrue(Tur.lag(emptyList()).isEmpty())
        assertEquals(2, Tur.enkel(emptyList()).count { it.slag == "runde" })
    }

    @Test
    fun `rapporten - en hel tur fra loggen`() {
        val aar = 2026.99
        val pl = Plan(Grader(-30.0, 10.0))
        // Det GPS-en ville sagt på et sted i kartets ramme
        fun gps(p: Punkt): Grader {
            val g = pl.fra(p)
            val r = Ramme.tilEuref89(g, aar)
            return Grader(2 * g.lon - r.lon, 2 * g.lat - r.lat)
        }
        val a = Punkt(0.0, 0.0)
        val b = Punkt(15.0, 0.0)
        val stein = Punkt(9.0, -12.0)
        val fast = Punkt(6.0, 3.0)
        val r = Random(4)
        val l = arrayListOf("# en kommentar", "Okart,0,start,1798300000000,prøve", "Okart,0,kjent,Gran A,${pl.fra(a).lon},${pl.fra(a).lat}", "Okart,0,kjent,Gran B,${pl.fra(b).lon},${pl.fra(b).lat}")
        var t = 0L
        fun ett(p: Punkt, fart: Double) {
            t += 1000
            val g = gps(Punkt(p.x + fast.x + r.nextGaussian(), p.y + fast.y + r.nextGaussian()))
            for (navn in listOf("GPS", "FLP")) l += "Fix,$navn,${g.lat},${g.lon},100.0,$fart,6.0,,0,,,${t * 1_000_000},,0,0,,0"
            if (fart > 0) l += "Okart,$t,skritt"
            val v = Innretting.drei(p, 40.0) // kameraets kart er dreid 40 grader
            l += "Okart,$t,vio,${v.x},1.5,${-v.y},1"
            l += "Raw,$t," + List(17) { "0" }.joinToString(",") + ",1,0,0,1176450050.0"
        }
        fun gaa(fra: Punkt, til: Punkt) {
            val n = fra.til(til).toInt()
            for (i in 1..n) ett(Punkt(fra.x + (til.x - fra.x) * i / n, fra.y + (til.y - fra.y) * i / n), 1.0)
        }
        fun staa(slag: String, navn: String, p: Punkt, sek: Int) {
            l += "Okart,$t,oppgave,$slag,$navn,1"
            if (slag != "stein") l += "Okart,$t,her,$navn"
            repeat(sek) { ett(p, 0.0) }
            if (slag != "stein") l += "Okart,$t,her,$navn"
            l += "Okart,$t,ferdig"
        }
        staa("staa", "Gran A", a, 300)
        gaa(a, stein)
        staa("stein", "Gran 1", stein, 120)
        gaa(stein, b)
        staa("punkt", "Gran B", b, 30)
        for (n in 1..2) {
            l += "Okart,$t,oppgave,runde,runde $n,1"
            gaa(b, a)
            gaa(a, b)
            l += "Okart,$t,ferdig"
        }
        l += "Okart,99,fil" // kuttet
        val baand = mapOf("Gran 1" to Baand(a.til(stein), b.til(stein), hoyre = true))
        val ut = Rapport().les(l.asSequence()).lag(baand)
        val tekst = ut.joinToString("\n")
        fun meter(start: String) = Regex("Vanlig feil ([\\d,]+) m").find(ut.first { it.startsWith(start) })!!.groupValues[1].replace(',', '.').toDouble()
        assertTrue(tekst, meter("Ett trykk") > 4)
        assertTrue(tekst, meter("Snitt i 2 min") in 5.5..8.0)
        assertTrue(tekst, meter("Rettet med «Jeg står her nå»") < 2)
        assertTrue(tekst, meter("Kamera fra kjent punkt") < 1)
        assertTrue(tekst, "10 s" in tekst && "5 min" in tekst)
        assertTrue(tekst, "100 % på L5" in tekst)
        assertTrue(tekst, "runde 2 lå" in tekst)
        assertTrue(tekst, "Gran 1: skriv inn avstandene" in Rapport().les(l.asSequence()).lag().joinToString("\n"))
        assertNotNull(Rapport().les(emptySequence()).lag().single())
    }

    @Test
    fun `retningen teller fra nord`() {
        val f = Filter()
        f.maaling(Maaling(her, 3.0, 0), false)
        for (i in 1..20) f.maaling(Maaling(Punkt(i * sin(PI / 6), i * cos(PI / 6)), 3.0, i * 1000L, fart = 1.0, retning = 30.0), false)
        assertEquals(20 * sin(PI / 6), f.svar()!!.p.x, 2.0)
        assertEquals(20 * cos(PI / 6), f.svar()!!.p.y, 2.0)
    }
}

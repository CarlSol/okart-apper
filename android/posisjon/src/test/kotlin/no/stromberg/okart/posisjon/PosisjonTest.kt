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
        assertTrue("${Tur.minutter(t)} minutter", Tur.minutter(t) in 120..140)
        assertTrue(Tur.lag(emptyList()).isEmpty())
        val gran = Tur.lag(k.filter { it.navn.startsWith("Gran") })
        assertEquals(4, gran.count { it.slag == "stein" })
        assertEquals(2, gran.count { it.slag == "runde" })
        assertTrue("${Tur.minutter(gran)} minutter", Tur.minutter(gran) in 50..65)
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
        l += "Okart,$t,oppgave,gaa,Gran 1,1"
        gaa(a, stein)
        l += "Okart,$t,ferdig"
        staa("stein", "Gran 1", stein, 120)
        gaa(stein, b)
        staa("punkt", "Gran B", b, 30)
        for (n in 1..2) {
            l += "Okart,$t,oppgave,runde,runde $n,1"
            gaa(b, a)
            gaa(a, b)
            l += "Okart,$t,ferdig"
        }
        l += "Okart,$t,satt,1,1,Gran 1,${pl.fra(Punkt(stein.x + 6, stein.y)).lon},${pl.fra(stein).lat},7,1.2,15,1,9000"
        l += "Okart,$t,plass,1,${pl.fra(Punkt(stein.x + 1, stein.y)).lon},${pl.fra(stein).lat},alle"
        l += "Okart,$t,kart,8000,1"
        l += "Okart,99,fil" // kuttet
        val baand = mapOf("Gran 1" to Baand(a.til(stein), b.til(stein), hoyre = true))
        val ut = Rapport().les(l.asSequence()).lag(baand)
        val tekst = ut.joinToString("\n")
        fun meter(start: String) = Regex("Vanlig feil ([\\d,]+) m").find(ut.first { it.startsWith(start) })!!.groupValues[1].replace(',', '.').toDouble()
        assertTrue(tekst, meter("Ett trykk") > 4)
        assertTrue(tekst, meter("Snitt i 2 min") in 5.5..8.0)
        assertTrue(tekst, meter("Rettet med «Jeg står her nå»") < 2)
        assertTrue(tekst, meter("Kamera fra kjent punkt") < 1)
        assertEquals(6.0, meter("Pekt ut med kameraet"), 0.11)
        assertEquals(1.0, meter("Pekt ut og flyttet for hånd"), 0.11)
        assertTrue(tekst, "9 s med kameraet, og 8 s mer med flytting" in tekst)
        assertTrue(tekst, "10 s" in tekst && "5 min" in tekst)
        assertTrue(tekst, "100 % på L5" in tekst)
        assertTrue(tekst, "runde 2 lå" in tekst)
        assertTrue(tekst, "Gran 1: skriv inn avstandene" in Rapport().les(l.asSequence()).lag().joinToString("\n"))
        // Båndmålene fra filen. Det siste gjelder, og tomme felt hoppes over
        val medBaand = l + listOf("Okart,0,baand,Gran 1,1,2,h", "Okart,0,baand,Gran 1,${a.til(stein)},${b.til(stein)},h", "Okart,0,baand,Gran 2,,,", "Okart,0,baand,Gran A-B,17.5,,")
        val fraFil = Rapport().les(medBaand.asSequence()).lag().joinToString("\n")
        assertTrue(fraFil, "Pekt ut og flyttet for hånd: 1 av 1 innen 5 m" in fraFil)
        assertTrue(fraFil, "Mellom Gran A og B: 17,5 m med bånd og 15,0 m på kartet. Minst ett av punktene er dårlig" in fraFil)
        assertNotNull(Rapport().les(emptySequence()).lag().single())
    }

    @Test
    fun `pek på stein - avstand og høyde fra to trykk`() {
        val oye = Rom(2.0, 1.5, 3.0)
        fun mot(p: Rom) = Rom(p.x - oye.x, p.y - oye.y, p.z - oye.z).let { d -> sqrt(d.x * d.x + d.y * d.y + d.z * d.z).let { Rom(d.x / it, d.y / it, d.z / it) } }
        val fot = Rom(2.0, 0.0, -7.0) // ti meter rett fram
        val f = Sikte.finn(oye, mot(fot), mot(Rom(2.0, 1.8, -7.0)), fot)!!
        assertEquals(10.0, f.avstand, 1e-9)
        assertEquals(1.8, f.hoyde!!, 1e-9)
        assertEquals(0.0, f.fram.x, 1e-9)
        assertEquals(10.0, f.fram.y, 1e-9)
        val gjett = Sikte.finn(oye, mot(fot), null, null)!!
        assertFalse(gjett.sikker)
        assertEquals(10 * 1.4 / 1.5, gjett.avstand, 0.01)
        assertTrue(Sikte.feil(gjett, 5.0, 10.0) > Sikte.feil(f, 5.0, 10.0))
        assertNull("mot himmelen", Sikte.finn(oye, Rom(0.0, 0.2, -1.0), null, null))
        assertNull("for langt unna", Sikte.finn(oye, mot(Rom(2.0, 0.0, -60.0)), null, Rom(2.0, 0.0, -60.0)))
    }

    @Test
    fun `kompasset gir dreiningen, med misvisning`() {
        val k = Kompass()
        assertNull(k.svar())
        val r = Random(2)
        for (i in 0..200) {
            val v = i / 30.0
            val sann = Innretting.drei(Punkt(cos(v), sin(v)), 50.0)
            k.legg(Punkt(cos(v), sin(v)), Innretting.drei(sann, 5.0 + 6 * r.nextGaussian()), 5.0) // misvisningen er 5 grader øst, så nåla peker for langt øst
        }
        val d = k.svar()!!
        assertEquals(50.0, d.grader, 2.0)
        assertTrue(d.feil >= 8)
    }

    @Test
    fun `flytt én eller alle, og rettingen gjelder de neste i nærheten`() {
        val s = Steiner()
        val a = s.sett(1, "1", Punkt(10.0, 0.0), 6.0, null, 0)
        val b = s.sett(1, "2", Punkt(0.0, 10.0), 6.0, null, 0)
        s.flytt(a.id, Punkt(11.0, 0.0))
        assertNull("én stein retter ikke de neste", s.gjelder(a.sted, 1000))
        s.flyttAlle(b.id, Punkt(4.0, 13.0), 1000)
        assertEquals(Punkt(15.0, 3.0), s.liste[0].sted)
        assertEquals("der telefonen satte den, blir stående", Punkt(10.0, 0.0), s.liste[0].satt)
        assertEquals(Punkt(24.0, 23.0), s.sett(2, "3", Punkt(20.0, 20.0), 6.0, null, 60_000).sted)
        assertEquals("lagt på kartet for hånd", Punkt(20.0, 20.0), s.sett(0, "h", Punkt(20.0, 20.0), 6.0, null, 60_000, forHaand = true).sted)
        assertEquals("for langt unna", Punkt(500.0, 0.0), s.sett(3, "4", Punkt(500.0, 0.0), 6.0, null, 60_000).sted)
        assertEquals("for lenge siden", Punkt(20.0, 0.0), s.sett(3, "5", Punkt(20.0, 0.0), 6.0, null, 3_600_000).sted)
        assertEquals(2, s.angre().size)
        assertEquals(Punkt(11.0, 0.0), s.liste[0].sted)
        assertNull(s.retting)
        s.flyttAlle(b.id, Punkt(4.0, 13.0), 1000)
        s.glem()
        assertNull(s.gjelder(b.sted, 1000))
        s.angre()
        s.angre()
        assertFalse(s.kanAngre)
        assertTrue(s.angre().isEmpty())
    }

    @Test
    fun `kartflisene ligger der de skal`() {
        val g = Grader(-30.0, 10.0)
        val p = Merkator.til(g)
        assertEquals(g.lon, Merkator.fra(p).lon, 1e-9)
        assertEquals(g.lat, Merkator.fra(p).lat, 1e-9)
        assertEquals(Punkt(0.5, 0.5), Merkator.til(Grader(0.0, 0.0)))
        // Flisen stedet ligger i, har stedet innenfor kantene
        val n = 1 shl 18
        val (v, s, o, t) = Merkator.kanter(18, (p.x * n).toInt(), (p.y * n).toInt())
        val x = (2 * p.x - 1) * Merkator.HALV
        val y = (1 - 2 * p.y) * Merkator.HALV
        assertTrue(x in v..o && y in s..t)
        assertEquals(152.87, o - v, 0.01)
    }

    @Test
    fun `terrenget dekker punktene med få bilder`() {
        val pl = Plan(Grader(-30.0, 10.0))
        val l = listOf(Punkt(0.0, 0.0), Punkt(20.0, 0.0), Punkt(900.0, 0.0)).map(pl::fra)
        val u = Utsnitt.rundt(l)
        assertEquals(2, u.size)
        assertTrue(u[0].dekker(l[1]))
        val (v, s, o, n) = u[0].kanter()
        assertEquals(300.0, pl.til(Grader(o, n)).x - pl.til(Grader(v, s)).x, 0.1)
        assertEquals(300.0, pl.til(Grader(o, n)).y - pl.til(Grader(v, s)).y, 0.1)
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

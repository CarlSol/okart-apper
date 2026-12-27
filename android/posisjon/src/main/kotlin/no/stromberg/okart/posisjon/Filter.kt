package no.stromberg.okart.posisjon

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/** Svaret fra filteret. feil er 68 av 100, som i Android. */
data class Svar(val p: Punkt, val feil: Double, val tid: Long)

/**
 * Jevner posisjonen, og sier ærlig hvor god den er.
 *
 * Feilen under trær har to deler: en som hopper fra sekund til sekund, og en som henger sammen lenge. Bare den første blir borte av å måle mer. Derfor regner filteret på tre ting for øst og tre for nord: sted, fart og den seige feilen.
 * Uten et kjent punkt kan ingen skille den seige feilen fra stedet, så feil blir aldri under halvparten av det telefonen sier.
 *
 * Tallene nederst er valgt etter studier og fornuft, ikke målt på telefonen ennå.
 */
class Filter(private val husk: Boolean = false) {
    private val akser = arrayOf(Akse(), Akse())
    private var tid = 0L
    private var klar = false
    private var telefonen = 0.0 // feilen telefonen sier, jevnet
    private var festet: Long? = null
    private var kastet = 0
    private var hopp = 0.0
    private val steg = ArrayList<Steg>()

    /** Fram til tid. staar: løperen står stille. */
    fun fram(til: Long, staar: Boolean) {
        if (!klar || til <= tid) return
        val dt = (til - tid) / 1000.0
        tid = til
        val seig = SEIG * telefonen / R68
        akser.forEach { it.fram(dt, if (staar) RO else UROLIG, seig) }
        lagre(false)
        if (staar) {
            akser.forEach { it.rett(0.0, 1.0, 0.0, 0.0, 0.05 * 0.05) }
            lagre(true)
        }
    }

    /** En måling fra GPS-en. Gir usann når den ligger så langt unna at vi ikke tror på den. */
    fun maaling(m: Maaling, staar: Boolean): Boolean {
        val feil = max(m.feil, 0.01)
        if (!klar) {
            begynn(m.p, feil, m.tid)
            return true
        }
        if (m.tid < tid) return false
        fram(m.tid, staar)
        val r = (HOPPENDE * feil / R68).let { it * it }
        val z = doubleArrayOf(m.p.x, m.p.y)
        val avvik = akser.indices.sumOf { i -> akser[i].avvik(z[i]).let { it * it } / (akser[i].usikker() + r) }
        if (avvik > GRENSE) {
            kastet++
            hopp = hypot(akser[0].avvik(z[0]), akser[1].avvik(z[1]))
            if (kastet >= GI_SEG) begynn(m.p, feil, m.tid) // telefonen står på sitt. Da har den trolig rett
            return false
        }
        kastet = 0
        hopp = 0.0
        telefonen += 0.1 * (feil - telefonen)
        akser.indices.forEach { akser[it].rett(1.0, 0.0, 1.0, z[it], r) }
        if (!staar && m.fart != null && m.retning != null) {
            val f = max(0.3, m.fartsfeil ?: 0.5)
            akser[0].rett(0.0, 1.0, 0.0, m.fart * sin(m.retning * PI / 180), f * f)
            akser[1].rett(0.0, 1.0, 0.0, m.fart * cos(m.retning * PI / 180), f * f)
        }
        lagre(true)
        return true
    }

    /** Bevegelsen siden forrige gang, målt av noe annet enn GPS: kamera (VIO) eller skritt med retning. d er meter øst og nord, og feil er meter. */
    fun bevegelse(d: Punkt, feil: Double, fra: Long, til: Long) {
        if (!klar || til <= fra || til < tid) return
        val dt = (til - fra) / 1000.0
        fram(til, false)
        val r = (max(feil, 0.02) / R68 / dt).let { it * it }
        akser[0].rett(0.0, 1.0, 0.0, d.x / dt, r)
        akser[1].rett(0.0, 1.0, 0.0, d.y / dt, r)
        lagre(true)
    }

    /** «Jeg står her nå»: et sted brukeren er sikker på. Da vet vi også hvor stor den seige feilen er. */
    fun fest(p: Punkt, feil: Double, naar: Long) {
        if (!klar) begynn(p, feil, naar)
        fram(naar, true)
        val r = (max(feil, 0.1) / R68).let { it * it }
        akser[0].rett(1.0, 0.0, 0.0, p.x, r)
        akser[1].rett(1.0, 0.0, 0.0, p.y, r)
        festet = tid
        kastet = 0
        hopp = 0.0
        lagre(true)
    }

    fun svar(): Svar? = if (!klar) null else Svar(Punkt(akser[0].x[0], akser[1].x[0]), feil(akser[0].p[0], akser[1].p[0], festet?.let { (tid - it) / 1000.0 }, telefonen, hopp), tid)

    private fun begynn(p: Punkt, feil: Double, naar: Long) {
        val h = (HOPPENDE * feil / R68).let { it * it }
        val s = (SEIG * feil / R68).let { it * it }
        akser[0].begynn(p.x, h, s)
        akser[1].begynn(p.y, h, s)
        tid = naar
        telefonen = feil
        klar = true
        kastet = 0
        hopp = 0.0
        festet = null
        lagre(false, ny = true)
    }

    // ---------- etterpå ----------
    private class Steg(val tid: Long, val ny: Boolean, val telefonen: Double, val foer: List<Pair<DoubleArray, DoubleArray>>, val f: List<DoubleArray>) {
        var etter: List<Pair<DoubleArray, DoubleArray>> = emptyList()
        var festet = false
    }

    private fun lagre(rettet: Boolean, ny: Boolean = false) {
        if (!husk) return
        if (!rettet || steg.isEmpty()) steg.add(Steg(tid, ny, telefonen, akser.map { it.foerX.copyOf() to it.foerP.copyOf() }, akser.map { it.f.copyOf() }))
        steg.last().etter = akser.map { it.x.copyOf() to it.p.copyOf() }
        if (festet == tid) steg.last().festet = true
    }

    /** Hele sporet en gang til, der det som skjedde senere også teller. Slik retter et kjent punkt sporet både før og etter. Krever husk. */
    fun etterpaa(): List<Svar> {
        val fester = steg.filter { it.festet }.map { it.tid }
        var neste = emptyList<Pair<DoubleArray, DoubleArray>>()
        val ut = ArrayList<Svar>(steg.size)
        for (i in steg.indices.reversed()) {
            val s = steg[i]
            val n = neste
            val her = if (n.isEmpty() || steg[i + 1].ny) s.etter else List(2) { a ->
                val (x, p) = s.etter[a]
                val (xf, pf) = steg[i + 1].foer[a]
                val c = gang(gang(p, snu(steg[i + 1].f[a])), motsatt(pf))
                val dx = DoubleArray(3) { n[a].first[it] - xf[it] }
                val dp = DoubleArray(9) { n[a].second[it] - pf[it] }
                val dpc = gang(gang(c, dp), snu(c))
                DoubleArray(3) { r -> x[r] + (0..2).sumOf { c[r * 3 + it] * dx[it] } } to DoubleArray(9) { p[it] + dpc[it] }
            }
            neste = her
            ut.add(Svar(Punkt(her[0].first[0], her[1].first[0]), feil(her[0].second[0], her[1].second[0], fester.minOfOrNull { abs(it - s.tid) / 1000.0 }, s.telefonen, 0.0), s.tid))
        }
        return ut.reversed()
    }

    companion object {
        /** Fra spredningen langs én akse til ringen som dekker 68 av 100. */
        const val R68 = 1.51
        private const val SEIG = 0.9 // så stor del av feilen henger sammen over tid
        private const val HOPPENDE = 0.436 // og så stor del er ny hvert sekund. Kvadratene er 1 til sammen
        private const val VARER = 600.0 // sekunder den seige feilen varer
        private const val UROLIG = 0.3 // hvor fort farten kan endre seg når løperen går
        private const val RO = 0.0005
        private const val GRENSE = 13.8 // en riktig måling ligger utenfor én av tusen ganger
        private const val GI_SEG = 8

        private fun feil(px: Double, py: Double, sidenFeste: Double?, telefonen: Double, hopp: Double): Double {
            val gulv = 0.5 * telefonen * if (sidenFeste == null) 1.0 else 1 - exp(-sidenFeste / VARER)
            return sqrt(R68 * R68 * (max(px, 0.0) + max(py, 0.0)) / 2 + gulv * gulv + hopp * hopp / 4)
        }

        // Matriser på 3 ganger 3, rad for rad
        private fun gang(a: DoubleArray, b: DoubleArray) = DoubleArray(9) { i -> (0..2).sumOf { a[i / 3 * 3 + it] * b[it * 3 + i % 3] } }

        private fun snu(a: DoubleArray) = DoubleArray(9) { a[it % 3 * 3 + it / 3] }

        private fun motsatt(m: DoubleArray): DoubleArray {
            fun under(r: Int, k: Int) = m[(r + 1) % 3 * 3 + (k + 1) % 3] * m[(r + 2) % 3 * 3 + (k + 2) % 3] - m[(r + 1) % 3 * 3 + (k + 2) % 3] * m[(r + 2) % 3 * 3 + (k + 1) % 3]
            val det = (0..2).sumOf { m[it] * under(0, it) }
            return DoubleArray(9) { under(it % 3, it / 3) / det }
        }
    }

    /** Øst eller nord: sted, fart og seig feil. */
    private class Akse {
        val x = DoubleArray(3)
        var p = DoubleArray(9)
        var f = DoubleArray(9)
        var foerX = DoubleArray(3)
        var foerP = DoubleArray(9)

        fun begynn(z: Double, h: Double, s: Double) {
            x[0] = z
            x[1] = 0.0
            x[2] = 0.0
            p = doubleArrayOf(h + s, 0.0, -s, 0.0, 2.25, 0.0, -s, 0.0, s)
            merk()
        }

        private fun merk() {
            foerX = x.copyOf()
            foerP = p.copyOf()
        }

        fun fram(dt: Double, q: Double, seig: Double) {
            val a = exp(-dt / VARER)
            f = doubleArrayOf(1.0, dt, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, a)
            x[0] += x[1] * dt
            x[2] *= a
            p = gang(gang(f, p), snu(f))
            p[0] += q * dt * dt * dt / 3
            p[1] += q * dt * dt / 2
            p[3] += q * dt * dt / 2
            p[4] += q * dt
            p[8] += seig * seig * (1 - a * a)
            merk()
        }

        /** Det telefonen skulle ha sagt, er stedet og den seige feilen til sammen. */
        fun avvik(z: Double) = z - x[0] - x[2]

        fun usikker() = p[0] + 2 * p[2] + p[8]

        /** Retter etter en måling av a·sted + b·fart + c·seig feil. */
        fun rett(a: Double, b: Double, c: Double, z: Double, r: Double) {
            val h = doubleArrayOf(a, b, c)
            val ph = DoubleArray(3) { i -> (0..2).sumOf { p[i * 3 + it] * h[it] } }
            val s = (0..2).sumOf { h[it] * ph[it] } + r
            val d = z - (0..2).sumOf { h[it] * x[it] }
            for (i in 0..2) x[i] += ph[i] / s * d
            p = DoubleArray(9) { p[it] - ph[it / 3] * ph[it % 3] / s }
        }
    }
}

/** Hvor mye kameraets kart er dreid mot nord. Kameraet vet hvor langt vi har gått, men ikke hvilken vei nord er. */
object Innretting {
    data class Dreining(val grader: Double, val feil: Double)

    /** kamera og gps er de samme stedene, i samme rekkefølge. null til vi har gått langt nok til at svaret er verdt noe. */
    fun finn(kamera: List<Punkt>, gps: List<Punkt>, gpsFeil: Double): Dreining? {
        if (kamera.size != gps.size || kamera.size < 5) return null
        fun midt(l: List<Punkt>) = Punkt(l.sumOf { it.x } / l.size, l.sumOf { it.y } / l.size)
        val a = midt(kamera)
        val b = midt(gps)
        val langt = kamera.maxOf { it.til(a) }
        if (langt < max(10.0, 2 * gpsFeil)) return null
        var langs = 0.0
        var tvers = 0.0
        for (i in kamera.indices) {
            val kx = kamera[i].x - a.x
            val ky = kamera[i].y - a.y
            val gx = gps[i].x - b.x
            val gy = gps[i].y - b.y
            langs += kx * gx + ky * gy
            tvers += kx * gy - ky * gx
        }
        return Dreining(atan2(tvers, langs) * 180 / PI, atan2(gpsFeil, langt) * 180 / PI)
    }

    fun drei(p: Punkt, grader: Double): Punkt {
        val v = grader * PI / 180
        return Punkt(p.x * cos(v) - p.y * sin(v), p.x * sin(v) + p.y * cos(v))
    }
}

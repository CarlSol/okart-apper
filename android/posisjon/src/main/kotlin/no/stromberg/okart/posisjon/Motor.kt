package no.stromberg.okart.posisjon

/** Stedet slik det kan vises, og hvor det kommer fra. */
data class Sted(val p: Punkt, val feil: Double, val tid: Long, val kilde: Kilde)

/**
 * Velger kilde, og bruker filteret når løperen går eller står.
 * Filteret brukes aldri under løp: da kommer telefonens egen posisjon urørt fram. Det skal ikke endres før målinger viser at filteret er bedre.
 */
class Motor(husk: Boolean = false) {
    private val filter = Filter(husk)
    private var siste: Maaling? = null
    private var skritt: Long? = null
    private var rolig: Long? = null // så lenge har farten vært lav
    private var ro: Long? = null // og så lenge nesten null
    private var fartFra: Maaling? = null
    private var fart = 0.0

    var loper = false
        private set

    /** Et skritt fra telefonens skritteller. */
    fun skritt(tid: Long) {
        skritt = tid
    }

    fun maaling(m: Maaling): Sted {
        val f = siste
        if (f != null && f.kilde.ordinal < m.kilde.ordinal && m.tid - f.tid < FERSK) return sted(f) // en bedre kilde er fersk
        finnFart(m)
        siste = m
        filter.maaling(m, staar(m.tid))
        return sted(m)
    }

    /** Bevegelsen fra kameraet, dreid mot nord. Se Innretting. */
    fun bevegelse(d: Punkt, feil: Double, fra: Long, til: Long) = filter.bevegelse(d, feil, fra, til)

    fun fest(p: Punkt, feil: Double, tid: Long) = filter.fest(p, feil, tid)

    fun etterpaa(): List<Svar> = filter.etterpaa()

    /** Står løperen stille? Har skrittelleren virket, må den være stille. Ellers må farten være nær null en stund. */
    fun staar(tid: Long): Boolean {
        if (loper) return false
        val s = skritt
        if (s != null) return tid - s > 3000 && fart < 0.7
        return ro?.let { tid - it >= 5000 } ?: false
    }

    private fun sted(m: Maaling): Sted {
        val s = filter.svar()
        return if (loper || s == null) Sted(m.p, m.feil, m.tid, m.kilde) else Sted(s.p, s.feil, s.tid, if (m.kilde < Kilde.GPS) m.kilde else Kilde.FILTER)
    }

    private fun finnFart(m: Maaling) {
        val f = fartFra
        if (m.fart != null) {
            fart = m.fart
        } else if (f == null) {
            fartFra = m
            return
        } else if (m.tid - f.tid >= 5000) { // over fem sekunder, så et enkelt hopp teller lite
            fart = f.p.til(m.p) * 1000 / (m.tid - f.tid)
            fartFra = m
        } else {
            return
        }
        rolig = if (fart >= ROLIG) null else rolig ?: m.tid
        ro = if (fart >= 0.2) null else ro ?: m.tid
        if (fart > LOP) loper = true else if (rolig?.let { m.tid - it >= 5000 } == true) loper = false
    }

    private companion object {
        const val FERSK = 3000L
        const val LOP = 2.8 // m/s
        const val ROLIG = 2.2
    }
}

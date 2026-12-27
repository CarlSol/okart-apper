package no.stromberg.okart.app

/**
 * En knapp som må holdes inne i to sekunder. Ren Kotlin uten Android.
 *
 * Er telefonen treg, kan den lese trykket og slippet lenge etter at de skjedde. Derfor regnes tiden mellom tidspunktene fingeren traff og slapp, ikke når vi fikk vite det:
 *   - Et kort trykk blir aldri til et rop om hjelp. Når tiden er ute, venter knappen EKSTRA ms før den roper, så et slipp som ligger i kø, leses først.
 *   - Et langt trykk går aldri tapt, selv om fingeren alt er borte når vi får vite det.
 */
class Hold(private val tid: Long = 2000) {
    private var fra: Long? = null
    private var moden: Long? = null

    /** Holder noen inne knappen nå? */
    val holder: Boolean get() = fra != null

    /** Fingeren traff knappen. naar er tiden på hendelsen. */
    fun ned(naar: Long) {
        fra = naar
        moden = null
    }

    /** Kalles ofte mens knappen holdes. Sann når det er et rop om hjelp. */
    fun tikk(naa: Long): Boolean {
        val f = fra ?: return false
        if (naa - f < tid) return false
        val m = moden ?: naa.also { moden = it }
        if (naa - m < EKSTRA) return false
        avbryt()
        return true
    }

    /** Fingeren slapp. Sann når den hadde holdt lenge nok. */
    fun opp(naar: Long): Boolean = (fra?.let { naar - it >= tid } == true).also { avbryt() }

    /** Fingeren gled av, eller telefonen tok over. */
    fun avbryt() {
        fra = null
        moden = null
    }

    /** Hvor langt det er kommet, 0 til 1. */
    fun andel(naa: Long): Float = fra?.let { ((naa - it).toFloat() / tid).coerceIn(0f, 1f) } ?: 0f

    companion object {
        const val EKSTRA = 100L
    }
}

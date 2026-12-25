package no.stromberg.okart.regler

/**
 * Fra GPS til plass i utsnittet, med de tolv tallene i pakken (g). Formelen står i felles/plass/les-meg.md.
 */
class Plass private constructor(private val g: List<Double>) {
    /** lon og lat er grader, slik telefonen gir dem. Lengdegraden kommer først. */
    fun maaling(lon: Double, lat: Double, feil: Double, tid: Long): Maaling {
        val o = (lon * 1e7 - g[0]) / 1e4 // tusendels grader øst for stedet vi regner fra
        val a = (lat * 1e7 - g[1]) / 1e4 // og nord
        return Maaling(regn(2, o, a), regn(7, o, a), feil, tid)
    }

    private fun regn(i: Int, o: Double, a: Double): Double {
        return (g[i] + g[i + 1] * o + g[i + 2] * a + g[i + 3] * o * a + g[i + 4] * o * o) / 10.0
    }

    companion object {
        /** Gir null når noen av tallene mangler. */
        fun fra(g: List<Double>): Plass? = if (g.size >= 12) Plass(g) else null
    }
}

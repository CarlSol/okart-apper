package no.stromberg.okart.app

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot

/**
 * Når varselet ved en post skal slutte, og om det skal komme én gang til. Ren Kotlin uten Android.
 * GPS-en gir ett sted i sekundet, og varselet varer i under tre. Derfor regnes det ut hvor løperen er mellom to målinger. Tallene er de samme som i garmin/source/Postvarsel.mc.
 */
class Videre {
    private class Sted(val lon: Double, val lat: Double, val ms: Long)

    private val sett = ArrayDeque<Sted>() // de siste, det nyeste til slutt
    private var fra: Sted? = null // der løperen var da varselet begynte

    fun sted(lon: Double, lat: Double, ms: Long) {
        if (sett.isNotEmpty() && ms - sett.last().ms > 5000) sett.clear()
        if (sett.size == 4) sett.removeAt(0)
        sett.addLast(Sted(lon, lat, ms))
    }

    /** Et varsel begynner der løperen er nå. */
    fun begynn() {
        fra = sett.lastOrNull()
    }

    /** Så mange ms er det til løperen er for langt unna posten. 0 når hen er det nå, og null når vi ikke vet hvor hen er. */
    fun igjen(naa: Long): Long? {
        val start = fra ?: return null
        val sist = sett.lastOrNull() ?: return null
        val rest = METER - meter(start, sist)
        return if (rest <= 0) 0 else (sist.ms + (rest / maxOf(fart(), 0.1) * 1000).toLong() - naa).coerceAtLeast(0)
    }

    /** Står løperen fortsatt ved posten? */
    fun staar(): Boolean {
        val start = fra ?: return false
        return meter(start, sett.lastOrNull() ?: return false) <= STAAR_METER && fart() < STAAR_FART
    }

    /** Meter i sekundet de siste to til tre sekundene. Vet vi det ikke, regner vi med at løperen løper. */
    private fun fart(): Double {
        val sist = sett.last()
        val foer = sett.lastOrNull { sist.ms - it.ms >= 1900 } ?: return 3.0
        return meter(foer, sist) / ((sist.ms - foer.ms) / 1000.0)
    }

    /** Så korte avstander kan regnes som om jorda var flat. */
    private fun meter(a: Sted, b: Sted): Double = hypot((b.lon - a.lon) * cos(a.lat * PI / 180), b.lat - a.lat) * 111_320

    companion object {
        const val METER = 15.0 // så langt fra posten skal det være stille
        const val STAAR_METER = 8.0 // GPS-en vandrer litt også når løperen står stille
        const val STAAR_FART = 1.5 // meter i sekundet
    }
}

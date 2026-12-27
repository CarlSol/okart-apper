package no.stromberg.okart.posisjon

import kotlin.math.PI
import kotlin.math.asin
import kotlin.math.atan
import kotlin.math.atan2
import kotlin.math.atanh
import kotlin.math.cos
import kotlin.math.cosh
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.math.sinh
import kotlin.math.sqrt
import kotlin.math.tanh

/** Hvor posisjonen kommer fra. navn er ordet i source. Den øverste vinner når flere er ferske. */
enum class Kilde(val navn: String) {
    EXT_FIX("ext_rtk_fix"), EXT_FLOAT("ext_rtk_float"), EXT_GNSS("ext_gnss"), GPS("int_gps"), FUSED("int_fused"), FILTER("int_filter"), VIO("int_vio")
}

/** Meter øst (x) og nord (y) for et valgt sted. */
data class Punkt(val x: Double, val y: Double) {
    fun til(p: Punkt) = hypot(p.x - x, p.y - y)
}

data class Grader(val lon: Double, val lat: Double)

/** Én posisjon. tid er telefonens egen klokke i ms, som aldri stilles. feil er meter, slik Android gir den: 68 av 100 skal ligge innenfor. fart er m/s og retning er grader fra nord. */
data class Maaling(val p: Punkt, val feil: Double, val tid: Long, val kilde: Kilde = Kilde.GPS, val fart: Double? = null, val retning: Double? = null, val fartsfeil: Double? = null)

private const val A = 6378137.0
private const val F = 1 / 298.257222101
private const val E2 = F * (2 - F)
private const val RAD = PI / 180

/** Grader til meter rundt ett sted. Godt nok til noen kilometer. */
class Plan(private val fra: Grader) {
    private val n = A / sqrt(1 - E2 * sin(fra.lat * RAD) * sin(fra.lat * RAD))
    private val mx = n * cos(fra.lat * RAD) * RAD
    private val my = n * (1 - E2) / (1 - E2 * sin(fra.lat * RAD) * sin(fra.lat * RAD)) * RAD

    fun til(g: Grader) = Punkt((g.lon - fra.lon) * mx, (g.lat - fra.lat) * my)

    fun fra(p: Punkt) = Grader(fra.lon + p.x / mx, fra.lat + p.y / my)
}

object Ramme {
    /**
     * GPS følger jordkloden, og kartet (EUREF89) følger kontinentet. aar er for eksempel 2026,99.
     * Tallene er EUREFs egne, fra ITRF2014 til ETRF2000.
     */
    fun tilEuref89(g: Grader, aar: Double): Grader {
        val d = aar - 2010
        val mas = RAD / 3_600_000
        val rx = (1.701 + 0.081 * d) * mas
        val ry = (10.290 + 0.490 * d) * mas
        val rz = (-16.632 - 0.792 * d) * mas
        val m = 1 + (2.12 + 0.11 * d) * 1e-9
        val sb = sin(g.lat * RAD)
        val n = A / sqrt(1 - E2 * sb * sb)
        val x = n * cos(g.lat * RAD) * cos(g.lon * RAD)
        val y = n * cos(g.lat * RAD) * sin(g.lon * RAD)
        val z = n * (1 - E2) * sb
        val x2 = (54.7 + 0.1 * d) / 1000 + m * x - rz * y + ry * z
        val y2 = (52.2 + 0.1 * d) / 1000 + m * y + rz * x - rx * z
        val z2 = (-74.1 - 1.9 * d) / 1000 + m * z - ry * x + rx * y
        val r = hypot(x2, y2)
        var b = atan2(z2, r * (1 - E2))
        repeat(6) { b = atan2(z2 + E2 * A / sqrt(1 - E2 * sin(b) * sin(b)) * sin(b), r) }
        return Grader(atan2(y2, x2) / RAD, b / RAD)
    }

    /** UTM til grader, i samme ramme. sone er 32, 33 eller 35 i Norge. */
    fun fraUtm(sone: Int, ost: Double, nord: Double): Grader {
        val n = F / (2 - F)
        val a = A / (1 + n) * (1 + n * n / 4 + n * n * n * n / 64)
        val b = doubleArrayOf(n / 2 - 2 * n * n / 3 + 37 * n * n * n / 96, n * n / 48 + n * n * n / 15, 17 * n * n * n / 480)
        val x = nord / (0.9996 * a)
        val y = (ost - 500_000) / (0.9996 * a)
        var x1 = x
        var y1 = y
        for (j in 0..2) {
            x1 -= b[j] * sin(2 * (j + 1) * x) * cosh(2 * (j + 1) * y)
            y1 -= b[j] * cos(2 * (j + 1) * x) * sinh(2 * (j + 1) * y)
        }
        val c = asin(sin(x1) / cosh(y1))
        // Fra den hjelpebredden formelen bruker, til vanlig bredde
        val e = sqrt(E2)
        val q = atanh(sin(c))
        var s = sin(c)
        repeat(8) { s = tanh(q + e * atanh(e * s)) }
        return Grader((sone * 6 - 183) + atan(sinh(y1) / cos(x1)) / RAD, asin(s) / RAD)
    }
}

/** Et sted eieren kjenner nøyaktig, i EUREF89. */
data class Kjent(val navn: String, val sted: Grader) {
    companion object {
        /** «navn; sone; øst; nord» eller «navn; bredde; lengde». Øst og nord kan bytte plass. null når linjen ikke kan leses. */
        fun les(linje: String): Kjent? {
            val d = linje.split(';').map { it.trim() }
            val navn = d[0].replace(Regex("[,\\s]+"), " ").trim().take(30)
            val t = d.drop(1).map { it.replace(" ", "").replace(',', '.').toDoubleOrNull() ?: return null }
            if (navn.isEmpty()) return null
            return when (t.size) {
                2 -> Kjent(navn, Grader(t[1], t[0])).takeIf { t[0] in -80.0..84.0 && t[1] in -180.0..180.0 }
                3 -> {
                    val sone = t[0].toInt()
                    val ost = minOf(t[1], t[2])
                    val nord = maxOf(t[1], t[2])
                    if (sone.toDouble() != t[0] || sone !in 1..60 || ost !in -200_000.0..1_300_000.0 || nord !in 1_000_000.0..9_400_000.0) null else Kjent(navn, Ramme.fraUtm(sone, ost, nord))
                }
                else -> null
            }
        }
    }
}

/** Kartfliser i Web Mercator. Hele verden er fra 0 til 1, med x mot øst og y mot sør. */
object Merkator {
    /** Halve omkretsen av jorda i meter, slik kartene regner. */
    const val HALV = 20037508.342789244

    fun til(g: Grader) = Punkt((g.lon + 180) / 360, (1 - atanh(sin(g.lat * RAD)) / PI) / 2)

    fun fra(p: Punkt) = Grader(p.x * 360 - 180, asin(tanh((1 - 2 * p.y) * PI)) / RAD)

    /** Kantene til en flis i meter: vest, sør, øst, nord. */
    fun kanter(z: Int, x: Int, y: Int): List<Double> {
        val b = 2 * HALV / (1 shl z)
        return listOf(-HALV + x * b, HALV - (y + 1) * b, -HALV + (x + 1) * b, HALV - y * b)
    }
}

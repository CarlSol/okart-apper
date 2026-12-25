package no.stromberg.okart.regler

import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** Hva slags sted det er. Rekkefølgen er tallet i pakken: 0, 1 og 2. */
enum class Slag { START, POST, MAAL }

/** Et sted i utsnittet, i meter fra hjørnet øverst til venstre. y går nedover. */
interface Punkt {
    val x: Double
    val y: Double
}

/** Et sted i løypa. kode er tallet på posten, og 0 for start og mål. */
data class Sted(val slag: Slag, val kode: Int, override val x: Double, override val y: Double) : Punkt {
    /** Er dette den samme posten, satt opp to ganger i løypa? */
    internal fun samme(b: Sted): Boolean = slag == b.slag && kode == b.kode && langt(this, b) <= 5.0
}

/** Tallene i reglene. De står i hver løype, så de kan endres uten en ny app. Hva de betyr, står i felles/fasit/les-meg.md. */
data class Regler(
    val ring: Double,
    val vid: Double,
    val bra: Double,
    val darlig: Double,
    val grov: Double,
    val inner: Double,
    val kort: Double,
    val lenge: Double,
    val minst: Double,
    val fart: Double,
    val slark: Double,
    val uten: Double,
    val hopp: Double,
    val hull: Double,
    val vindu: Double,
    val ute: Double,
) {
    companion object {
        /** Gir null når et av tallene mangler. Appen har ingen egne å bruke i stedet. */
        fun fra(tall: Map<String, Double>): Regler? {
            return Regler(
                ring = tall["ring"] ?: return null,
                vid = tall["vid"] ?: return null,
                bra = tall["bra"] ?: return null,
                darlig = tall["darlig"] ?: return null,
                grov = tall["grov"] ?: return null,
                inner = tall["inner"] ?: return null,
                kort = tall["kort"] ?: return null,
                lenge = tall["lenge"] ?: return null,
                minst = tall["minst"] ?: return null,
                fart = tall["fart"] ?: return null,
                slark = tall["slark"] ?: return null,
                uten = tall["uten"] ?: return null,
                hopp = tall["hopp"] ?: return null,
                hull = tall["hull"] ?: return null,
                vindu = tall["vindu"] ?: return null,
                ute = tall["ute"] ?: return null,
            )
        }
    }
}

/** Løypa: stedene i rekkefølge, og om postene skal tas slik (rekke) eller som løperen vil. */
class Loype(val rekke: Boolean, val steder: List<Sted>, val regler: Regler) {
    /** For hvert sted: halve veien til den nærmeste andre posten, så to poster aldri kan forveksles. Starten teller ikke, og heller ikke en post som er satt opp to ganger. */
    internal val tak: List<Double> = steder.map { a ->
        steder.filter { b -> b.slag != Slag.START && !b.samme(a) }.minOfOrNull { b -> langt(a, b) / 2.0 } ?: Double.POSITIVE_INFINITY
    }

    companion object {
        /**
         * Løypa slik den står i pakken. p er [slag, kode, x, y] for hvert sted, der x og y er desimeter. r er tallene i reglene.
         * Gir null når noe mangler. Da kan ikke løypa brukes, og må hentes på nytt.
         */
        fun fra(rekke: Int, p: List<List<Double>>, r: Map<String, Double>): Loype? {
            val regler = Regler.fra(r) ?: return null
            val steder = p.map { q ->
                if (q.size < 4) return null
                val slag = Slag.entries.getOrNull(q[0].toInt()) ?: return null
                Sted(slag, q[1].toInt(), q[2] / 10.0, q[3] / 10.0)
            }
            if (steder.size < 2 || regler.darlig <= regler.bra) return null
            return Loype(rekke == 1, steder, regler)
        }
    }
}

internal fun langt(a: Punkt, b: Punkt): Double {
    val dx = b.x - a.x
    val dy = b.y - a.y
    return sqrt(dx * dx + dy * dy)
}

/** Hvor stor del av streken fra a til b som ligger i sirkelen rundt c, 0 til 1. */
internal fun delInne(a: Punkt, b: Punkt, c: Punkt, radius: Double): Double {
    val dx = b.x - a.x
    val dy = b.y - a.y
    val fx = a.x - c.x
    val fy = a.y - c.y
    // Streken krysser sirkelen der lengde·t² + 2·mot·t + ute = 0, og t er 0 i a og 1 i b
    val lengde = dx * dx + dy * dy
    val mot = fx * dx + fy * dy
    val ute = fx * fx + fy * fy - radius * radius
    if (lengde < 1e-9) return if (ute <= 0.0) 1.0 else 0.0
    val under = mot * mot - lengde * ute
    if (under <= 0.0) return 0.0
    val rot = sqrt(under)
    val inn = max(0.0, (-mot - rot) / lengde)
    val ut = min(1.0, (-mot + rot) / lengde)
    return max(0.0, ut - inn)
}

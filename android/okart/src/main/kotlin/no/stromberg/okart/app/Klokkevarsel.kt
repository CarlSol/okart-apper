package no.stromberg.okart.app

import no.stromberg.okart.regler.Maaling
import no.stromberg.okart.regler.Punkt
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.roundToInt

/**
 * Avstand, retning og tekst til varselet på klokka når en post er tatt. Ren Kotlin uten Android.
 * Kartet har magnetisk nord rett opp, x mot øst og y mot sør, i meter — den samme avstanden som i Loype.kt.
 */
object Klokkevarsel {
    /** En posisjon som er eldre enn dette (ms), brukes ikke. */
    const val ELDST = 10_000L

    /** En posisjon med større feil enn dette (meter), brukes ikke. */
    const val GROVEST = 30.0

    private val RETNINGER = listOf("retning_n", "retning_no", "retning_o", "retning_so", "retning_s", "retning_sv", "retning_v", "retning_nv")

    /** Avstanden mellom to punkter på kartet, i meter. */
    fun meter(fra: Punkt, til: Punkt): Double = hypot(til.x - fra.x, fra.y - til.y)

    /** Avrunder meter til nærmeste 10 meter. */
    fun rund(meter: Double): Int = (meter / 10.0).roundToInt() * 10

    /** Nøkkelen i nb.json for himmelretningen fra ett punkt til et annet (åtte retninger), eller null på samme sted. */
    fun retning(fra: Punkt, til: Punkt): String? {
        val ost = til.x - fra.x
        val nord = fra.y - til.y // y går nedover på kartet
        if (ost == 0.0 && nord == 0.0) return null
        val grader = (atan2(ost, nord) * 180.0 / PI + 360.0) % 360.0
        val del = (((grader + 22.5) % 360.0) / 45.0).toInt() and 7
        return RETNINGER[del]
    }

    /** Er posisjonen fersk og nøyaktig nok til å vise avstand og retning? */
    fun brukbar(m: Maaling?, naa: Long): Boolean =
        m != null && m.x.isFinite() && m.y.isFinite() && m.feil.isFinite() && m.feil in 0.0..GROVEST && naa - m.tid <= ELDST

    /** «240 m nordøst», eller «0 m» når løperen alt er der. */
    fun avstandOgRetning(fra: Punkt, til: Punkt, ord: Ord): String {
        val m = rund(meter(fra, til))
        if (m <= 0) return ord.gi("klokke_null")
        val r = retning(fra, til) ?: return ord.gi("klokke_null")
        return ord.gi("klokke_avstand", "meter" to m, "retning" to ord.gi(r))
    }

    /**
     * Tittel og tekst til klokka når post [tatt] (plassen i loype.steder) nettopp er tatt.
     * Teksten er null når løypa har slått av kart- eller posisjonshjelp, eller når det ikke er noe neste sted.
     */
    fun melding(lop: Lop, tatt: Int, naa: Long, ord: Ord, posisjon: Maaling? = lop.siste): Pair<String, String?> {
        val tittel = if (lop.loype.rekke) ord.gi("post_tittel", "nr" to lop.nummer(tatt)) else ord.gi("post_tittel_plukk", "kode" to lop.kode(tatt))
        if (lop.skjult) return tittel to null
        val neste = lop.neste
        val sted = posisjon?.takeIf { brukbar(it, naa) }
        val tekst = when {
            lop.loype.rekke && neste != null && lop.igjen > 0 -> {
                val grunn = ord.gi("post_neste", "nr" to lop.nummer(neste), "kode" to lop.kode(neste))
                sted?.let { "$grunn, ${avstandOgRetning(it, lop.loype.steder[neste], ord)}" } ?: grunn
            }
            neste != null && lop.igjen == 0 -> {
                val grunn = ord.gi("post_til_mal")
                sted?.let { "$grunn, ${avstandOgRetning(it, lop.loype.steder[neste], ord)}" } ?: grunn
            }
            !lop.loype.rekke -> ord.gi("post_igjen", "igjen" to lop.igjen)
            else -> null
        }
        return tittel to tekst
    }
}

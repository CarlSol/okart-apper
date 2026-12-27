package no.stromberg.okart.posisjon

import kotlin.math.max
import kotlin.math.sqrt

/** Et målt punkt. sekunder er hvor lenge det ble målt, og kastet er målingene som lå for langt unna. */
data class Punktmaal(val p: Punkt, val feil: Double, val brukt: Int, val kastet: Int, val sekunder: Double, val tid: Long)

/** Flere besøk lagt sammen. uenig: de ligger lenger fra hverandre enn de burde. */
data class Samlet(val p: Punkt, val feil: Double, val besok: Int, val uenig: Boolean)

/** «Mål punkt»: snittet av mange målinger av samme sted. */
object Midling {
    private const val VARER = 300.0 // sekunder. To målinger tettere enn dette har nesten samme feil. Antatt til turen har vist det
    private const val NYTT_BESOK = 30 * 60_000L // etter så lang tid står satellittene et annet sted

    fun maal(alle: List<Maaling>): Punktmaal? {
        if (alle.isEmpty()) return null
        val m = Punkt(median(alle.map { it.p.x }), median(alle.map { it.p.y }))
        val grense = max(2.0, 3.5 * median(alle.map { it.p.til(m) }))
        val brukt = alle.filter { it.p.til(m) <= grense }.ifEmpty { alle }
        val vekt = brukt.map { 1 / max(it.feil, 0.01).let { f -> f * f } }
        val sum = vekt.sum()
        val p = Punkt(brukt.indices.sumOf { brukt[it].p.x * vekt[it] } / sum, brukt.indices.sumOf { brukt[it].p.y * vekt[it] } / sum)
        val sek = (brukt.maxOf { it.tid } - brukt.minOf { it.tid }) / 1000.0
        val telefonen = median(brukt.map { it.feil })
        // Ikke antall målinger, men hvor mange som er uavhengige av hverandre
        val uavhengige = 1 + sek / (2 * VARER)
        val feil = max(0.5 * telefonen, max(telefonen, andel(brukt.map { it.p.til(p) }, 0.68)) / sqrt(uavhengige))
        return Punktmaal(p, feil, brukt.size, alle.size - brukt.size, sek, brukt.minOf { it.tid })
    }

    fun slaaSammen(maal: List<Punktmaal>): Samlet? {
        if (maal.isEmpty()) return null
        // Besøk rett etter hverandre har samme feil. Da teller bare det beste
        val besok = ArrayList<Punktmaal>()
        for (m in maal.sortedBy { it.tid }) {
            val sist = besok.lastOrNull()
            if (sist == null || m.tid - sist.tid >= NYTT_BESOK) besok.add(m) else if (m.feil < sist.feil) besok[besok.size - 1] = m.copy(tid = sist.tid)
        }
        val vekt = besok.map { 1 / (it.feil * it.feil) }
        val sum = vekt.sum()
        val p = Punkt(besok.indices.sumOf { besok[it].p.x * vekt[it] } / sum, besok.indices.sumOf { besok[it].p.y * vekt[it] } / sum)
        val uenig = besok.any { it.p.til(p) > 2 * it.feil }
        return Samlet(p, if (uenig) max(1 / sqrt(sum), besok.maxOf { it.p.til(p) }) else 1 / sqrt(sum), besok.size, uenig)
    }
}

fun median(l: List<Double>) = andel(l, 0.5)

/** Verdien som så stor del av lista ligger under. */
fun andel(l: List<Double>, del: Double): Double {
    if (l.isEmpty()) return Double.NaN
    val s = l.sorted()
    val i = del * (s.size - 1)
    val n = i.toInt()
    return if (n + 1 < s.size) s[n] + (s[n + 1] - s[n]) * (i - n) else s[n]
}

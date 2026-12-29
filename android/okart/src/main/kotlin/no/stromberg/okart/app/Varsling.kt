package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** Lyden og ristingen til én hendelse, fra felles/lyd/varsling.json. Ren Kotlin uten Android. */
class Varsling private constructor(val toner: List<Tone>, val rist: List<Stot>, val runde: Int, val runder: Int, val styrke: Double, val igjen: Int? = null) {
    data class Tone(val hz: Double, val ms: Int)
    data class Stot(val fra: Int, val ms: Int)

    /** Så lenge varer det én gang. igjen er ms fra det begynte til det kommer én gang til, når løperen fortsatt er der. */
    val ms: Int get() = runde * runder

    /** Ristingen i én runde slik Android vil ha den: stille og risting annenhver gang, i ms. */
    val monster: LongArray
        get() {
            var slutt = 0
            return rist.flatMap { s -> listOf((s.fra - slutt).toLong(), s.ms.toLong()).also { slutt = s.fra + s.ms } }.toLongArray()
        }

    /** Én runde lyd. En firkantbølge bærer mest lyd av alle når toppen er den samme. Delene over det filen kan gjengi, er tatt bort, så den ikke skurrer. */
    fun bolge(hvor: Double = styrke): ShortArray {
        val ut = ShortArray(runde * HZ / 1000)
        var fra = 0
        for (t in toner) {
            val antall = t.ms * HZ / 1000
            if (t.hz > 0) for (k in 0 until antall) {
                var v = 0.0
                var del = 1
                while (del * t.hz < HZ / 2) {
                    v += sin(2 * PI * del * t.hz * k / HZ) / del
                    del += 2
                }
                val kant = min(1.0, min(k, antall - k) / (HZ * 0.005)) // myk kant, så det ikke knepper
                ut[fra + k] = ((v * 4 / PI).coerceIn(-1.0, 1.0) * kant * hvor * 0.98 * Short.MAX_VALUE).toInt().toShort()
            }
            fra += antall
        }
        return ut
    }

    companion object {
        const val HZ = 44_100

        /** I hodetelefoner ligger lyden på nivå med vanlig musikk. En firkantbølge på full styrke rett i øret er farlig. */
        const val I_ORET = 0.3

        /** «kraftig» og «rolig», med ett varsel for hvert navn. */
        fun alle(o: JSONObject): Map<String, Map<String, Varsling>> = listOf("kraftig", "rolig").associateWith { slag ->
            val s = o.getJSONObject(slag)
            s.keys().asSequence().associateWith { navn ->
                val q = s.getJSONObject(navn)
                Varsling(
                    par(q.getJSONArray("toner")).map { Tone(it.getDouble(0), it.getInt(1)) }, par(q.getJSONArray("rist")).map { Stot(it.getInt(0), it.getInt(1)) },
                    q.getInt("runde"), q.getInt("runder"), q.getDouble("styrke"), q.optInt("igjen").takeIf { it > 0 },
                )
            }
        }

        /** Bare noen toner, én gang. */
        fun av(toner: JSONArray, styrke: Double): Varsling = par(toner).map { Tone(it.getDouble(0), it.getInt(1)) }.let { t -> Varsling(t, emptyList(), t.sumOf { it.ms }, 1, styrke) }

        private fun par(a: JSONArray) = (0 until a.length()).map { a.getJSONArray(it) }

        /** Så mye lyden må dempes i hodetelefoner når løperen har skrudd dem over det vanlige. dB for volumet nå, og for det vanlige. */
        fun demping(naa: Float, vanlig: Float): Float = if (abs(naa) > 200 || abs(vanlig) > 200) 1f else 10.0.pow((vanlig - naa) / 20.0).toFloat().coerceIn(0f, 1f)
    }
}

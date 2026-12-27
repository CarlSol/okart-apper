package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONObject

/** Tallene og lydene til hjelpeknappen, fra felles/lyd/hjelp.json. */
class Hjelpetall(o: JSONObject) {
    /** En lyd og ristingen til den. hver er ms mellom hver gang, for pipene. */
    class Lyd(val lyd: Varsling, val rist: List<Long>, val hver: Long)

    val sekunder = o.getInt("sekunder")
    val utenfor = o.getInt("utenfor")
    val ko = o.getLong("ko")
    val staar = o.getLong("staar")
    val sisteSekunder = o.getJSONObject("slutt").getInt("sekunder")
    private val lyder = listOf("pip", "slutt", "sendt", "ikke").associateWith { navn ->
        val q = o.getJSONObject(navn)
        val rist = q.getJSONArray("rist").let { a: JSONArray -> (0 until a.length()).map { a.getLong(it) } }
        Lyd(Varsling.av(q.getJSONArray("toner"), o.getDouble("styrke")), rist, q.optLong("hver"))
    }

    fun lyd(navn: String): Lyd = lyder.getValue(navn)
}

/**
 * Hjelpeknappen, som må holdes inne lenge. Ren Kotlin uten Android.
 *
 * Er telefonen treg, kan den lese trykket og slippet lenge etter at de skjedde. Derfor regnes tiden mellom tidspunktene fingeren traff og slapp, ikke når vi fikk vite det:
 *   - Et for kort trykk blir aldri til et rop om hjelp. Når tiden er ute, venter knappen litt før den roper, så et slipp som ligger i kø, leses først.
 *   - Et langt nok trykk går aldri tapt, selv om fingeren alt er borte når vi får vite det.
 */
class Hold(private val tall: Hjelpetall) {
    private val tid = tall.sekunder * 1000L
    private var fra: Long? = null
    private var moden: Long? = null
    private var nestePip = 0L

    /** Holder noen inne knappen nå? */
    val holder: Boolean get() = fra != null

    /** Fingeren traff knappen. naar er tiden på hendelsen. */
    fun ned(naar: Long) {
        fra = naar
        moden = null
        nestePip = 0
    }

    /** Kalles ofte mens knappen holdes. Sann når det er et rop om hjelp. */
    fun tikk(naa: Long): Boolean {
        val f = fra ?: return false
        if (naa - f < tid) return false
        val m = moden ?: naa.also { moden = it }
        if (naa - m < tall.ko) return false
        avbryt()
        return true
    }

    /** Lyden som skal spilles nå, «pip» eller «slutt», eller null. Pip telefonen ikke rakk, tas ikke igjen. */
    fun pip(naa: Long): String? {
        val gaatt = naa - (fra ?: return null)
        if (gaatt < nestePip || gaatt >= tid) return null
        val navn = if (tid - gaatt <= tall.sisteSekunder * 1000L) "slutt" else "pip"
        val hver = tall.lyd(navn).hver
        nestePip = (gaatt / hver + 1) * hver
        return navn
    }

    /** Fingeren slapp. Sann når den hadde holdt lenge nok. */
    fun opp(naar: Long): Boolean = (fra?.let { naar - it >= tid } == true).also { avbryt() }

    /** Fingeren gled av, eller telefonen tok over. */
    fun avbryt() {
        fra = null
        moden = null
    }

    /** Sekundene som er igjen: 10, 9 … 1. */
    fun igjen(naa: Long): Int = fra?.let { ((tid - (naa - it) + 999) / 1000).toInt().coerceIn(1, tall.sekunder) } ?: tall.sekunder

    /** Hvor lenge den har vært holdt, i ms. */
    fun holdt(naa: Long): Long = fra?.let { naa - it } ?: 0

    /** Hvor langt det er kommet, 0 til 1. */
    fun andel(naa: Long): Float = fra?.let { ((naa - it).toFloat() / tid).coerceIn(0f, 1f) } ?: 0f
}

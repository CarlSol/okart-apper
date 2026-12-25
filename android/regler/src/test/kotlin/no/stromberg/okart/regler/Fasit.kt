package no.stromberg.okart.regler

import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Et trykk på en knapp i et løp fra fasiten. hva er «knapp» eller «hopp». */
internal class Trykk(val tid: Long, val hva: String, val i: Int)

/** Et løp fra fasiten. Feltene er forklart i felles/fasit/les-meg.md. */
internal class Lop(o: JSONObject) {
    val navn: String = o.getString("navn")
    val loype: Loype = o.getJSONObject("loype").let { l ->
        checkNotNull(Loype.fra(l.getInt("rekke"), l.getJSONArray("p").lister().map { it.tall() }, o.getJSONObject("r").tall())) { navn }
    }
    val punkter: List<Maaling> = o.getJSONArray("punkter").lister().map { Maaling(it.getDouble(1) / 10.0, it.getDouble(2) / 10.0, it.getDouble(3), it.getLong(0)) }
    val trykk: List<Trykk> = o.optJSONArray("trykk")?.lister().orEmpty().map { Trykk(it.getLong(0), it.getString(1), it.getInt(2)) }
    val svar: List<String> = o.getJSONArray("svar").lister().map { "${it.getLong(0)} ${it.getString(1)} ${it.getInt(2)}" }
}

internal fun les(fil: String): JSONObject = JSONObject(File("../../felles/$fil").readText())

internal fun JSONArray.lister(): List<JSONArray> = (0 until length()).map { getJSONArray(it) }

internal fun JSONArray.tall(): List<Double> = (0 until length()).map { getDouble(it) }

internal fun JSONObject.tall(): Map<String, Double> = keySet().associateWith { getDouble(it) }

/** Spiller av et løp som er i gang, og svarer slik fasiten gjør: «22006 post 1». Et trykk skjer før den første målingen på samme tid eller senere. */
internal fun spill(lop: Postlop, punkter: List<Maaling>, trykk: List<Trykk> = emptyList()): List<String> {
    val hendt = mutableListOf<Hendelse>()
    val igjen = trykk.toMutableList()
    for (m in punkter) {
        while (igjen.isNotEmpty() && igjen[0].tid <= m.tid) {
            val t = igjen.removeAt(0)
            if (t.hva == "hopp") {
                lop.hoppOver(t.i, t.tid)
            } else {
                hendt.add(checkNotNull(lop.knapp(t.i, t.tid, m)))
            }
        }
        hendt.addAll(lop.maaling(m))
    }
    check(igjen.isEmpty()) { "Et trykk kom etter den siste målingen" }
    return hendt.map { "${it.tid} ${it.hva.ord} ${it.i}" }
}

package no.stromberg.okart.app

import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import kotlin.math.pow

/** Et trinn for lydstyrken. db er i høyttaleren, og oret i hodetelefoner. volum er 0 til 100. */
class Trinn(val navn: String, val db: Double, val oret: Double, val volum: Int) {
    fun demping(iOret: Boolean): Float = 10.0.pow((if (iOret) oret else db) / 20).toFloat()
}

/** Et valg for ristingen. monster er null når den er av. kraft er 0 til 255. */
class Risting(val navn: String, val monster: String?, val kraft: Int, val gjenta: Boolean)

/** Det løperen kan velge, fra felles/lyd/varsling.json. Det første av hvert er det vanlige. */
class Valgene(o: JSONObject) {
    val lydstyrker: List<Trinn> = o.getJSONArray("lydstyrke").let { a -> (0 until a.length()).map { a.getJSONObject(it) } }.map { Trinn(it.getString("navn"), it.getDouble("db"), it.getDouble("oret"), it.getInt("volum")) }
    val ristinger: List<Risting> = o.getJSONArray("risting").let { a -> (0 until a.length()).map { a.getJSONObject(it) } }.map { Risting(it.getString("navn"), it.tekst("monster"), (it.getDouble("kraft") * 255).toInt(), it.getBoolean("gjenta")) }

    /** Er det så stille at løperen lett går forbi en post? */
    fun lettAaMiste(v: Valg) = v.lyd === lydstyrker.last() && v.risting.monster == null
}

/** Det løperen har valgt. */
class Valg(val lyd: Trinn, val risting: Risting, val klokke: Boolean = false)

/** Valget på telefonen. En fil, så begge prosessene ser det med en gang. */
class Valglager(private val mappe: File, private val alle: Valgene) {
    private val fil = File(mappe, "varselvalg")
    private val gammel = File(mappe, "rolige-varsler") // «Rolige varsler» fra før trinnene kom

    fun les(): Valg {
        val o = try { if (fil.exists()) JSONObject(fil.readText()) else null } catch (e: IOException) { null } catch (e: JSONException) { null }
        val rolig = o == null && gammel.exists()
        return Valg(
            alle.lydstyrker.find { it.navn == if (rolig) "lav" else o?.optString("lyd") } ?: alle.lydstyrker[0],
            alle.ristinger.find { it.navn == if (rolig) "rolig" else o?.optString("risting") } ?: alle.ristinger[0],
            o?.optBoolean("klokke", false) == true,
        )
    }

    fun velg(lyd: String = les().lyd.navn, risting: String = les().risting.navn, klokke: Boolean = les().klokke) {
        val ny = File(mappe, "varselvalg.ny")
        try {
            ny.writeText(JSONObject().put("lyd", lyd).put("risting", risting).put("klokke", klokke).toString())
            if (ny.renameTo(fil)) gammel.delete()
        } catch (e: IOException) {
            ny.delete() // full telefon. Det gamle valget står
        }
    }
}

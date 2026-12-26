package no.stromberg.okart.app

import no.stromberg.okart.regler.Maaling
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile

/**
 * Løpene på telefonen. Hvert løp er tre filer:
 *   <id>.lop       det siden sendte. Skrives én gang
 *   <id>.tilstand  det som har skjedd. Byttes i ett, så den aldri er halv
 *   <id>.spor      en linje for hver måling: tid x y feil
 */
class Lager(private val mappe: File) {
    init {
        mappe.mkdirs()
    }

    private fun fil(id: String, slag: String) = File(mappe, "$id.$slag")

    @Throws(IOException::class)
    fun nytt(lop: Lop) {
        try {
            skrivHel(fil(lop.id, "lop"), lop.fast.toString())
            fil(lop.id, "spor").createNewFile()
            skriv(lop)
        } catch (e: IOException) {
            slett(lop.id)
            throw e
        }
    }

    @Throws(IOException::class)
    fun skriv(lop: Lop) = skrivHel(fil(lop.id, "tilstand"), lop.lagres().toString())

    private fun skrivHel(fil: File, tekst: String) {
        val ny = File(mappe, "${fil.name}.ny")
        FileOutputStream(ny).use {
            it.write(tekst.toByteArray())
            it.fd.sync() // ellers kan filen være tom når telefonen går tom for strøm
        }
        if (!ny.renameTo(fil)) throw IOException("Kunne ikke bytte ${fil.name}")
    }

    @Throws(IOException::class)
    fun leggSpor(id: String, nye: List<Maaling>) {
        if (nye.isNotEmpty()) FileOutputStream(fil(id, "spor"), true).use { it.write(nye.joinToString("") { m -> "${m.tid} ${rund(m.x)} ${rund(m.y)} ${rund(m.feil)}\n" }.toByteArray()) }
    }

    /** Ble appen stoppet midt i en linje, tas den halve linja bort. */
    fun rettSpor(id: String) {
        try {
            RandomAccessFile(fil(id, "spor"), "rw").use { f ->
                var slutt = f.length()
                while (slutt > 0) {
                    f.seek(slutt - 1)
                    if (f.read() == '\n'.code) break
                    slutt--
                }
                f.setLength(slutt)
            }
        } catch (e: IOException) {
            // da går løpet videre uten den linja
        }
    }

    fun spor(id: String, fra: Int): JSONArray = JSONArray().also { ut ->
        if (fil(id, "spor").exists()) {
            fil(id, "spor").useLines { linjer ->
                for (l in linjer.drop(fra).take(HOYST)) {
                    val d = l.split(' ')
                    if (d.size == 4) ut.put(JSONArray().put(d[0].toLong()).put(d[1].toDouble()).put(d[2].toDouble()).put(d[3].toDouble()))
                }
            }
        }
    }

    fun les(id: String): Lop? = try {
        if (erUuid(id)) Lop.lagret(JSONObject(fil(id, "lop").readText()), JSONObject(fil(id, "tilstand").readText())) else null
    } catch (e: IOException) {
        null
    } catch (e: JSONException) {
        null
    }

    /** Alle løpene, det nyeste først. */
    fun alle(): List<Lop> = mappe.list().orEmpty().filter { it.endsWith(".lop") }.mapNotNull { les(it.removeSuffix(".lop")) }.sortedByDescending { it.tilstand.start }

    fun slett(id: String) {
        if (erUuid(id)) for (slag in listOf("lop", "tilstand", "spor", "lop.ny", "tilstand.ny")) fil(id, slag).delete()
    }

    /** Beholder de siste løpene til hver person. */
    fun rydd() = alle().groupBy { it.hvem }.values.forEach { l -> l.drop(BEHOLD).forEach { slett(it.id) } }

    private fun rund(v: Double) = Math.round(v * 10) / 10.0

    companion object {
        const val HOYST = 2000 // målinger om gangen til siden
        const val BEHOLD = 20
    }
}

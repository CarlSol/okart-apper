package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.TreeMap

/** Et sted slik tjeneren vil ha det: tid, bredde, lengde og feil i hele meter. */
data class Sted(val tid: Long, val lat: Double, val lon: Double, val feil: Int) {
    fun json(): JSONArray = JSONArray().put(tid).put(rund(lat)).put(rund(lon)).put(feil)

    private fun rund(v: Double) = Math.round(v * 1e5) / 1e5

    companion object {
        fun fra(a: JSONArray) = Sted(a.getLong(0), a.getDouble(1), a.getDouble(2), a.getInt(3))
    }
}

/** En melding som ikke er kommet fram. laget er når den ble til. */
class Melding(val n: Long, val laget: Long, val p: List<Sted>, val b: Int?, val g: String, val h: Long) {
    private fun felt() = JSONObject().put("n", n).put("p", JSONArray().also { ut -> p.forEach { ut.put(it.json()) } }).put("b", b ?: JSONObject.NULL).put("g", g).put("h", h)

    fun lagres(): String = felt().put("laget", laget).toString()

    /** Slik den sendes. naa er klokka når den går, og ko er hvor mange andre som venter. */
    fun sendes(naa: Long, ko: Int): String = felt().put("naa", naa).put("ko", ko).toString()

    companion object {
        fun lagret(o: JSONObject): Melding {
            val p = o.getJSONArray("p")
            return Melding(o.getLong("n"), o.getLong("laget"), (0 until p.length()).map { Sted.fra(p.getJSONArray(it)) }, o.tall("b")?.toInt(), o.getString("g"), o.getLong("h"))
        }
    }
}

/**
 * Det telefonen husker om Trygg trening, så den fortsetter etter at appen eller telefonen har vært stoppet:
 *   okt      billetten, numrene, hjelpen og det siste svaret. Byttes i ett, så den aldri er halv
 *   slutt    bare hvorfor treningen sluttet, og når
 *   ko/<n>   én fil for hver melding som ikke er kommet fram. Slettes når tjeneren har svart
 *   steder   én linje for hvert sted som ikke er lagt i en melding ennå. Slettes når de er det
 */
class TryggLager(private val mappe: File) {
    private val ko = File(mappe, "ko")

    fun okt(): JSONObject? = les(File(mappe, OKT))

    fun slutt(): JSONObject? = les(File(mappe, SLUTT))

    @Throws(IOException::class)
    fun skrivOkt(o: JSONObject) = skriv(File(mappe, OKT), o.toString())

    /** Køen, den eldste først. En ødelagt fil tas bort. */
    fun koen(): TreeMap<Long, Melding> = TreeMap<Long, Melding>().also { ut ->
        for (f in ko.listFiles().orEmpty()) {
            val m = try { les(f)?.let(Melding::lagret) } catch (e: JSONException) { null }
            if (m != null && f.name == m.n.toString()) ut[m.n] = m else f.delete()
        }
    }

    @Throws(IOException::class)
    fun legg(m: Melding) = skriv(File(ko, m.n.toString()), m.lagres())

    /** Legger stedet bakerst. Ikke tvunget ned på disken: det overlever at appen drepes, men ikke alltid at strømmen går. Å vente på disken ville kostet mer strøm enn alt det andre her. */
    @Throws(IOException::class)
    fun leggSted(s: Sted) {
        mappe.mkdirs()
        FileOutputStream(File(mappe, STEDER), true).use { it.write("${s.json()}\n".toByteArray()) }
    }

    /** Stedene som ikke rakk å komme i en melding. En halv linje hoppes over. */
    fun steder(): List<Sted> = try {
        File(mappe, STEDER).takeIf { it.exists() }?.readLines().orEmpty().mapNotNull { try { Sted.fra(JSONArray(it)) } catch (e: JSONException) { null } }
    } catch (e: IOException) {
        emptyList()
    }

    fun glemSteder() {
        File(mappe, STEDER).delete()
    }

    fun fjern(n: Long) {
        File(ko, n.toString()).delete()
    }

    /** Treningen er slutt. Alt som sier hvem barnet er og hvor det har vært, slettes. */
    fun slettAlt(slutt: JSONObject?) {
        mappe.deleteRecursively()
        if (slutt != null) try { skriv(File(mappe, SLUTT), slutt.toString()) } catch (e: IOException) { return }
    }

    private fun les(f: File): JSONObject? = try {
        if (f.exists()) JSONObject(f.readText()) else null
    } catch (e: IOException) {
        null
    } catch (e: JSONException) {
        null
    }

    private fun skriv(f: File, tekst: String) {
        val til = checkNotNull(f.parentFile)
        til.mkdirs()
        val ny = File(til, "${f.name}.ny")
        FileOutputStream(ny).use {
            it.write(tekst.toByteArray())
            it.fd.sync()
        }
        bytt(ny, f)
    }

    companion object {
        private const val OKT = "okt"
        private const val SLUTT = "slutt"
        private const val STEDER = "steder"

        /** Mappen i appens egne filer. */
        const val NAVN = "trygg"

        /** Er det noe å vise? Slik slipper appen å starte noe når delen ikke er i bruk. */
        fun noe(filer: File): Boolean = File(filer, "$NAVN/$OKT").exists() || File(filer, "$NAVN/$SLUTT").exists()
    }
}

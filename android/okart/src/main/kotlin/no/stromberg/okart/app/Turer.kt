package no.stromberg.okart.app

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.util.Locale

/** Det turene trenger fra telefonen. */
interface Turverden {
    /** Klokka, i ms. */
    fun naa(): Long

    /** Hvorfor posisjonen ikke kan brukes nå. null når den kan. */
    fun stengt(): String?

    /** Begynner å ta imot steder. Usann når telefonen sier nei. */
    fun folg(tur: Tur): Boolean
    fun slipp()

    /** En beskjed til siden. */
    fun send(hva: String, data: JSONObject)

    /** Løperen ser ikke på skjermen, så telefonen rister når posisjonen blir borte og når den er tilbake. */
    fun gpsEndret(borte: Boolean)
}

/** En tur med «Samle inn». side er det siden sendte, og leses aldri her. */
class Tur(val id: String, val hvem: String?, val sti: String, val start: Long, var side: JSONObject, var slutt: Long? = null, var sist: Long = start, var antall: Int = 0) {
    fun lagres(): JSONObject = JSONObject().put("id", id).put("hvem", hvem ?: JSONObject.NULL).put("sti", sti).put("start", start).put("slutt", slutt ?: JSONObject.NULL).put("sist", sist).put("side", side)
}

/**
 * Sporet mens noen synfarer, slik felles/bro/bro.md sier. Ren Kotlin uten Android.
 * Alle steder telefonen gir, blir med, også de grove: siden avgjør hva de brukes til, og henter dem når den våkner. Derfor blir det ingen hull når skjermen er av eller siden er lukket.
 * Hver tur er to filer: <id>.tur, som byttes i ett, og <id>.steder, med en linje for hver måling: tid lengde bredde feil.
 */
class Turer(private val mappe: File, private val verden: Turverden) {
    var aktiv: Tur? = null
        private set
    private val nye = ArrayList<String>() // ikke skrevet ennå
    private var skrevet = 0L
    private var sisteSted = 0L
    private var feil: Double? = null

    /** Har ikke telefonen visst hvor den er på en stund? */
    var borte = false
        private set

    init {
        mappe.mkdirs()
        rydd()
    }

    @Throws(Nei::class)
    fun kall(hva: String, d: JSONObject): Any? = when (hva) {
        "logg.start" -> start(d)
        "logg.tilstand" -> if (d.isNull("id")) (aktiv ?: alle().firstOrNull())?.let { svar(it, medSide = true) } else svar(finn(d), medSide = false)
        "logg.punkter" -> {
            val t = finn(d)
            if (t === aktiv) skriv()
            punkter(t.id, d.optInt("fra").coerceAtLeast(0))
        }
        "logg.merk" -> {
            val t = finn(d)
            t.side = d.getJSONObject("side")
            lagre(t)
            null
        }
        "logg.stopp" -> finn(d).let { if (it === aktiv) stopp(); svar(it, medSide = false) }
        "logg.slett" -> {
            val t = finn(d)
            if (t === aktiv) stopp()
            slett(t.id)
            null
        }
        else -> throw Nei("ukjent")
    }

    private fun start(d: JSONObject): JSONObject {
        val id = d.getString("id")
        val sti = d.getString("sti")
        if (!erUuid(id) || !erSti(sti)) throw Nei("ugyldig")
        les(id)?.let { finnes ->
            val t = aktiv?.takeIf { it.id == id } ?: finnes
            if (t !== aktiv && !fortsett(t)) throw Nei(verden.stengt() ?: "ukjent") // en tur som ble avbrutt, går videre i det samme sporet
            return svar(t, medSide = false)
        }
        verden.stengt()?.let { throw Nei(it) }
        aktiv?.let { stopp() }
        val t = Tur(id, d.optString("hvem").takeIf { !d.isNull("hvem") && it.length <= 64 }, sti, verden.naa(), d.optJSONObject("side") ?: JSONObject())
        lagre(t)
        if (!folg(t)) {
            slett(id)
            throw Nei("ukjent")
        }
        return svar(t, medSide = false)
    }

    private fun folg(t: Tur): Boolean {
        if (!verden.folg(t)) return false
        aktiv = t
        t.slutt = null
        sisteSted = verden.naa()
        skrevet = verden.naa()
        feil = null
        borte = false
        return true
    }

    /** Går videre med en tur telefonen har stoppet. */
    fun fortsett(t: Tur): Boolean {
        if (verden.stengt() != null) return false
        rett(t.id)
        t.antall = tell(t.id)
        if (!folg(t)) return false
        try { lagre(t) } catch (e: Nei) { return true } // telefonen er full. Turen går likevel, for den forrige utgaven av filen sier det samme
        return true
    }

    /** Turen som gikk da appen ble stoppet. */
    fun avbrutt(): Tur? = if (aktiv != null) null else alle().firstOrNull { it.slutt == null }

    /** En måling. nøyaktighet er meter, eller NaN når telefonen ikke sier den. */
    fun sted(lon: Double, lat: Double, noyaktig: Double, tid: Long) {
        val t = aktiv ?: return
        if (noyaktig.isNaN()) return
        nye += String.format(Locale.ROOT, "%d %.7f %.7f %.1f", tid, lon, lat, noyaktig)
        t.antall++
        t.sist = tid
        sisteSted = verden.naa()
        feil = noyaktig
        if (borte) {
            borte = false
            verden.gpsEndret(false)
            gps(t)
        }
        if (verden.naa() - skrevet >= HVER) skriv()
    }

    /** Hvert sekund. */
    fun tikk() {
        val t = aktiv ?: return
        val naa = verden.naa()
        if (!borte && naa - sisteSted > BORTE) {
            borte = true
            verden.gpsEndret(true)
            gps(t)
        }
        if (naa - t.start > LENGST) stopp()
    }

    /** Løperen har trykket Stopp, eller siden er ferdig. */
    fun stopp() {
        val t = aktiv ?: return
        skriv()
        t.slutt = verden.naa()
        aktiv = null
        try { lagre(t) } catch (e: Nei) { /* telefonen er full. Sporet som er skrevet, er der */ }
        verden.slipp()
        verden.send("logg.endret", JSONObject().put("id", t.id).put("gaar", false))
    }

    /** Android stopper tjenesten. Det som er i minnet, må ned nå, og turen kan gå videre senere. */
    fun legg() {
        skriv()
        aktiv = null
    }

    private fun gps(t: Tur) = verden.send("logg.gps", JSONObject().put("id", t.id).put("slag", slag()).put("feil", feil?.takeIf { !borte } ?: JSONObject.NULL))

    private fun slag() = if (borte) "borte" else if ((feil ?: 99.0) > GROV) "grov" else "god"

    private fun svar(t: Tur, medSide: Boolean): JSONObject = t.lagres().apply {
        remove("sti")
        val gaar = t === aktiv
        if (!gaar) t.antall = tell(t.id)
        put("gaar", gaar).put("antall", t.antall)
        put("gps", if (gaar) JSONObject().put("slag", slag()).put("feil", feil?.takeIf { !borte } ?: JSONObject.NULL) else JSONObject.NULL)
        if (!medSide) remove("side")
    }

    // ---------- filene ----------
    private fun fil(id: String, slag: String) = File(mappe, "$id.$slag")

    private fun skriv() {
        skrevet = verden.naa()
        val t = aktiv ?: return
        if (nye.isEmpty()) return
        try {
            FileOutputStream(fil(t.id, "steder"), true).use { it.write(nye.joinToString("") { l -> "$l\n" }.toByteArray()) }
            nye.clear()
        } catch (e: IOException) {
            return // full telefon. De ligger i minnet, og prøves igjen
        }
    }

    @Throws(Nei::class)
    private fun lagre(t: Tur) {
        val ny = fil(t.id, "ny")
        try {
            FileOutputStream(ny).use {
                it.write(t.lagres().toString().toByteArray())
                it.fd.sync()
            }
            if (!ny.renameTo(fil(t.id, "tur"))) throw IOException()
        } catch (e: IOException) {
            throw Nei("fullt")
        }
    }

    private fun les(id: String): Tur? = try {
        if (!erUuid(id) || !fil(id, "tur").exists()) null else JSONObject(fil(id, "tur").readText()).let { o ->
            Tur(o.getString("id"), if (o.isNull("hvem")) null else o.getString("hvem"), o.getString("sti"), o.getLong("start"), o.getJSONObject("side"), if (o.isNull("slutt")) null else o.getLong("slutt"), o.getLong("sist"))
        }
    } catch (e: IOException) {
        null
    } catch (e: JSONException) {
        null
    }

    private fun finn(d: JSONObject): Tur = d.getString("id").let { id -> aktiv?.takeIf { it.id == id } ?: les(id) } ?: throw Nei("finnes-ikke")

    /** Turene på telefonen, den nyeste først. */
    fun alle(): List<Tur> = mappe.list().orEmpty().filter { it.endsWith(".tur") }.mapNotNull { les(it.removeSuffix(".tur")) }.sortedByDescending { it.start }

    private fun tell(id: String) = fil(id, "steder").let { f -> if (f.exists()) f.useLines { it.count() } else 0 }

    private fun punkter(id: String, fra: Int): JSONArray = JSONArray().also { ut ->
        val f = fil(id, "steder")
        if (f.exists()) f.useLines { linjer -> for (l in linjer.drop(fra).take(HOYST)) l.split(' ').let { ut.put(JSONArray().put(it[0].toLong()).put(it[1].toDouble()).put(it[2].toDouble()).put(it[3].toDouble())) } }
    }

    /** Ble appen stoppet midt i en linje, tas den halve linja bort. */
    private fun rett(id: String) = try {
        RandomAccessFile(fil(id, "steder"), "rw").use { f ->
            var slutt = f.length()
            while (slutt > 0) {
                f.seek(slutt - 1)
                if (f.read() == '\n'.code) break
                slutt--
            }
            f.setLength(slutt)
        }
    } catch (e: IOException) {
        Unit
    }

    private fun slett(id: String) {
        if (erUuid(id)) for (slag in listOf("tur", "steder", "ny")) fil(id, slag).delete()
    }

    /** Et spor sier hvor noen har vært, så ingen skal ligge igjen her for alltid. Siden sletter turen selv når den er sendt. */
    fun rydd() {
        for (t in alle()) if (t.id != aktiv?.id && verden.naa() - maxOf(t.sist, t.slutt ?: 0) > BEHOLD) slett(t.id)
    }

    companion object {
        const val HOYST = 2000 // steder om gangen til siden
        const val HVER = 5000L // ms mellom hver gang stedene skrives
        const val BORTE = 10_000L // ms uten sted før telefonen sier fra
        const val GROV = 25.0 // meter
        const val LENGST = 14 * 3_600_000L // en tur som har gått så lenge, er glemt
        const val BEHOLD = 30 * 86_400_000L
    }
}

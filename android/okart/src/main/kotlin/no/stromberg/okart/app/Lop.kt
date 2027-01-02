package no.stromberg.okart.app

import no.stromberg.okart.regler.Hendelse
import no.stromberg.okart.regler.Hva
import no.stromberg.okart.regler.Hvordan
import no.stromberg.okart.regler.Loype
import no.stromberg.okart.regler.Maaling
import no.stromberg.okart.regler.Plass
import no.stromberg.okart.regler.Postlop
import no.stromberg.okart.regler.Slag
import no.stromberg.okart.regler.Tatt
import no.stromberg.okart.regler.Tilstand
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Hvor god posisjonen er nå. ord er det nettsiden kaller det. */
enum class Gps(val ord: String) { GOD("god"), GROV("grov"), BORTE("borte") }

/**
 * Ett løp: det siden sendte, og det som har skjedd. Ren Kotlin uten Android, så alt kan prøves uten en telefon.
 * fast er det siden sendte i «lop.start» og endres aldri. Resten lagres hver gang noe skjer.
 */
class Lop private constructor(val fast: JSONObject, private val plass: Plass, val loype: Loype, fra: Tilstand) {
    val id: String = fast.getString("id")
    val hvem: String? = fast.tekst("hvem")
    val adresse: String = fast.getString("sti")
    private val regler = Postlop(loype, fra)

    /** Når appen sist fulgte løperen. */
    var sist: Long = fra.start ?: 0L
    private var hendt: Hendelse? = null

    /** Har siden fått vite at løpet er slutt? */
    var sett = false

    /** Den siste målingen fra GPS-en, også når den er for grov for reglene. */
    var siste: Maaling? = null
        private set

    /** Skal varselet til klokka la være å røpe neste post og retning? se: 0 eller her: 0 i pakken slår av hjelpen. */
    val skjult: Boolean = fast.optJSONObject("pakke")?.let { erAv(it, "se") || erAv(it, "her") } == true

    val tilstand: Tilstand get() = regler.tilstand
    val iGang: Boolean get() = regler.iGang
    val neste: Int? get() = regler.neste
    val igjen: Int get() = regler.igjen.size

    /** Når den siste målingen kom, eller null når det ikke har kommet noen siden appen begynte å følge løperen. */
    val sisteTid: Long? get() = siste?.tid

    fun begynn(tid: Long) {
        regler.begynn(tid)
        sist = tid
    }

    /** Hendelsene, og målingene som skal inn i sporet. */
    fun maaling(lon: Double, lat: Double, feil: Double, tid: Long): Pair<List<Hendelse>, List<Maaling>> {
        val m = plass.maaling(lon, lat, feil, tid)
        siste = m
        val ut = regler.maaling(m)
        ut.lastOrNull()?.let { hendt = it }
        return ut to regler.nye
    }

    fun knapp(i: Int, tid: Long): Hendelse? = regler.knapp(i, tid, siste?.takeIf { tid - it.tid < BORTE_ETTER })?.also { hendt = it }

    fun hopp(i: Int, tid: Long) = regler.hoppOver(i, tid)

    fun hjelp(tid: Long) = regler.hjelp(tid)

    fun avslutt(tid: Long) = regler.avslutt(maxOf(tid, tilstand.start ?: tid))

    /** Meter feil i den siste målingen, eller null når den er for gammel eller ikke sier det. */
    fun feil(naa: Long): Int? = siste?.takeIf { naa - it.tid < BORTE_ETTER && it.feil.isFinite() }?.feil?.let { Math.round(it).toInt() }

    fun gps(naa: Long): Gps {
        val m = siste ?: return Gps.BORTE
        return if (naa - m.tid >= BORTE_ETTER) Gps.BORTE else if (m.feil <= loype.regler.grov) Gps.GOD else Gps.GROV
    }

    /** Nummeret på posten i løypa, der den første er 1. */
    fun nummer(i: Int): Int = loype.steder.take(i + 1).count { it.slag == Slag.POST }

    /** Postene løperen har vært ved, uten dem hen hoppet over. */
    val antallTatt: Int get() = tilstand.tatt.count { (i, t) -> loype.steder[i].slag == Slag.POST && t.hvordan != Hvordan.HOPPET }

    fun kode(i: Int): Int = loype.steder[i].kode

    /** Løpet slik siden får det. */
    fun svar(naa: Long, gaar: Boolean, medSide: Boolean = false): JSONObject = JSONObject()
        .put("id", id)
        .put("hvem", hvem ?: JSONObject.NULL)
        .put("gaar", gaar)
        .put("tilstand", tilstand.json())
        .put("sist", sist)
        .put("hendt", hendt?.let { JSONObject().put("hva", it.hva.ord).put("i", it.i).put("tid", it.tid) } ?: JSONObject.NULL)
        .put("gps", if (gaar) JSONObject().put("slag", gps(naa).ord).put("feil", feil(naa) ?: JSONObject.NULL) else JSONObject.NULL)
        .also { if (medSide) it.put("side", fast.opt("side") ?: JSONObject.NULL) }

    /** Det som lagres hver gang noe skjer. */
    fun lagres(): JSONObject = JSONObject().put("tilstand", tilstand.json()).put("sist", sist).put("sett", sett)
        .also { o -> hendt?.let { o.put("hendt", JSONObject().put("hva", it.hva.ord).put("i", it.i).put("tid", it.tid)) } }

    companion object {
        /** ms uten en ny måling før posisjonen er borte. */
        const val BORTE_ETTER = 10_000L

        /** Et løp slik siden vil starte det. null når noe i det er galt. */
        fun nytt(data: JSONObject): Lop? = try {
            val fast = JSONObject()
            for (navn in listOf("id", "hvem", "pakke", "side", "sti")) if (data.has(navn)) fast.put(navn, data.get(navn))
            val riktig = erUuid(fast.getString("id")) && erSti(fast.getString("sti")) && (fast.tekst("hvem")?.length ?: 0) <= 64
            if (riktig) lag(fast, Tilstand()) else null
        } catch (e: JSONException) {
            null
        }

        /** Et løp som er lagret. null når filene er ødelagt. */
        fun lagret(fast: JSONObject, endret: JSONObject): Lop? = try {
            lag(fast, tilstand(endret.getJSONObject("tilstand")))?.apply {
                sist = endret.getLong("sist")
                sett = endret.optBoolean("sett")
                hendt = endret.optJSONObject("hendt")?.let { h -> Hva.entries.find { it.ord == h.getString("hva") }?.let { Hendelse(it, h.getInt("i"), h.getLong("tid")) } }
            }
        } catch (e: JSONException) {
            null
        }

        private fun lag(fast: JSONObject, fra: Tilstand): Lop? {
            val pakke = fast.getJSONObject("pakke")
            if (pakke.getInt("v") != 1) return null
            val p = pakke.getJSONArray("p")
            val steder = (0 until p.length()).map { nr -> p.getJSONArray(nr).let { q -> (0 until 4).map { q.getDouble(it) } } }
            val r = pakke.getJSONObject("r")
            val g = pakke.getJSONArray("g")
            val loype = Loype.fra(pakke.getInt("rekke"), steder, r.keys().asSequence().associateWith { r.getDouble(it) }) ?: return null
            val plass = Plass.fra((0 until g.length()).map { g.getDouble(it) }) ?: return null
            return Lop(fast, plass, loype, fra)
        }

        private fun tilstand(o: JSONObject): Tilstand {
            val tatt = o.getJSONObject("tatt")
            val hull = o.getJSONArray("hull")
            val hjelp = o.getJSONArray("hjelp")
            return Tilstand(
                start = o.getLong("start"),
                slutt = o.tall("slutt"),
                tatt = tatt.keys().asSequence().associate { i ->
                    val t = tatt.getJSONObject(i)
                    i.toInt() to Tatt(t.getLong("tid"), Hvordan.entries.first { it.ord == t.getString("hvordan") }, t.tall("m")?.toInt(), t.tall("feil")?.toInt())
                },
                hull = (0 until hull.length()).map { nr -> hull.getJSONArray(nr).let { listOf(it.getLong(0), it.getLong(1)) } },
                hjelp = (0 until hjelp.length()).map { hjelp.getLong(it) },
            )
        }
    }

    /** Appen var stoppet, og følger løperen igjen. Tiden imellom har ingen fulgt med på. */
    fun igjenFra(naa: Long): Lop {
        val til = maxOf(naa, sist)
        val ny = checkNotNull(lagret(fast, lagres().put("tilstand", tilstand.copy(hull = tilstand.hull.plusElement(listOf(sist, til))).json())))
        ny.sist = til
        return ny
    }
}

internal fun Tilstand.json(): JSONObject {
    val alle = JSONObject()
    for ((i, t) in tatt.toSortedMap()) {
        val o = JSONObject().put("tid", t.tid).put("hvordan", t.hvordan.ord)
        t.m?.let { o.put("m", it) }
        t.feil?.let { o.put("feil", it) }
        alle.put(i.toString(), o)
    }
    return JSONObject().put("start", start ?: JSONObject.NULL).put("slutt", slutt ?: JSONObject.NULL).put("tatt", alle)
        .put("hull", JSONArray().also { ut -> hull.forEach { ut.put(JSONArray(it)) } })
        .put("hjelp", JSONArray(hjelp))
}

/** Teksten i et felt. null når feltet mangler eller er null. */
internal fun JSONObject.tekst(navn: String): String? = if (isNull(navn)) null else getString(navn)

internal fun JSONObject.tall(navn: String): Long? = if (isNull(navn)) null else getLong(navn)

/** Bare tallet 0 slår av et hjelpefelt i pakken, se felles/pakke/format.md. */
private fun erAv(o: JSONObject, felt: String): Boolean = (o.opt(felt) as? Number)?.toDouble() == 0.0

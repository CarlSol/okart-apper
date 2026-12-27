package no.stromberg.okart.posisjon

import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/** Et sted eller en retning i kameraets eget kart, i meter. y er opp. */
data class Rom(val x: Double, val y: Double, val z: Double)

/** Steinen sett fra kameraet. fram er fra kameraet til foten av steinen, i kameraets kart sett ovenfra. hoyde er null når toppen ikke ble pekt ut. */
data class Funn(val fram: Punkt, val avstand: Double, val hoyde: Double?, val sikker: Boolean)

/** Regner ut hvor en stein er når noen har trykket på foten og toppen av den i bildet. */
object Sikte {
    private const val HOLDT = 1.4 // meter over bakken holder de fleste telefonen
    private const val LANGST = 30.0 // lenger unna er et gjett ikke verdt noe

    /**
     * kamera er hvor telefonen er, og bunn og topp er retningene fingeren pekte.
     * bakke er stedet telefonen selv fant der fingeren traff. Er det null, gjetter vi ut fra høyden telefonen holdes i. Det stemmer bare på flat mark, så da er svaret usikkert.
     */
    fun finn(kamera: Rom, bunn: Rom, topp: Rom?, bakke: Rom?): Funn? {
        val fot = bakke ?: run {
            if (bunn.y > -0.03) return null // peker mot himmelen
            val t = HOLDT / -bunn.y
            Rom(kamera.x + bunn.x * t, kamera.y - HOLDT, kamera.z + bunn.z * t)
        }
        val fram = Punkt(fot.x - kamera.x, -(fot.z - kamera.z))
        val r = hypot(fram.x, fram.y)
        if (r < 0.3 || r > LANGST) return null
        val hoyde = topp?.let { t -> hypot(t.x, t.z).takeIf { it > 0.05 }?.let { kamera.y + r * t.y / it - fot.y } }?.takeIf { it > 0.1 && it < 30 }
        return Funn(fram, r, hoyde, bakke != null)
    }

    /** Hvor mye steinen kan ligge feil: stedet til telefonen, retningen og avstanden. */
    fun feil(f: Funn, stedet: Double, grader: Double): Double {
        val a = f.avstand * sin(grader.coerceAtMost(90.0) * PI / 180)
        val b = f.avstand * if (f.sikker) 0.1 else 0.35
        return sqrt(stedet * stedet + a * a + b * b)
    }
}

/** Hvor mye kameraets kart er dreid mot nord, etter kompasset. Snittet av mange, for kompasset svinger. */
class Kompass {
    private var x = 0.0
    private var y = 0.0
    private var n = 0

    /** Retningen kameraet peker, sett ovenfra: i kameraets kart, og etter kompasset (øst og nord). misvisning er grader øst. */
    fun legg(kart: Punkt, kompass: Punkt, misvisning: Double) {
        if (hypot(kart.x, kart.y) < 0.3 || hypot(kompass.x, kompass.y) < 0.3) return // peker nesten rett ned
        val v = atan2(kompass.y, kompass.x) - misvisning * PI / 180 - atan2(kart.y, kart.x)
        x += cos(v)
        y += sin(v)
        n++
    }

    /** Dreiningen, og hvor sikker den er. null til kompasset har fått svinge litt. */
    fun svar(): Innretting.Dreining? {
        if (n < 10) return null
        val r = hypot(x, y) / n
        return Innretting.Dreining(atan2(y, x) * 180 / PI, max(8.0, sqrt(max(0.0, 2 * (1 - r))) * 180 / PI))
    }
}

/** En stein på kartet. satt er der telefonen satte den, og sted er der den er nå. gruppe er steinene som ble pekt ut fra samme sted. */
data class Stein(val id: Int, val gruppe: Int, val navn: String, val satt: Punkt, val sted: Punkt, val feil: Double, val hoyde: Double?, val avstand: Double?, val sikker: Boolean, val flyttet: Boolean = false)

/**
 * Steinene fra kameraet, og rettingen løperen gjør på kartet.
 * Feilen er stort sett den samme for alt som settes i nærheten. «Flytt alle» brukes derfor også på de neste steinene, til løperen glemmer den, går langt eller det har gått en stund.
 */
class Steiner {
    private val alle = LinkedHashMap<Int, Stein>()
    private val angre = ArrayList<Pair<Map<Int, Stein>, Retting?>>()
    private var neste = 1

    data class Retting(val d: Punkt, val sted: Punkt, val tid: Long)

    var retting: Retting? = null
        private set

    val liste: List<Stein> get() = alle.values.toList()

    /** Rettingen som gjelder her og nå, eller null. */
    fun gjelder(sted: Punkt, tid: Long): Punkt? = retting?.takeIf { it.sted.til(sted) <= NAERT && tid - it.tid <= LENGE }?.d

    /** forHaand: løperen har selv lagt den på kartet. Da ligger den der den skal, og rettes ikke. */
    fun sett(gruppe: Int, navn: String, satt: Punkt, feil: Double, funn: Funn?, tid: Long, forHaand: Boolean = false): Stein {
        val r = if (forHaand) null else gjelder(satt, tid)
        val s = Stein(neste++, gruppe, navn, satt, if (r == null) satt else Punkt(satt.x + r.x, satt.y + r.y), feil, funn?.hoyde, funn?.avstand, funn?.sikker ?: false)
        alle[s.id] = s
        return s
    }

    /** Flytter én stein. De andre står, og de neste blir ikke rettet. */
    fun flytt(id: Int, til: Punkt): Stein? {
        val s = alle[id] ?: return null
        husk()
        return s.copy(sted = til, flyttet = true).also { alle[id] = it }
    }

    /** Flytter steinen dit, og alle fra samme sted like langt. */
    fun flyttAlle(id: Int, til: Punkt, tid: Long): List<Stein> {
        val s = alle[id] ?: return emptyList()
        husk()
        val dx = til.x - s.sted.x
        val dy = til.y - s.sted.y
        val ut = alle.values.filter { it.gruppe == s.gruppe }.map { it.copy(sted = Punkt(it.sted.x + dx, it.sted.y + dy), flyttet = true) }
        for (q in ut) alle[q.id] = q
        retting = Retting(Punkt(til.x - s.satt.x, til.y - s.satt.y), til, tid)
        return ut
    }

    fun glem() {
        retting = null
    }

    /** Tar bort den siste flyttingen. Gir steinene som ble endret. */
    fun angre(): List<Stein> {
        val (f, r) = angre.removeLastOrNull() ?: return emptyList()
        val ut = f.values.filter { alle[it.id] != it }
        alle.putAll(f)
        retting = r
        return ut
    }

    val kanAngre get() = angre.isNotEmpty()

    private fun husk() {
        angre.add(alle.toMap() to retting)
        if (angre.size > 50) angre.removeFirstOrNull()
    }

    private companion object {
        const val NAERT = 150.0 // meter
        const val LENGE = 20 * 60_000L
    }
}

/** Et utsnitt av terrenget: midten i grader og siden i meter. */
data class Utsnitt(val midt: Grader, val side: Double = 300.0) {
    /** Vest, sør, øst, nord i grader. */
    fun kanter(): List<Double> {
        val p = Plan(midt)
        val a = p.fra(Punkt(-side / 2, -side / 2))
        val b = p.fra(Punkt(side / 2, side / 2))
        return listOf(a.lon, a.lat, b.lon, b.lat)
    }

    fun dekker(g: Grader, marg: Double = 40.0): Boolean = Plan(midt).til(g).let { maxOf(it.x, -it.x, it.y, -it.y) <= side / 2 - marg }

    companion object {
        /** Så få utsnitt som mulig som dekker alle stedene. */
        fun rundt(steder: List<Grader>): List<Utsnitt> {
            val ut = ArrayList<Utsnitt>()
            for (g in steder) if (ut.none { it.dekker(g, 60.0) }) ut.add(Utsnitt(g))
            return ut
        }
    }
}

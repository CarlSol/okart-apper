package no.stromberg.okart.regler

import kotlin.math.roundToInt

/** Det som kan skje. ord er navnet nettsiden og fasiten bruker. */
enum class Hva(val ord: String) {
    POST("post"),
    MAAL("mål"),
    ANNEN("annen"), // ved en post som ikke er den neste
    HULL("hull"), // GPS-en har vært borte. Meldes ved den første målingen etterpå, og i er -1
}

/** Slik ble posten tatt. ord er navnet nettsiden bruker. */
enum class Hvordan(val ord: String) {
    GPS("gps"),
    KNAPP("knapp"),
    HOPPET("hoppet"), // løperen ga opp å finne den
}

/** Er det grunn til å spørre en gang til før «Jeg er ved posten» gjelder? */
enum class Tvil {
    NEI,
    UTEN, // telefonen vet ikke hvor den er
    LANGT, // telefonen mener løperen er et annet sted
}

data class Hendelse(val hva: Hva, val i: Int, val tid: Long)

/** m er meter fra posten, slik telefonen så det, og feil er meter, slik den meldte den. Begge er null når den ikke visste, og når posten er hoppet over. */
data class Tatt(val tid: Long, val hvordan: Hvordan, val m: Int?, val feil: Int?)

/** Alt som må lagres for å fortsette løpet, med de samme navnene som nettsiden. Den endres aldri, så den kan sendes og lagres mens løpet går. */
data class Tilstand(
    val start: Long? = null,
    val slutt: Long? = null,
    val tatt: Map<Int, Tatt> = emptyMap(), // etter plassen i løypa
    val hull: List<List<Long>> = emptyList(), // [fra, til] for hver gang GPS-en var borte
    val hjelp: List<Long> = emptyList(), // når løperen så hvor han var på kartet
)

/**
 * Ett løp på en løype. Tar imot målinger og knappetrykk, og svarer med det som skjedde.
 * Tidene er millisekunder og kommer utenfra. i er plassen i loype.steder. Alt må kalles fra samme tråd.
 * fra er tilstanden som ble lagret, når løpet skal fortsette etter at appen har stoppet. Løypa må være den samme.
 */
class Postlop(private val loype: Loype, fra: Tilstand = Tilstand()) {
    var tilstand: Tilstand = fra
        private set

    /** Målingene vi begynte å tro på ved den siste målingen. De skal inn i sporet. Et nytt sted som har holdt seg, gir flere på en gang. */
    var nye: List<Maaling> = emptyList()
        private set
    private val steder = loype.steder
    private val r = loype.regler
    private val naer = Naer(r)
    private var sagt: Int? = null // posten vi sist sa fra om

    // Da forrige post ble tatt. Det løperen gjorde før, teller ikke for den neste. En post som er hoppet over, flytter den ikke
    private var fraTid: Long = maxOf(
        fra.start ?: 0L,
        fra.tatt.values.filter { it.hvordan != Hvordan.HOPPET }.maxOfOrNull { it.tid } ?: 0L,
    )

    val iGang: Boolean
        get() = tilstand.start != null && tilstand.slutt == null

    /** Postene som ikke er tatt eller hoppet over. */
    val igjen: List<Int>
        get() = steder.indices.filter { steder[it].slag == Slag.POST && it !in tilstand.tatt }

    /** Den løperen skal til nå. null i postplukk, der alle som er igjen, er like gode, og når alt er tatt i en løype uten mål. */
    val neste: Int?
        get() {
            val poster = igjen
            if (poster.isNotEmpty()) return if (loype.rekke) poster[0] else null
            return steder.indices.lastOrNull { steder[it].slag == Slag.MAAL }
        }

    fun begynn(tid: Long) {
        tilstand = tilstand.copy(start = tid)
        fraTid = tid
    }

    fun avslutt(tid: Long) {
        if (iGang) tilstand = tilstand.copy(slutt = tid)
    }

    /** Løperen så hvor han var på kartet. Det står i resultatet. */
    fun hjelp(tid: Long) {
        if (iGang) tilstand = tilstand.copy(hjelp = tilstand.hjelp + tid)
    }

    /** Tar imot en måling. Svaret er det som skjedde, som oftest ingenting. Send også de dårlige. */
    fun maaling(m: Maaling): List<Hendelse> {
        nye = emptyList()
        if (!iGang) return emptyList()
        val sist = naer.trodd.lastOrNull()?.tid ?: Long.MIN_VALUE
        val svar = naer.legg(m)
        if (svar != Svar.OK && svar != Svar.HULL) return emptyList()
        nye = naer.trodd.filter { it.tid > sist }

        val ut = mutableListOf<Hendelse>()
        if (svar == Svar.HULL) {
            tilstand = tilstand.copy(hull = tilstand.hull.plusElement(listOf(sist, m.tid)))
            ut.add(Hendelse(Hva.HULL, -1, m.tid))
        }
        val forrige = sagt
        if (forrige != null && langt(m, steder[forrige]) > naer.ring(loype.tak[forrige]) * r.ute) sagt = null

        val maal = neste
        val her = (if (maal != null) listOf(maal) else igjen).firstOrNull { ved(it) }
        if (her != null) {
            ut.add(ta(her, m.tid, Hvordan.GPS, m))
            return ut
        }
        if (loype.rekke && maal != null && sagt == null) {
            val annen = igjen.firstOrNull { it != maal && !steder[it].samme(steder[maal]) && langt(m, steder[it]) <= naer.ring(loype.tak[it]) && ved(it) }
            if (annen != null) {
                sagt = annen
                ut.add(Hendelse(Hva.ANNEN, annen, m.tid))
            }
        }
        return ut
    }

    /** Skal appen spørre en gang til før knapp()? p er den siste målingen, eller null når den ikke er fersk. */
    fun tviler(i: Int, p: Maaling?): Tvil {
        if (p == null || !p.gyldig || p.feil > r.grov) return Tvil.UTEN
        return if (langt(p, steder[i]) > r.vid + 1.6 * p.feil) Tvil.LANGT else Tvil.NEI // 1,6 ganger feilen er der løperen nesten helt sikkert er
    }

    /**
     * «Jeg er ved posten». p er som i tviler(). Resultatet viser hvor langt unna telefonen mente løperen var.
     * Gir null når posten ikke kan tas nå. Det skjer når GPS-en tok den like før trykket kom fram.
     */
    fun knapp(i: Int, tid: Long, p: Maaling?): Hendelse? {
        return if (iGang && (i == neste || i in igjen)) ta(i, tid, Hvordan.KNAPP, p) else null
    }

    /** Løperen gir opp å finne posten. Gjør ingenting når den alt er tatt. */
    fun hoppOver(i: Int, tid: Long) {
        if (!iGang || i !in igjen) return
        tilstand = tilstand.copy(tatt = tilstand.tatt + (i to Tatt(tid, Hvordan.HOPPET, null, null)))
        sagt = null
    }

    private fun ta(i: Int, tid: Long, hvordan: Hvordan, p: Maaling?): Hendelse {
        val sted = if (p != null && p.gyldig) p else null
        val tatt = Tatt(tid, hvordan, sted?.let { langt(it, steder[i]).roundToInt() }, sted?.feil?.roundToInt())
        val iMaal = steder[i].slag == Slag.MAAL
        tilstand = tilstand.copy(tatt = tilstand.tatt + (i to tatt), slutt = if (iMaal) tid else null)
        sagt = i
        fraTid = tid
        return Hendelse(if (iMaal) Hva.MAAL else Hva.POST, i, tid)
    }

    private fun ved(i: Int): Boolean = naer.vedden(steder[i], loype.tak[i], fraTid)
}

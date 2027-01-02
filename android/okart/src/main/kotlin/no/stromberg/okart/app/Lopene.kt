package no.stromberg.okart.app

import no.stromberg.okart.regler.Hendelse
import no.stromberg.okart.regler.Hva
import no.stromberg.okart.regler.Maaling
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException

/** Et nei til siden. feil er et av ordene i bro.json. */
class Nei(val feil: String) : Exception(feil)

/** Det løpet trenger fra telefonen. */
interface Verden {
    /** Klokka på telefonen i ms. Den går aldri bakover mens et løp går. */
    fun naa(): Long

    /** null når appen kan følge løperen, ellers «posisjon-nei» eller «posisjon-av». */
    fun stengt(): String?

    /** Begynner å følge løperen. Usann når telefonen ikke gir lov. */
    fun folg(lop: Lop): Boolean

    /** Slutter å følge løperen. ferdig er sann når løpet er slutt, og ikke bare avbrutt av et nytt. */
    fun slipp(lop: Lop, ferdig: Boolean)

    /** Spiller en lyd og rister. navn er et av ordene for lyd i bro.json, eller «borte», som bare rister. */
    fun signal(navn: String)

    /** En post er tatt i et ekte løp som følges nå. i er plassen i loype.steder. */
    fun postTatt(lop: Lop, i: Int) = Unit

    /** Viser i varselet hvordan løpet står. */
    fun vis(lop: Lop)

    /** Et vink til siden. */
    fun send(hva: String, data: JSONObject)
}

/**
 * Løpene på telefonen, og det som følges nå. Svarer på alle kallene som begynner med «lop.», slik avtalen i felles/bro/bro.md sier.
 * Ren Kotlin uten Android. Alt må kalles fra samme tråd.
 */
class Lopene(private val lager: Lager, private val verden: Verden) {
    /** Løpet som følges nå. */
    var aktiv: Lop? = null
        private set
    private var fulgtFra = 0L
    private var skrevet = 0L
    private var forrigeTid = 0L
    private var gps: Gps? = null
    private var sagtBorte = false
    private val spor = mutableListOf<Maaling>() // målinger som ikke er skrevet ennå

    /** Svaret på et kall. null er også et svar. */
    @Throws(Nei::class)
    fun kall(hva: String, d: JSONObject): Any? = try {
        when (hva) {
            "lop.start" -> start(d)
            "lop.tilstand" -> if (d.isNull("id")) nyeste()?.let { svar(it, medSide = true) } else finn(d.getString("id"))?.let { svar(it) }
            "lop.videre" -> videre(maaFinne(d))
            "lop.knapp" -> endre(maaFinne(d)) { l -> l.knapp(d.getInt("i"), verden.naa()) }
            "lop.hopp" -> endre(maaFinne(d)) { l -> l.hopp(d.getInt("i"), verden.naa()); null }
            "lop.hjelp" -> endre(maaFinne(d)) { l -> l.hjelp(verden.naa()); null }
            "lop.avslutt" -> avslutt(maaFinne(d), d.tall("tid"))
            "lop.spor" -> {
                val l = maaFinne(d)
                if (l === aktiv) skriv(l)
                lager.spor(l.id, d.optInt("fra").coerceAtLeast(0))
            }
            "lop.alle" -> JSONArray().also { ut ->
                val hvem = d.tekst("hvem")
                for (l in lager.alle()) if (l.hvem == hvem) ut.put(svar(aktiv?.takeIf { it.id == l.id } ?: l, medSide = true, merk = false))
            }
            "lop.slett" -> {
                val id = d.getString("id")
                aktiv?.takeIf { it.id == id }?.let { slipp(it, ferdig = false) }
                lager.slett(id)
                null
            }
            else -> throw Nei("ukjent")
        }
    } catch (e: JSONException) {
        throw Nei("ugyldig")
    }

    private fun finn(id: String): Lop? = aktiv?.takeIf { it.id == id } ?: lager.les(id)

    private fun maaFinne(d: JSONObject): Lop = finn(d.getString("id")) ?: throw Nei("finnes-ikke")

    private fun nyeste(): Lop? = lager.alle().firstOrNull()?.let { l -> aktiv?.takeIf { it.id == l.id } ?: l }

    /** merk: siden viser dette løpet nå, så et som er slutt, trenger ikke åpnes av seg selv neste gang. */
    private fun svar(l: Lop, medSide: Boolean = false, merk: Boolean = true): JSONObject {
        if (merk && !l.sett && l.tilstand.slutt != null) {
            l.sett = true
            lagre(l)
        }
        return l.svar(verden.naa(), l === aktiv, medSide)
    }

    private fun start(d: JSONObject): JSONObject {
        val nytt = Lop.nytt(d) ?: throw Nei("ugyldig")
        finn(nytt.id)?.let { return svar(it) } // det samme en gang til
        verden.stengt()?.let { throw Nei(it) }
        aktiv?.let {
            it.avslutt(verden.naa())
            slipp(it, ferdig = false)
        }
        nytt.begynn(verden.naa())
        try {
            lager.nytt(nytt)
        } catch (e: IOException) {
            throw Nei("fullt")
        }
        if (!folg(nytt)) {
            lager.slett(nytt.id)
            throw Nei("posisjon-nei")
        }
        lager.rydd()
        return svar(nytt)
    }

    private fun folg(l: Lop): Boolean {
        aktiv = l
        fulgtFra = verden.naa()
        skrevet = fulgtFra
        forrigeTid = 0L
        gps = null
        sagtBorte = false
        spor.clear()
        if (!verden.folg(l)) {
            aktiv = null
            return false
        }
        verden.signal("start")
        verden.vis(l)
        return true
    }

    private fun videre(l: Lop): JSONObject {
        if (l === aktiv || !l.iGang) return svar(l)
        verden.stengt()?.let { throw Nei(it) }
        aktiv?.let {
            it.avslutt(verden.naa())
            slipp(it, ferdig = false)
        }
        val igjen = l.igjenFra(verden.naa())
        lager.rettSpor(l.id)
        if (!folg(igjen)) throw Nei("posisjon-nei")
        lagre(igjen)
        return svar(igjen)
    }

    /** Android har startet tjenesten igjen etter at appen ble stoppet. Gir løpet som skal følges, eller null når det ikke er noe. */
    fun avbrutt(): Lop? = if (aktiv != null) null else lager.alle().firstOrNull()?.takeIf { it.iGang && verden.naa() - it.sist < GAMMELT }

    fun fortsett(l: Lop): Boolean = try {
        videre(l)
        true
    } catch (e: Nei) {
        false
    }

    private fun avslutt(l: Lop, tid: Long?): JSONObject {
        val naa = verden.naa()
        if (l.iGang) {
            l.avslutt((tid ?: naa).coerceAtMost(naa))
            if (l === aktiv) {
                verden.signal("mål")
                slipp(l, ferdig = true)
            } else {
                lagre(l)
            }
        }
        return svar(l)
    }

    private fun endre(l: Lop, f: (Lop) -> Hendelse?): JSONObject {
        f(l)?.let { hendte(l, listOf(it)) }
        lagre(l)
        if (l === aktiv) verden.vis(l)
        return svar(l)
    }

    /** En måling fra GPS-en. feil er NaN når telefonen ikke vet den. */
    fun sted(lon: Double, lat: Double, feil: Double, tid: Long) {
        val l = aktiv ?: return
        if (tid - forrigeTid < TETTEST) return
        forrigeTid = tid
        sagtBorte = false
        val (hendt, nye) = l.maaling(lon, lat, feil, tid)
        spor += nye
        if (hendt.isNotEmpty()) hendte(l, hendt)
        if (l === aktiv) gpsEndret(l)
    }

    private fun hendte(l: Lop, hendt: List<Hendelse>) {
        for (h in hendt) {
            when (h.hva) {
                Hva.POST -> {
                    verden.signal("post")
                    if (l === aktiv) verden.postTatt(l, h.i)
                }
                Hva.MAAL -> verden.signal("mål")
                Hva.ANNEN -> verden.signal("feil")
                Hva.HULL -> Unit
            }
            verden.send("lop.hendelse", JSONObject().put("id", l.id).put("hva", h.hva.ord).put("i", h.i).put("tid", h.tid))
        }
        if (l !== aktiv) return
        if (l.iGang) {
            skriv(l)
            verden.vis(l)
        } else {
            slipp(l, ferdig = true)
        }
    }

    private fun gpsEndret(l: Lop) {
        val naa = verden.naa()
        val ny = l.gps(naa)
        if (ny == gps) return
        gps = ny
        verden.send("lop.gps", JSONObject().put("id", l.id).put("slag", ny.ord).put("feil", l.feil(naa) ?: JSONObject.NULL))
        verden.vis(l)
    }

    /** Hvert sekund mens et løp går. */
    fun tikk() {
        val l = aktiv ?: return
        val naa = verden.naa()
        gpsEndret(l)
        if (!sagtBorte && naa - (l.sisteTid ?: fulgtFra) >= SI_BORTE) {
            sagtBorte = true
            verden.signal("borte")
            verden.vis(l)
        }
        if (naa - (l.tilstand.start ?: naa) > LENGST) {
            avslutt(l, null) // glemt. Da skal ikke telefonen gå tom for strøm
        } else if (naa - skrevet >= SKRIV) {
            skriv(l)
        }
    }

    /** Er posisjonen borte så lenge at varselet skal si det? */
    val borte: Boolean get() = sagtBorte

    /** Telefonen stopper tjenesten. Løpet er ikke slutt, og kan fortsettes. */
    fun stoppet() {
        aktiv?.let { skriv(it) }
        aktiv = null
    }

    private fun slipp(l: Lop, ferdig: Boolean) {
        skriv(l)
        aktiv = null
        verden.slipp(l, ferdig)
    }

    private fun skriv(l: Lop) {
        val naa = verden.naa()
        skrevet = naa
        l.sist = l.tilstand.slutt ?: naa
        try {
            lager.leggSpor(l.id, spor)
            spor.clear()
        } catch (e: IOException) {
            // full telefon: målingene blir liggende her, og vi prøver igjen om fem sekunder
        }
        lagre(l)
    }

    private fun lagre(l: Lop) {
        try {
            lager.skriv(l)
        } catch (e: IOException) {
            // løpet går videre i minnet, og neste gang prøver vi igjen
        }
    }

    /** Siden appen skal åpne: et løp som går, ble avbrutt, eller er slutt uten at løperen har sett resultatet. null er forsiden. */
    fun sti(): String? = (aktiv ?: lager.alle().firstOrNull())?.takeIf { it.iGang && (it === aktiv || verden.naa() - it.sist < DOGN) || !it.sett && it.tilstand.slutt?.let { s -> verden.naa() - s < DOGN } == true }?.adresse

    companion object {
        const val SKRIV = 5_000L // ms mellom hver gang sporet lagres
        const val SI_BORTE = 120_000L // ms uten posisjon før telefonen rister
        const val GAMMELT = 4 * 3_600_000L // så lenge etter fortsetter appen av seg selv
        const val LENGST = 12 * 3_600_000L // et løp som har gått så lenge, er glemt
        private const val DOGN = 12 * 3_600_000L
        private const val TETTEST = 500L // reglene er laget for én måling i sekundet
    }
}

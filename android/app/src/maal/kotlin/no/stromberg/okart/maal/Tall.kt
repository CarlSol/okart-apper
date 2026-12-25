package no.stromberg.okart.maal

// Regner ut hva som skjedde, fra loggene. Ingenting her er knyttet til Android, så det kan prøves uten telefon.

/** Én linje i loggen. ms er tiden siden telefonen ble slått på, og den går også når telefonen sover. */
class Hendelse(val ms: Long, val slag: String, val felt: List<String>) {
    fun tall(i: Int): Double = felt.getOrNull(i)?.toDoubleOrNull() ?: 0.0
}

fun lesLogg(linjer: List<String>): List<Hendelse> = linjer.mapNotNull { linje ->
    val d = linje.trim().split(' ')
    val ms = d[0].toLongOrNull()
    if (ms == null || d.size < 2) null else Hendelse(ms, d[1], d.drop(2))
}

/** Hvorfor det ble stille. */
enum class Grunn {
    /** Hele appen sto stille. */
    APPEN,

    /** Appen gikk, men telefonen slo av GPS-en. */
    GPS_AV,

    /** GPS-en var på, men fant ikke stedet. Da er det trær, hus eller lomma det er noe med, ikke telefonen. */
    MOTTAK,

    /** Posisjon ble slått av i innstillingene. */
    BRUKEREN,
}

class Hull(val fra: Long, val til: Long, val grunn: Grunn) {
    val sek: Double get() = (til - fra) / 1000.0
}

/** Det nettsiden fikk med seg mens skjermen var av. */
class Nettside(
    /** GPS-punkter appen sendte, hvor mange som kom fram til prosessen nettsiden går i, og hvor mange siden selv fikk i tide på hver av de to måtene. */
    val sendt: Int, val framme: Int, val fikkA: Int, val fikkB: Int,
    /** Sekunder fra skjermen ble slått av til siden sto stille i mer enn tolv sekunder. null: den stoppet aldri. */
    val stoppet: Double?,
    /** Siden sa selv fra om at den ble frosset. */
    val frosset: Boolean,
    /** Nettsiden ble borte: appen ble sveipet bort, eller telefonen tok den. */
    val lukket: Boolean,
) {
    val fikk: Int get() = maxOf(fikkA, fikkB)
}

class Tall(
    val planlagt: Double, val varte: Double, val ferdig: String?, val fantStedet: Boolean,
    val skjermAv: Double, val lengstAv: Double,
    val lengsteApp: Double, val hullApp: List<Hull>,
    val punkter: Int, val gjentatt: Int, val lengsteGps: Double, val hullGps: List<Hull>,
    val signalerPlanlagt: Int, val spilt: Int, val ristet: Int, val stille: Int, val senest: Double,
    val lader: Double, val batteriFra: Int, val batteriTil: Int, val batteriPerTime: Double?,
    val flytt: Int, val dypHvile: Double, val lettHvile: Double, val sveipet: Boolean,
    val nettside: Nettside,
)

/** Så lenge kan det være stille før reglene i O-kart regner det som et hull. */
const val HULL = 12.0
private const val HULL_MS = 12_000L
private const val I_TIDE = 5_000L // en beskjed som kommer senere, er ikke til nytte for en som løper

private fun avstander(tider: List<Long>): List<Pair<Long, Long>> = tider.zipWithNext()
private fun lengst(tider: List<Long>): Long = avstander(tider).maxOfOrNull { it.second - it.first } ?: 0L

fun regn(tjeneste: List<Hendelse>, side: List<Hendelse>): Tall {
    val start = tjeneste.firstOrNull { it.slag == "start" }
    val planlagt = start?.tall(1)?.toLong() ?: 0L
    val hvert = start?.tall(2)?.toLong() ?: 0L
    val slutt = tjeneste.lastOrNull { it.slag == "slutt" }
    val fant = tjeneste.firstOrNull { it.slag == "funnet" }
    val fra = fant?.ms ?: start?.ms ?: 0L
    val til = maxOf(fra, slutt?.ms ?: tjeneste.lastOrNull()?.ms ?: 0L)
    val inni = tjeneste.filter { it.ms in fra..til }

    // Appen selv: ett slag i sekundet
    val puls = inni.filter { it.slag == "puls" }
    val pulsTider = listOf(fra) + puls.map { it.ms } + til
    val hullApp = avstander(pulsTider).filter { it.second - it.first > HULL_MS }.map { Hull(it.first, it.second, Grunn.APPEN) }

    // Skjermen, laderen og hvilen gjelder fra ett slag til det neste
    var skjermAv = 0L
    var strekk = 0L
    var lengstAv = 0L
    var lader = 0L
    var dyp = 0L
    var lett = 0L
    val av = ArrayList<LongRange>()
    for ((i, p) in puls.withIndex()) {
        val neste = if (i + 1 < puls.size) puls[i + 1].ms else til
        val tid = neste - p.ms
        if (p.tall(1) == 0.0) {
            skjermAv += tid
            strekk += tid
            if (av.isNotEmpty() && av.last().last == p.ms) av[av.size - 1] = av.last().first..neste else av.add(p.ms..neste)
        } else {
            strekk = 0L
        }
        lengstAv = maxOf(lengstAv, strekk)
        if (p.tall(2) != 0.0) lader += tid
        if (p.tall(3) == 2.0) dyp += tid
        if (p.tall(3) == 1.0) lett += tid
    }
    fun erAv(ms: Long) = av.any { ms in it }

    // GPS. Ligger telefonen i ro, kan Android slå av GPS-en og sende det forrige stedet om igjen som om det var nytt. Slike punkter teller ikke.
    // Vi kjenner dem på at stedet er helt likt, og at satellittene ikke har sagt noe på en stund.
    val satellitter = inni.filter { it.slag == "sat" }.map { it.ms }
    val gps = inni.filter { it.slag == "gps" }
    val ekte = gps.filter { p -> p.tall(2) == 0.0 || satellitter.isEmpty() || satellitter.any { it in p.ms - 3_000..p.ms + 3_000 } }
    val gpsTider = listOf(fra) + ekte.map { it.ms } + til
    val hullGps = avstander(gpsTider).filter { it.second - it.first > HULL_MS }.map { (a, b) ->
        val slag = listOf(a) + puls.map { it.ms }.filter { it in a..b } + b
        val hort = listOf(a) + satellitter.filter { it in a..b } + b
        Hull(a, b, when {
            lengst(slag) > HULL_MS -> Grunn.APPEN
            inni.any { it.slag == "posisjonAv" && it.ms in a - 2_000..b } -> Grunn.BRUKEREN
            hort.size > 2 && lengst(hort) <= HULL_MS -> Grunn.MOTTAK
            else -> Grunn.GPS_AV
        })
    }

    val signaler = inni.filter { it.slag == "signal" }
    val skulle = if (hvert == 0L) 0L else minOf(planlagt, til - fra) / hvert

    val batteri = inni.filter { it.slag == "batteri" }
    val foer = batteri.firstOrNull()
    val etter = batteri.lastOrNull()
    val timer = if (foer == null || etter == null) 0.0 else (etter.ms - foer.ms) / 3_600_000.0
    val perTime = if (foer == null || etter == null || timer < 0.1) null else {
        val hele = if (foer.tall(0) > 0) foer.tall(1) / foer.tall(0) else 0.0 // ladning per prosent. Den er mye finere enn hele prosent
        if (hele > 0 && etter.tall(1) > 0) (foer.tall(1) - etter.tall(1)) / hele / timer else (foer.tall(0) - etter.tall(0)) / timer
    }

    return Tall(
        planlagt = planlagt / 1000.0, varte = (til - fra) / 1000.0, ferdig = slutt?.felt?.firstOrNull(), fantStedet = fant != null,
        skjermAv = skjermAv / 1000.0, lengstAv = lengstAv / 1000.0,
        lengsteApp = lengst(pulsTider) / 1000.0, hullApp = hullApp,
        punkter = ekte.size, gjentatt = gps.size - ekte.size, lengsteGps = lengst(gpsTider) / 1000.0, hullGps = hullGps,
        signalerPlanlagt = skulle.toInt(), spilt = signaler.count { it.tall(2) == 1.0 && it.tall(3) == 1.0 }, ristet = signaler.count { it.tall(4) == 1.0 },
        stille = signaler.count { it.tall(5) == 0.0 }, senest = (signaler.maxOfOrNull { it.ms - it.tall(1).toLong() } ?: 0L) / 1000.0,
        lader = lader / 1000.0, batteriFra = foer?.tall(0)?.toInt() ?: 0, batteriTil = etter?.tall(0)?.toInt() ?: 0, batteriPerTime = perTime,
        flytt = inni.count { it.slag == "flytt" }, dypHvile = dyp / 1000.0, lettHvile = lett / 1000.0, sveipet = inni.any { it.slag == "sveip" },
        nettside = regnSide(side.filter { it.ms in fra..til }, gps, av, til, ::erAv),
    )
}

private fun regnSide(side: List<Hendelse>, gps: List<Hendelse>, av: List<LongRange>, til: Long, erAv: (Long) -> Boolean): Nettside {
    fun iTide(slag: String) = side.filter { it.slag == slag && erAv(it.tall(1).toLong()) && it.ms - it.tall(1).toLong() <= I_TIDE }.map { it.felt.firstOrNull() }.distinct().size
    val livstegn = side.filter { it.slag == "a" || it.slag == "b" || it.slag == "tikk" }.map { it.ms }
    // Den første gangen siden ble stille etter at skjermen ble slått av
    val stoppet = av.firstNotNullOfOrNull { r ->
        val tider = listOf(r.first) + livstegn.filter { it in r } + minOf(r.last, til)
        avstander(tider).firstOrNull { it.second - it.first > HULL_MS }?.let { (it.first - r.first) / 1000.0 }
    }
    return Nettside(
        sendt = gps.count { erAv(it.ms) }, framme = iTide("fikk"), fikkA = iTide("a"), fikkB = iTide("b"),
        stoppet = stoppet, frosset = side.any { it.slag == "frys" }, lukket = side.any { it.slag == "lukket" || it.slag == "borte" },
    )
}

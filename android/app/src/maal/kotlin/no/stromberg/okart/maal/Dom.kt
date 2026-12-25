package no.stromberg.okart.maal

import java.util.Locale
import kotlin.math.roundToInt

// Svaret på målingen: lar telefonen en app følge GPS-en, pipe og riste i en hel time med skjermen av?
// Bare det telefonen selv er skyld i, gir «Nei». Er målingen for dårlig til å svare, står det «Vet ikke ennå», og hva som må gjøres annerledes.

enum class Svar(val ord: String) { JA("Ja"), NESTEN("Nesten"), NEI("Nei"), VET_IKKE("Vet ikke ennå") }

/** Det løperen selv sier om signalene. */
enum class Merket(val ord: String) { ALLE("Alle"), NOEN("Bare noen"), INGEN("Ingen"), VET_IKKE("Vet ikke") }

/** Appen ble borte før målingen var ferdig. */
class Stopp(val hvem: Hvem, val hvorfor: String) {
    enum class Hvem { TELEFONEN, BRUKEREN, FEIL }
}

class Dom(val svar: Svar, val hvorfor: String, val videre: String = "")

private fun nei(hvorfor: String, videre: String = "") = Dom(Svar.NEI, hvorfor, videre)
private fun vetIkke(hvorfor: String, videre: String) = Dom(Svar.VET_IKKE, hvorfor, videre)

fun dom(t: Tall, stopp: Stopp?, lyd: Merket, rist: Merket): Dom {
    val igjen = "Gjør målingen en gang til."
    if (stopp != null) return when (stopp.hvem) {
        Stopp.Hvem.TELEFONEN -> nei("Telefonen stoppet appen etter ${tid(t.varte)}.", stopp.hvorfor)
        Stopp.Hvem.BRUKEREN -> vetIkke("Appen ble stoppet etter ${tid(t.varte)}.", "${stopp.hvorfor} $igjen")
        Stopp.Hvem.FEIL -> vetIkke("Måleappen sluttet å virke etter ${tid(t.varte)}.", "Det er vår feil, ikke telefonens. Send oss rapporten.")
    }
    if (!t.fantStedet) return vetIkke("Telefonen fant ikke ut hvor du er.", "Gå ut, vent til du hører ett langt pip, og prøv igjen.")
    if (t.ferdig == Tilstand.TELEFONEN) return nei("Telefonen stoppet målingen etter ${tid(t.varte)}.")

    // Det telefonen er skyld i. Dette gjelder selv om resten av målingen er dårlig
    t.hullApp.maxByOrNull { it.sek }?.let { return nei("Telefonen satte appen på vent i ${tid(it.sek)}.", "I et løp ville du mistet postene du løp forbi da.") }
    t.hullGps.filter { it.grunn == Grunn.GPS_AV }.maxByOrNull { it.sek }?.let { return nei("Telefonen slo av GPS-en i ${tid(it.sek)}.", "I et løp ville du mistet postene du løp forbi da.") }
    if (t.spilt < t.signalerPlanlagt) return nei("Telefonen spilte bare ${t.spilt} av ${t.signalerPlanlagt} signaler.")
    if (t.senest > HULL) return nei("Et signal kom ${tid(t.senest)} for sent.")

    // Er målingen god nok til å svare?
    if (t.ferdig != Tilstand.FERDIG) return vetIkke("Målingen ble stoppet etter ${tid(t.varte)}.", "La den gå helt til du hører fire pip oppover.")
    if (t.lader > 60) return vetIkke("Telefonen sto til lading i ${tid(t.lader)}.", "Da sparer den ikke strøm, og svaret teller ikke. Ta ut laderen. $igjen")
    if (t.skjermAv < t.planlagt * 0.8) return vetIkke("Skjermen var på i ${tid(t.varte - t.skjermAv)}.", "Slå den av med en gang du hører det lange pipet, og la den være av. $igjen")
    if (t.hullGps.any { it.grunn == Grunn.BRUKEREN }) return vetIkke("Posisjon ble slått av underveis.", "Slå den på i innstillingene. $igjen")
    val mottak = t.hullGps.filter { it.grunn == Grunn.MOTTAK }.sumOf { it.sek }
    if (mottak > t.planlagt * 0.1) return vetIkke("GPS-en hadde for dårlig mottak i ${tid(mottak)}.", "Det er ikke telefonen som stoppet den. Gå ute, og ikke sitt inne eller i bil. $igjen")
    if (t.flytt * 25 < t.planlagt * 0.1) return vetIkke("Telefonen lå nesten i ro hele tiden.", "Ha den i lomma og gå en tur. $igjen") // under 360 meter på en time

    if (lyd != Merket.ALLE && rist != Merket.ALLE) return if (lyd == Merket.VET_IKKE && rist == Merket.VET_IKKE) vetIkke("Telefonen fulgte deg hele tiden, men du vet ikke om du merket signalene.", "Tell dem neste gang. $igjen")
    else Dom(Svar.NESTEN, "Telefonen fulgte deg hele tiden, men du merket ikke alle signalene.", if (t.stille > 0) "Lyden var skrudd helt ned." else "Skru opp lyden, eller ha telefonen nærmere kroppen.")
    return Dom(Svar.JA, "Telefonen fulgte deg i ${tid(t.varte)} med skjermen av, og du merket alle signalene.", "Svaret gjelder denne telefonen. Andre merker kan stoppe apper oftere.")
}

/** Skal vi spørre om signalene? Bare når det er det eneste som mangler. */
fun trengerSvar(t: Tall, stopp: Stopp?) = dom(t, stopp, Merket.ALLE, Merket.ALLE).svar == Svar.JA

/** «58 min 3 s», «45 s» eller «1,2 s». */
fun tid(sek: Double): String {
    val s = sek.roundToInt()
    return when {
        sek < 9.95 -> "${tall(sek)} s"
        s < 60 -> "$s s"
        s % 60 == 0 -> "${s / 60} min"
        else -> "${s / 60} min ${s % 60} s"
    }
}

fun tall(v: Double): String = String.format(Locale.ROOT, "%.1f", v).replace('.', ',')

/** Linjene i rapporten: [hva, svar]. Stedet er aldri med. */
fun rader(t: Tall): List<Pair<String, String>> = listOf(
    "Målte i" to "${tid(t.varte)} av ${tid(t.planlagt)}",
    "Skjermen var av" to "${tid(t.skjermAv)}, lengst ${tid(t.lengstAv)} i strekk",
    "Appen sto stille" to "Lengst ${tid(t.lengsteApp)}",
    "GPS-punkter" to "${t.punkter}. Lengst mellom to: ${tid(t.lengsteGps)}" + if (t.gjentatt > 0) ". ${t.gjentatt} var det samme stedet om igjen, og teller ikke" else "",
    "Hull i GPS-en" to if (t.hullGps.isEmpty()) "Ingen over ${HULL.toInt()} sekunder" else t.hullGps.joinToString("\n") { "${tid(it.sek)}: ${grunn(it.grunn)}" },
    "Signaler" to "${t.spilt} av ${t.signalerPlanlagt} spilt, ${t.ristet} ristet. Mest forsinket: ${tid(t.senest)}" + if (t.stille > 0) ". Lyden var helt nede ved ${t.stille}" else "",
    "Batteri" to "${t.batteriFra} % til ${t.batteriTil} %" + (t.batteriPerTime?.let { ". ${tall(it)} % på en time" } ?: "") + if (t.lader > 0) ". Sto til lading i ${tid(t.lader)}" else "",
    "Telefonen hvilte" to if (t.dypHvile + t.lettHvile == 0.0) "Nei" else "Dypt i ${tid(t.dypHvile)}, lett i ${tid(t.lettHvile)}",
    "Du flyttet deg" to "Minst ${t.flytt * 25} meter",
)

private fun grunn(g: Grunn) = when (g) {
    Grunn.APPEN -> "telefonen satte appen på vent"
    Grunn.GPS_AV -> "telefonen slo av GPS-en"
    Grunn.MOTTAK -> "dårlig mottak"
    Grunn.BRUKEREN -> "posisjon var slått av"
}

/** Det samme spørsmålet for en nettside: kunne O-kart klart seg uten egne regler i appen? */
fun omNettsiden(n: Nettside): String {
    if (n.sendt == 0) return "Skjermen var aldri av, så vi vet ikke."
    val fikk = "Den fikk med seg ${n.fikk} av ${n.sendt} GPS-punkter mens skjermen var av."
    return when {
        n.lukket -> "$fikk Den ble lukket underveis."
        n.stoppet != null -> "$fikk Den stoppet ${tid(n.stoppet)} etter at skjermen ble slått av${if (n.frosset) ", og sa selv fra om at den ble satt på vent" else ""}."
        n.fikk < n.sendt * 0.95 -> "$fikk Den gikk hele tiden, men mistet noen."
        else -> "$fikk Den gikk hele tiden."
    } + if (n.framme < n.sendt * 0.9) " Telefonen stoppet også prosessen den går i." else ""
}

/** Hele rapporten som tekst, til å dele. */
fun rapport(dom: Dom, t: Tall, lyd: Merket?, rist: Merket?, telefon: List<Pair<String, String>>): String = buildString {
    appendLine("O-kart måling")
    appendLine("Svar: ${dom.svar.ord}. ${dom.hvorfor} ${dom.videre}".trim())
    appendLine()
    for ((a, b) in rader(t)) appendLine("$a: ${b.replace("\n", "; ")}")
    if (lyd != null && rist != null) appendLine("Du hørte: ${lyd.ord.lowercase()}. Du kjente: ${rist.ord.lowercase()}")
    appendLine()
    appendLine("En nettside i bakgrunnen: ${omNettsiden(t.nettside)}")
    appendLine("Fram til prosessen: ${t.nettside.framme}. Med JavaScript: ${t.nettside.fikkA}. Med fast kanal: ${t.nettside.fikkB}")
    appendLine()
    for ((a, b) in telefon) appendLine("$a: $b")
    append("Stedet er ikke med i rapporten.")
}

/** Tallene til prøvene i emulator, som JSON. */
fun somJson(dom: Dom, t: Tall): String {
    fun tekst(s: String?) = if (s == null) "null" else "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", " ") + "\""
    val n = t.nettside
    return listOf(
        "svar" to tekst(dom.svar.name), "hvorfor" to tekst(dom.hvorfor), "ferdig" to tekst(t.ferdig), "planlagt" to t.planlagt, "varte" to t.varte, "skjermAv" to t.skjermAv, "lengstAv" to t.lengstAv,
        "lengsteApp" to t.lengsteApp, "lengsteGps" to t.lengsteGps, "hullGps" to t.hullGps.size, "punkter" to t.punkter, "gjentatt" to t.gjentatt,
        "signaler" to t.signalerPlanlagt, "spilt" to t.spilt, "ristet" to t.ristet, "senest" to t.senest, "lader" to t.lader, "flytt" to t.flytt, "dypHvile" to t.dypHvile, "lettHvile" to t.lettHvile,
        "sideSendt" to n.sendt, "sideFramme" to n.framme, "sideA" to n.fikkA, "sideB" to n.fikkB, "sideStoppet" to n.stoppet, "sideFrosset" to n.frosset, "sideLukket" to n.lukket,
    ).joinToString(",\n  ", "{\n  ", "\n}\n") { (k, v) -> "\"$k\": $v" }
}

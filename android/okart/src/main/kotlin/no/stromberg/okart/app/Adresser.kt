package no.stromberg.okart.app

/** Den eneste adressen som vises i appen, og den eneste broen svarer. */
const val VAAR = "https://omap.stromberg.no"

/** Hva appen gjør med en adresse noen vil åpne. */
enum class Vei {
    HER, // vises i appen
    INNLOGGING, // Google, Microsoft og Cloudflare. De slipper ikke innlogging inn i apper, så vi viser til koden på e-post
    UT, // åpnes i nettleseren
    RING, // et nummer. Telefonen viser det, og den som holder den, må selv trykke på ring
    STOPP, // åpnes ikke
}

/** Skjermen på telefonen til et barn på Trygg trening. Er delen av på tjeneren, finnes ikke siden. Utgaven til Google Play viser den aldri i appen. */
const val TRYGG = "/trygg/barn"

/** Løpene og innloggingen ligger i appen, og ikke i nettleseren. Derfor må alt en løper trenger, vises her. */
private val HER = Regex("/(vis|ruter|inn|konto|slett|melding|vilkar|personvern|manual|hjelp|endringer|forside|flyttet|trygg/barn)?(\\.html)?")
private val NUMMER = Regex("tel:\\+?[0-9 ]{3,20}")
private val HER_UNDER = Regex("/(manual|forside|endringer)/.*")
private val INNLOGGING = Regex("/(logginn|inn/(google|microsoft)(/.*)?)")
private val UUID = Regex("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")
private val STI = Regex("/vis\\?[^#\\s\\\\]{1,600}")

/** Er dette vår egen adresse? Etter navnet må det komme en skråstrek, ellers kan resten være et annet sted: «…stromberg.no.eksempel.no» eller med en krøllalfa etter navnet. */
fun erVaar(url: String): Boolean = (url == VAAR || url.startsWith("$VAAR/")) && url.none { it == '\\' || it <= ' ' }

/** Stien i en av våre adresser, uten det som står etter ? og #. */
fun sti(url: String): String = url.removePrefix(VAAR).substringBefore('#').substringBefore('?').ifEmpty { "/" }

/** prove er sann i prøveutgaven. Der ligger prøvesidene i appen. */
fun vei(url: String, prove: Boolean = false): Vei {
    if (erVaar(url)) {
        val sti = sti(url)
        return when {
            ".." in sti -> Vei.STOPP
            INNLOGGING.matches(sti) -> Vei.INNLOGGING
            sti.removeSuffix(".html") == TRYGG && !BuildConfig.TRYGG -> Vei.UT
            HER.matches(sti) || HER_UNDER.matches(sti) || (prove && sti.startsWith("/bro/")) -> Vei.HER
            else -> Vei.UT // tegning og utskrift er laget for en større skjerm, og nettvisningen kan ikke skrive ut
        }
    }
    if (NUMMER.matches(url)) return Vei.RING
    return if (listOf("https://", "http://", "mailto:").any { url.startsWith(it, ignoreCase = true) }) Vei.UT else Vei.STOPP
}

/** Id-en på et løp blir et filnavn. */
fun erUuid(id: String): Boolean = UUID.matches(id)

/** Siden som åpnes når løperen trykker på varselet. */
fun erSti(sti: String): Boolean = STI.matches(sti)

/** Et filnavn siden har laget, slik det kan lagres. null når det ikke kan brukes. */
fun filnavn(navn: String): String? = navn.trim().takeIf { it.length in 1..120 && !it.startsWith(".") && it.none { c -> c < ' ' || c in "/\\:*?\"<>|" } }

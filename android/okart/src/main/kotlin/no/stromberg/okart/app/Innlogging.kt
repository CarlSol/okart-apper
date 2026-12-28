package no.stromberg.okart.app

import org.json.JSONException
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest
import java.util.Base64

/**
 * Innlogging med Google og Microsoft. De slipper ikke inn i en nettvisning, så den skjer i telefonens nettleser, og svaret kommer tilbake på appens egen adresse med en engangskode.
 * En annen app kan ta den samme adressen. Derfor er koden verdiløs uten hemmeligheten som ble laget her, og et svar ingen har bedt om, blir oversett. Ren Kotlin uten Android.
 * Hemmeligheten ligger i en av appens egne filer, for Android kan stoppe appen mens nettleseren er åpen. Hverken den, koden eller økten skrives i loggen.
 */
class Innlogging(private val fil: File, private val id: String, private val naa: () -> Long, private val tilfeldig: (Int) -> ByteArray) {
    sealed interface Svar {
        val til: String

        /** Koden kan byttes mot en økt, én gang. */
        class Kode(val kode: String, val hemmelighet: String, override val til: String) : Svar
        class Feil(val ord: String, override val til: String) : Svar
    }

    /** Begynner på nytt, og gir adressen som skal åpnes i nettleseren. */
    @Synchronized
    @Throws(Nei::class)
    fun start(hvem: String, til: String): String {
        if (hvem !in HVEM || !erTil(til)) throw Nei("ugyldig")
        val hemmelighet = b64(tilfeldig(32))
        glem()
        try {
            fil.writeText(JSONObject().put("hemmelighet", hemmelighet).put("til", til).put("tid", naa()).toString())
        } catch (e: IOException) {
            throw Nei("fullt")
        }
        val avtrykk = b64(MessageDigest.getInstance("SHA-256").digest(hemmelighet.toByteArray(Charsets.US_ASCII)))
        return "/inn/$hvem?id=$id&app=$avtrykk&til=${kodet(til)}"
    }

    /** Leser adressen nettleseren åpnet appen med. null når den ikke er et svar på noe appen selv har begynt på. Det samme svaret virker aldri to ganger. */
    @Synchronized
    fun svar(adresse: String): Svar? {
        val m = FORM.matchEntire(adresse) ?: return null
        if (m.groupValues[1] != id) return null
        val (_, _, kode, ord) = m.groupValues
        if (kode.isEmpty() && ord !in ORD) return null
        val (hemmelighet, til) = ventende() ?: return null
        glem()
        return if (kode.isNotEmpty()) Svar.Kode(kode, hemmelighet, til) else Svar.Feil(ord, til)
    }

    fun glem() {
        fil.delete()
    }

    /** Er det gått for lang tid, glemmes hemmeligheten. */
    @Synchronized
    fun rydd() {
        ventende()
    }

    private fun ventende(): Pair<String, String>? = try {
        if (!fil.exists()) null else JSONObject(fil.readText()).let { o -> if (naa() - o.getLong("tid") in 0..LENGST) o.getString("hemmelighet") to o.getString("til") else null }.also { if (it == null) glem() }
    } catch (e: IOException) {
        null
    } catch (e: JSONException) {
        glem()
        null
    }

    companion object {
        const val LENGST = 11 * 60_000L // tjeneren gir opp etter ti minutter
        private val HVEM = listOf("google", "microsoft")
        private val ORD = listOf("avbrutt", "gammel", "feil", "uten-epost", "epost", "stengt", "ukjent")
        private val FORM = Regex("([a-z][a-z.]{1,60}):/inn\\?(?:kode=([A-Za-z0-9_-]{43})|feil=([a-z-]{1,20}))")
        private val TIL = Regex("/(?![/\\\\])[^\\s\\\\]{0,600}")

        /** Stedet på siden vår som åpnes etterpå. Aldri et annet sted. */
        fun erTil(til: String): Boolean = TIL.matches(til) && til.none { it < ' ' }

        fun kodet(t: String): String = URLEncoder.encode(t, "UTF-8").replace("+", "%20")

        /** Siden som sier hva som gikk galt. */
        fun feilside(ord: String, til: String) = "/inn?feil=$ord&til=${kodet(til)}"

        private fun b64(b: ByteArray) = Base64.getUrlEncoder().withoutPadding().encodeToString(b)
    }
}

/** Bytter koden mot en økt. Gjøres av appen selv, og aldri av siden, så hemmeligheten ikke kommer dit. */
object Innbytte {
    /** kapsel er linja nettvisningen skal ha, eller null når det gikk galt. til er siden som skal åpnes. */
    class Ut(val til: String, val kapsel: String?)

    private const val VENT = 15_000
    private const val STORST = 20_000
    private val KAPSEL = Regex("(okart|okartny)=[^;\\s]{1,4000};.*")

    fun gjor(rot: String, vaar: String, id: String, k: Innlogging.Svar.Kode): Ut {
        val feil = { ord: String -> Ut(Innlogging.feilside(ord, k.til), null) }
        return try {
            val c = URL("$rot/inn/app").openConnection() as HttpURLConnection
            try {
                c.connectTimeout = VENT
                c.readTimeout = VENT
                c.instanceFollowRedirects = false
                c.useCaches = false
                c.requestMethod = "POST"
                c.doOutput = true
                c.setRequestProperty("Origin", vaar)
                c.setRequestProperty("Content-Type", "application/json")
                val inn = JSONObject().put("id", id).put("kode", k.kode).put("hemmelighet", k.hemmelighet).toString().toByteArray()
                c.setFixedLengthStreamingMode(inn.size)
                c.outputStream.use { it.write(inn) }
                when (c.responseCode) {
                    200 -> les(c, feil)
                    403 -> feil("stengt")
                    else -> feil("feil")
                }
            } finally {
                c.disconnect()
            }
        } catch (e: IOException) {
            feil("feil") // koden kan være brukt, så den prøves aldri igjen
        } catch (e: JSONException) {
            feil("feil")
        } catch (e: RuntimeException) {
            feil("feil") // noen utgaver av Android kaster andre feil når nettet blir borte
        }
    }

    private fun les(c: HttpURLConnection, feil: (String) -> Ut): Ut {
        val kapsler = c.headerFields.filterKeys { "Set-Cookie".equals(it, ignoreCase = true) }.values.flatten()
        val ut = ByteArrayOutputStream()
        c.inputStream.use { fra ->
            val b = ByteArray(4096)
            while (ut.size() < STORST) {
                val n = fra.read(b)
                if (n < 0) break
                ut.write(b, 0, n)
            }
        }
        val til = JSONObject(ut.toString("UTF-8")).getString("til")
        val kapsel = kapsler.singleOrNull()?.takeIf { KAPSEL.matches(it) && it.contains("; Secure", ignoreCase = true) && it.contains("; HttpOnly", ignoreCase = true) }
        return if (kapsel == null || !Innlogging.erTil(til)) feil("feil") else Ut(til, kapsel)
    }
}

package no.stromberg.okart.app

import android.os.Handler
import android.os.Looper
import android.os.Messenger
import org.json.JSONException
import org.json.JSONObject
import java.util.concurrent.Executors

/** Det skjermen gjør for siden. Kalles på tråden til skjermen. */
interface Skjermen {
    val telefon: Telefon

    /** Er appen på skjermen nå? */
    val synes: Boolean

    /** En ny side har sagt hei. Det den forrige ba om, gjelder ikke lenger. */
    fun nySide()
    fun posisjon(): String
    fun bePosisjon(svar: (String) -> Unit)
    fun folgPosisjon(paa: Boolean)
    fun varsler(): String
    fun beVarsler(svar: (String) -> Unit)
    fun apneInnstillinger(hva: String)
    fun lagre(navn: String, type: String, tekst: String)
    fun apneUt(url: String)

    /** Begynner innloggingen med Google eller Microsoft i nettleseren. */
    fun loggInn(hvem: String, til: String)
}

/** Så lenge varslene om poster skal være stille. Et helt tall fra 0 til 15000. */
@Throws(Nei::class)
internal fun stilleMs(d: JSONObject): Long = d.opt("ms").let { if (it is Int || it is Long) (it as Number).toLong() else -1L }.takeIf { it in 0..STILLE_LENGST } ?: throw Nei("ugyldig")

internal const val STILLE_LENGST = 15_000L

/**
 * Broen: tar imot meldingene fra siden og svarer, slik avtalen i felles/bro/bro.md sier.
 * Hvem som får bruke den, avgjøres i Skall, før noe kommer hit.
 */
class Bro(private val skall: Skall, private val skjerm: Skjermen, private val fraLopet: Messenger) {
    private val hoved = Handler(Looper.getMainLooper())
    private val ko = Executors.newSingleThreadExecutor() // én om gangen, så svarene kommer i riktig rekkefølge
    private val egen = Executors.newSingleThreadExecutor() // til det som venter på nettet, så det ikke holder igjen resten
    private val signal = Signal(skall)

    /** Tar en melding fra siden. svar kjøres på tråden til skjermen. */
    fun ta(tekst: String, svar: (String) -> Unit) {
        val m = try { JSONObject(tekst) } catch (e: JSONException) { return }
        val id = m.opt("id") as? Number ?: return
        val hva = m.opt("hva") as? String ?: return
        if (m.optInt("v") != 1) return
        val data = m.optJSONObject("data") ?: JSONObject()
        val ferdig = { o: JSONObject -> hoved.post { svar(o.put("v", 1).put("id", id).toString()) } }
        val ja = { d: Any? -> ferdig(JSONObject().put("ok", true).put("data", d ?: JSONObject.NULL)) }
        // Løperen må svare telefonen først. Det skal ikke holde igjen resten
        if (hva == "posisjon.be") return skjerm.bePosisjon { ja(it) }
        if (hva == "varsler.be") return skjerm.beVarsler { ja(it) }
        (if (hva == "trygg.bli") egen else ko).execute {
            try {
                ja(gjor(hva, data))
            } catch (e: Nei) {
                ferdig(JSONObject().put("ok", false).put("feil", e.feil))
            } catch (e: JSONException) {
                ferdig(JSONObject().put("ok", false).put("feil", "ugyldig"))
            }
        }
    }

    /** Skjermen kan være lukket mens et svar var på vei. Da er det ingen å svare. */
    private fun iKo(f: () -> Unit) {
        if (!ko.isShutdown) ko.execute(f)
    }

    /** Hvordan det står med Trygg trening, eller null når telefonen ikke er med. Svaret kommer på tråden til skjermen. */
    fun trygg(hva: String = "trygg.tilstand", svar: (JSONObject?) -> Unit) = iKo {
        val t = if (TryggLager.noe(skall.filesDir)) try { TryggDor.spor(skall, hva, JSONObject(), fraLopet, skjerm.synes) as? JSONObject } catch (e: Nei) { null } else null
        hoved.post { if (!ko.isShutdown) svar(t?.takeIf { it.optString("hva") != "kode" }) }
    }

    /** Siden som skal åpnes først. Er telefonen med på Trygg trening, er det skjermen med hjelpeknappen. Svaret kommer på tråden til skjermen. */
    fun sti(svar: (String?) -> Unit) = trygg { t -> if (t != null) svar(TRYGG) else turen { s -> if (s != null) svar(s) else lopet(svar) } }

    /** Turen med «Samle inn» som går, eller som telefonen stoppet. */
    fun turen(svar: (String?) -> Unit) = iKo {
        val s = try { LopDor.spor(skall, LoggDor.STI, JSONObject(), fraLopet, LoggDor.DOR) as? String } catch (e: Nei) { null }
        hoved.post { if (!ko.isShutdown) svar(s) }
    }

    /** Løpet som går, eller resultatet av det siste. */
    fun lopet(svar: (String?) -> Unit) = iKo {
        val s = try { LopDor.spor(skall, LopDor.STI, JSONObject(), fraLopet) as? String } catch (e: Nei) { null }
        hoved.post { if (!ko.isShutdown) svar(s) }
    }

    /** Løperen har trykket eller åpnet appen. Da er varselet sett. */
    fun stille() = iKo { try { LopDor.spor(skall, LopDor.STILLE, JSONObject(), fraLopet) } catch (e: Nei) { return@iKo } }

    /** Hjelpeknappen på appens egen skjerm går foran varslene fra løpet i så mange ms. */
    fun hjelp(ms: Long) = iKo { try { rolig(ms, hev = true) } catch (e: Nei) { return@iKo } }

    private fun rolig(ms: Long, hev: Boolean) = LopDor.spor(skall, LopDor.HJELP, JSONObject().put("ms", ms).put("hev", hev), fraLopet)

    private fun gjor(hva: String, d: JSONObject): Any? = when (hva) {
        "app.hei" -> {
            hoved.post { skjerm.nySide() }
            JSONObject().put("app", "android").put("utgave", BuildConfig.VERSION_NAME).put("bro", 1).put("kan", KAN.fold(JSONObject()) { o, navn -> o.put(navn, 1) })
        }
        "posisjon.start", "posisjon.stopp" -> {
            hoved.post { skjerm.folgPosisjon(hva == "posisjon.start") }
            null
        }
        "lop.klar" -> JSONObject().put("posisjon", skjerm.posisjon()).put("varsler", skjerm.varsler()).put("volum", signal.volum).put("sparing", skjerm.telefon.sparing())
        "lyd.prov" -> {
            val navn = d.getString("hva")
            if (navn !in LYDER) throw Nei("ugyldig")
            LopDor.spor(skall, hva, d, fraLopet)
        }
        "innstillinger.apne" -> {
            val navn = d.getString("hva")
            if (navn !in listOf("posisjon", "varsler", "strom", "lyd")) throw Nei("ugyldig")
            hoved.post { skjerm.apneInnstillinger(navn) }
            null
        }
        "fil.lagre" -> {
            val navn = filnavn(d.getString("navn")) ?: throw Nei("ugyldig")
            val type = d.getString("type")
            if (!TYPE.matches(type)) throw Nei("ugyldig")
            val tekst = d.getString("data")
            hoved.post { skjerm.lagre(navn, type, tekst) }
            null
        }
        "lenke.ut" -> {
            val url = d.getString("url")
            if (!url.startsWith("https://")) throw Nei("ugyldig")
            hoved.post { skjerm.apneUt(url) }
            null
        }
        "logg.start", "logg.tilstand", "logg.punkter", "logg.merk", "logg.stopp", "logg.slett" -> LopDor.spor(skall, hva, d, fraLopet, LoggDor.DOR)
        "inn.start" -> {
            if ("inn" !in KAN) throw Nei("ukjent")
            skjerm.loggInn(d.getString("hvem"), d.getString("til"))
            null
        }
        "trygg.stille" -> rolig(stilleMs(d), hev = false) // hjelpeknappen på en side. Den piper selv
        "trygg.bli", "trygg.tilstand", "trygg.hjelp", "trygg.lukk" -> TryggDor.spor(skall, hva, d, fraLopet, skjerm.synes)
        else -> if (hva.startsWith("lop.")) LopDor.spor(skall, hva, d, fraLopet) else if (hva.startsWith("vakt.")) Vakten.spor(skall, hva, d, fraLopet) else throw Nei("ukjent")
    }

    fun lukk() {
        ko.shutdown()
        egen.shutdown()
    }

    companion object {
        /** Det første i kallene appen kan. «regler» er utgaven av reglene for når en post er tatt. */
        val KAN = listOfNotNull("lop", "regler", "posisjon", "varsler", "lyd", "innstillinger", "fil", "lenke", "trygg", "logg", if (BuildConfig.PROVE) "inn" else null) + Vakten.KAN // «inn» venter i den ekte appen til svaret kan komme på en https-adresse bare vår app får
        val LYDER = listOf("start", "post", "mål", "feil")
        private val TYPE = Regex("[a-z]+/[a-z0-9.+-]{1,60}")
    }
}

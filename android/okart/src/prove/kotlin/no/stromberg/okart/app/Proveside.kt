package no.stromberg.okart.app

import android.content.Context
import android.net.ConnectivityManager
import android.os.Handler
import android.os.Looper
import android.os.Messenger
import android.util.Log
import android.webkit.WebResourceResponse
import org.json.JSONObject
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/**
 * Sidene i felles/bro/prove ligger i prøveutgaven, og appen svarer selv på adressene deres. Slik er adressen den samme som ellers, og låsen på broen trenger ikke noe unntak.
 * Uten nett svarer den ikke. Da må siden komme fra lageret i nettvisningen, akkurat som den ekte.
 */
object Proveside {
    private const val PROVELOYPA = "/vis?prove"
    private const val AVSPILLING = "/ruter?prove" // «Spill av» etter prøveløypa. Den ekte siden trenger innlogging og et kart
    private val SIDE = Regex("/[a-z-]*")
    private val TYPER = mapOf("html" to "text/html", "js" to "text/javascript", "css" to "text/css", "json" to "application/json")

    /** Siden som hører til ikonet løperen trykket på. */
    fun start(ikon: String?): String? = if (ikon?.endsWith(".Proveloype") == true) "$VAAR$PROVELOYPA=1" else null

    /** Tjeneren Trygg trening sender til. Prøvene i emulator legger adressen til en liksom-tjener i en fil bare appen selv og emulatoren kan skrive i. */
    fun tjener(ctx: Context): String = File(ctx.filesDir, "prove-tjener").let { if (it.exists()) it.readText().trim() else VAAR }

    /** En emulator har ingen hodetelefoner. Prøvene legger en fil her for å late som. */
    fun hodetelefoner(ctx: Context): Boolean = File(ctx.filesDir, "prove-hodetelefoner").exists()

    /** Et varsel om en post tre sekunder etter at noen begynte å holde hjelpeknappen, når prøvene ber om det. */
    fun underveis(ctx: Context) {
        if (!File(ctx.filesDir, "prove-post").exists()) return
        val ingen = Messenger(Handler(Looper.getMainLooper()))
        thread {
            Thread.sleep(3000)
            val svar = try { LopDor.spor(ctx, LopDor.PROV, JSONObject().put("hva", "post"), ingen).toString() } catch (e: Nei) { e.feil }
            Log.i("okart", "prove post $svar")
        }
    }

    /** Når skjermen skal stå stille etter at noen har trykket på hjelpeknappen, og hvor lenge, i ms. Som på en treg telefon. */
    fun travel(ctx: Context): Pair<Long, Long>? = File(ctx.filesDir, "prove-travel").let { f -> if (f.exists()) f.readText().trim().split(' ').map { it.toLong() }.let { it[0] to it[1] } else null }

    /** Svarer på adressene til et ekte kart som om løperen var innlogget. Emulatoren har ingen konto, og uten den sender tjeneren alle til innloggingen. */
    private fun innlogget(ctx: Context, sti: String): String? = mapOf("/vis" to "bro/prove/lop.html", "/ruter" to "bro/prove/ruter.html")[sti]?.takeIf { File(ctx.filesDir, "prove-innlogget").exists() }

    /** Svarer med en etterlignet side på de vanlige adressene våre når prøvene ber om det. Trygg trening er ikke med: der prøves det som skjer når siden ikke er der. */
    private fun etterlignet(ctx: Context, sti: String): String? = "bro/prove/side.html".takeIf { SIDE.matches(sti) && File(ctx.filesDir, "prove-side").exists() }

    fun svar(ctx: Context, url: String): WebResourceResponse? {
        if (!erVaar(url)) return null
        val sti = sti(url)
        val fil = if (url == "$VAAR$PROVELOYPA=samle") "bro/prove/samle.html" else if (url.startsWith(VAAR + PROVELOYPA)) "bro/prove/lop.html" else if (url.startsWith(VAAR + AVSPILLING)) "bro/prove/ruter.html" else innlogget(ctx, sti) ?: if (sti.startsWith("/bro/") && ".." !in sti) sti.drop(1).let { if (it.endsWith("/")) "${it}index.html" else it } else etterlignet(ctx, sti) ?: return null
        val type = TYPER[fil.substringAfterLast('.')] ?: return null
        if (ctx.getSystemService(ConnectivityManager::class.java).activeNetwork == null) return null
        return try {
            WebResourceResponse(type, "utf-8", 200, "OK", mapOf("Cache-Control" to "no-cache", "Service-Worker-Allowed" to "/"), ctx.assets.open(fil))
        } catch (e: IOException) {
            null
        }
    }
}

package no.stromberg.okart.app

import android.content.Context
import android.net.ConnectivityManager
import android.webkit.WebResourceResponse
import java.io.File
import java.io.IOException

/**
 * Sidene i felles/bro/prove ligger i prøveutgaven, og appen svarer selv på adressene deres. Slik er adressen den samme som ellers, og låsen på broen trenger ikke noe unntak.
 * Uten nett svarer den ikke. Da må siden komme fra lageret i nettvisningen, akkurat som den ekte.
 */
object Proveside {
    private const val PROVELOYPA = "/vis?prove"
    private val TYPER = mapOf("html" to "text/html", "js" to "text/javascript", "css" to "text/css", "json" to "application/json")

    /** Siden som hører til ikonet løperen trykket på. */
    fun start(ikon: String?): String? = if (ikon?.endsWith(".Proveloype") == true) "$VAAR$PROVELOYPA=1" else null

    /** Tjeneren Trygg trening sender til. Prøvene i emulator legger adressen til en liksom-tjener i en fil bare appen selv og emulatoren kan skrive i. */
    fun tjener(ctx: Context): String = File(ctx.filesDir, "prove-tjener").let { if (it.exists()) it.readText().trim() else VAAR }

    /** En emulator har ingen hodetelefoner. Prøvene legger en fil her for å late som. */
    fun hodetelefoner(ctx: Context): Boolean = File(ctx.filesDir, "prove-hodetelefoner").exists()

    /** Når skjermen skal stå stille etter at noen har trykket på hjelpeknappen, og hvor lenge, i ms. Som på en treg telefon. */
    fun travel(ctx: Context): Pair<Long, Long>? = File(ctx.filesDir, "prove-travel").let { f -> if (f.exists()) f.readText().trim().split(' ').map { it.toLong() }.let { it[0] to it[1] } else null }

    fun svar(ctx: Context, url: String): WebResourceResponse? {
        if (!erVaar(url)) return null
        val sti = sti(url)
        val fil = if (url.startsWith(VAAR + PROVELOYPA)) "bro/prove/lop.html" else if (sti.startsWith("/bro/") && ".." !in sti) sti.drop(1).let { if (it.endsWith("/")) "${it}index.html" else it } else return null
        val type = TYPER[fil.substringAfterLast('.')] ?: return null
        if (ctx.getSystemService(ConnectivityManager::class.java).activeNetwork == null) return null
        return try {
            WebResourceResponse(type, "utf-8", 200, "OK", mapOf("Cache-Control" to "no-cache", "Service-Worker-Allowed" to "/"), ctx.assets.open(fil))
        } catch (e: IOException) {
            null
        }
    }
}

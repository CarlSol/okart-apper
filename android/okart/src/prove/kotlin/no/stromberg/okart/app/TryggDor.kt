package no.stromberg.okart.app

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import android.os.DeadObjectException
import android.os.Messenger
import android.os.RemoteException
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/** Døra fra skjermen til Trygg trening, som går i en annen prosess. Bare appen selv kan bruke den. */
class TryggDor : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        val motor = TryggMotor.hent(checkNotNull(context))
        val svar = CompletableFuture<JSONObject>()
        motor.haand.post {
            try {
                @Suppress("DEPRECATION")
                extras?.getParcelable<Messenger>(SKJERM)?.let { motor.skjerm = it }
                gjor(motor, method, JSONObject(arg ?: "{}"), svar)
                if (extras?.getBoolean(SYNES) == true) motor.gjenoppta()
            } catch (e: Exception) {
                svar.completeExceptionally(e)
            }
        }
        val ut = Bundle()
        try {
            ut.putString(TEKST, svar.get(VENT, TimeUnit.SECONDS).toString())
        } catch (e: ExecutionException) {
            ut.putString(FEIL, (e.cause as? Nei)?.feil ?: "ukjent")
        } catch (e: TimeoutException) {
            ut.putString(FEIL, "ukjent")
        }
        return ut
    }

    private fun gjor(motor: TryggMotor, hva: String, d: JSONObject, svar: CompletableFuture<JSONObject>) {
        val trygg = motor.trygg
        when (hva) {
            "trygg.bli" -> {
                trygg.bli(d.optString("kode")) { feil -> if (feil == null) svar.complete(trygg.tilstand()) else svar.completeExceptionally(Nei(feil)) }
                if (trygg.iGang) motor.begynn()
                return
            }
            "trygg.hjelp" -> trygg.hjelp()
            "trygg.lukk" -> trygg.lukk()
            "trygg.tilstand" -> Unit
            else -> throw Nei("ukjent")
        }
        svar.complete(trygg.tilstand())
    }

    override fun query(uri: Uri, a: Array<out String>?, b: String?, c: Array<out String>?, d: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, a: String?, b: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, a: String?, b: Array<out String>?): Int = 0

    companion object {
        private const val SKJERM = "skjerm"
        private const val SYNES = "synes"
        private const val FEIL = "feil"
        private const val TEKST = "tekst"
        private const val VENT = 12L // sekunder. Et svar fra tjeneren får åtte

        /** Spør Trygg trening om noe. Kan ta litt tid, så det må ikke gjøres på tråden til skjermen. synes: appen er på skjermen, og en tjeneste som er stoppet, kan startes igjen. */
        @Throws(Nei::class)
        fun spor(ctx: Context, hva: String, data: JSONObject, skjerm: Messenger, synes: Boolean): Any? {
            val inn = Bundle().apply { putParcelable(SKJERM, skjerm); putBoolean(SYNES, synes) }
            for (forsok in 1..2) {
                try {
                    // Løs kobling: stopper prosessen, skal ikke skjermen stoppe med den
                    val svar = ctx.contentResolver.acquireUnstableContentProviderClient("${ctx.packageName}.trygg")?.use { it.call(hva, data.toString(), inn) } ?: throw Nei("ukjent")
                    svar.getString(FEIL)?.let { throw Nei(it) }
                    return JSONArray("[${svar.getString(TEKST)}]").get(0)
                } catch (e: DeadObjectException) {
                    continue // den starter igjen når vi spør en gang til
                } catch (e: RemoteException) {
                    break
                }
            }
            throw Nei("ukjent")
        }
    }
}

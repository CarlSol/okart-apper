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

/** Vakten til en trener, sett fra siden. Den går i en annen prosess, og finnes bare i prøveutgaven. */
object Vakten {
    val KAN = listOf("vakt")

    @Throws(Nei::class)
    fun spor(ctx: Context, hva: String, d: JSONObject, skjerm: Messenger): Any? {
        val inn = Bundle().apply { putParcelable(VaktDor.SKJERM, skjerm) }
        for (forsok in 1..2) {
            try {
                // Løs kobling: stopper prosessen, skal ikke skjermen stoppe med den
                val svar = ctx.contentResolver.acquireUnstableContentProviderClient("${ctx.packageName}.vakt")?.use { it.call(hva, d.toString(), inn) } ?: throw Nei("ukjent")
                svar.getString(VaktDor.FEIL)?.let { throw Nei(it) }
                return JSONArray("[${svar.getString(VaktDor.TEKST)}]").get(0)
            } catch (e: DeadObjectException) {
                continue // den starter igjen når vi spør en gang til
            } catch (e: RemoteException) {
                break
            }
        }
        throw Nei("ukjent")
    }
}

/** Døra fra skjermen til vakten. Bare appen selv kan bruke den. */
class VaktDor : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        val motor = VaktMotor.hent(checkNotNull(context))
        val svar = CompletableFuture<JSONObject>()
        motor.haand.post {
            try {
                @Suppress("DEPRECATION")
                extras?.getParcelable<Messenger>(SKJERM)?.let { motor.skjerm = it }
                val d = JSONObject(arg ?: "{}")
                when (method) {
                    "vakt.start" -> motor.start(d.getString("billett"), d.get("id").toString(), d.optBoolean("navn"), d.getString("adresse"))
                    "vakt.prov" -> motor.prov()
                    "vakt.stopp" -> motor.stopp()
                    "vakt.tilstand" -> Unit
                    else -> throw Nei("ukjent")
                }
                svar.complete(motor.vakt.tilstand())
            } catch (e: Exception) {
                svar.completeExceptionally(e)
            }
        }
        val ut = Bundle()
        try {
            ut.putString(TEKST, svar.get(5, TimeUnit.SECONDS).toString())
        } catch (e: ExecutionException) {
            ut.putString(FEIL, (e.cause as? Nei)?.feil ?: "ugyldig")
        } catch (e: TimeoutException) {
            ut.putString(FEIL, "ukjent")
        }
        return ut
    }

    override fun query(uri: Uri, a: Array<out String>?, b: String?, c: Array<out String>?, d: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, a: String?, b: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, a: String?, b: Array<out String>?): Int = 0

    companion object {
        const val SKJERM = "skjerm"
        const val FEIL = "feil"
        const val TEKST = "tekst"
    }
}

package no.stromberg.okart.app

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import android.os.Messenger
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/** Døra fra skjermen til turen, som går i en annen prosess. Bare appen selv kan bruke den. Spørsmålene kommer gjennom LopDor.spor. */
class LoggDor : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        val ctx = checkNotNull(context)
        val motor = LoggMotor.hent(ctx)
        val ut = Bundle()
        val tekst = LopDor.hent(ctx, extras) ?: "{}"
        @Suppress("DEPRECATION")
        val skjerm = extras?.getParcelable<Messenger>(LopDor.SKJERM)
        val gjor = FutureTask {
            if (skjerm != null) motor.skjerm = skjerm
            if (method == STI) (motor.turer.aktiv ?: motor.turer.avbrutt())?.sti else motor.turer.kall(method, JSONObject(tekst))
        }
        motor.haand.post(gjor)
        try {
            LopDor.legg(ctx, ut, JSONArray().put(gjor.get(LopDor.VENT, TimeUnit.SECONDS) ?: JSONObject.NULL).toString())
        } catch (e: ExecutionException) {
            ut.putString(LopDor.FEIL, (e.cause as? Nei)?.feil ?: if (e.cause is JSONException) "ugyldig" else throw e)
        } catch (e: TimeoutException) {
            ut.putString(LopDor.FEIL, "ukjent")
        }
        return ut
    }

    override fun query(uri: Uri, a: Array<out String>?, b: String?, c: Array<out String>?, d: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, a: String?, b: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, a: String?, b: Array<out String>?): Int = 0

    companion object {
        const val STI = "sti"
        const val DOR = "logg"
    }
}

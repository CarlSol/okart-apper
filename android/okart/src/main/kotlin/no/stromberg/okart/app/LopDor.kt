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
import org.json.JSONTokener
import java.io.File
import java.util.UUID
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/** Døra fra skjermen til løpet, som går i en annen prosess. Bare appen selv kan bruke den. */
class LopDor : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        val ctx = checkNotNull(context)
        val motor = Motor.hent(ctx)
        val ut = Bundle()
        @Suppress("DEPRECATION")
        val skjerm = extras?.getParcelable<Messenger>(SKJERM)
        if (method == PROV) { // svaret kommer når lyden har begynt, og skal ikke holde igjen løpet
            val hort = CompletableFuture<Boolean>()
            motor.haand.post { if (skjerm != null) motor.skjerm = skjerm }
            motor.prov(JSONObject(hent(ctx, extras) ?: "{}").getString("hva"), enRunde = true) { hort.complete(it) }
            legg(ctx, ut, JSONArray().put(JSONObject().put("hort", try { hort.get(VENT, TimeUnit.SECONDS) } catch (e: TimeoutException) { false })).toString())
            return ut
        }
        if (method == HJELP) {
            val d = JSONObject(hent(ctx, extras) ?: "{}")
            motor.hjelp(d.getLong("ms"), d.getBoolean("hev"))
            legg(ctx, ut, "[null]")
            return ut
        }
        if (method == STILLE) {
            motor.stille("trykk")
            legg(ctx, ut, "[null]")
            return ut
        }
        val gjor = FutureTask {
            if (skjerm != null) motor.skjerm = skjerm
            if (method == STI) motor.lopene.sti() else motor.lopene.kall(method, JSONObject(hent(ctx, extras) ?: "{}"))
        }
        motor.haand.post(gjor)
        try {
            legg(ctx, ut, JSONArray().put(gjor.get(VENT, TimeUnit.SECONDS) ?: JSONObject.NULL).toString())
        } catch (e: ExecutionException) {
            ut.putString(FEIL, (e.cause as? Nei)?.feil ?: throw e)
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
        const val STI = "sti"
        const val PROV = "lyd.prov"
        const val STILLE = "lyd.stille"
        const val HJELP = "trygg.stille"
        internal const val SKJERM = "skjerm"
        internal const val FEIL = "feil"
        private const val TEKST = "tekst"
        private const val FIL = "fil"
        internal const val VENT = 4L // sekunder. Siden gir opp etter fem
        private const val STOR = 100_000 // tegn. Android tar ikke mer enn 1 MB mellom to prosesser, og 20 løp med løyper kan bli mer

        /** Spør løpet om noe, eller det som er bak en annen dør i appen. Kan ta litt tid, så det må ikke gjøres på tråden til skjermen. */
        @Throws(Nei::class)
        fun spor(ctx: Context, hva: String, data: JSONObject, skjerm: Messenger, dor: String = "lop"): Any? {
            val inn = Bundle().apply { putParcelable(SKJERM, skjerm) }
            for (forsok in 1..2) {
                legg(ctx, inn, data.toString())
                try {
                    // Løs kobling: stopper prosessen til løpet, skal ikke skjermen stoppe med den
                    val svar = ctx.contentResolver.acquireUnstableContentProviderClient("${ctx.packageName}.$dor")?.use { it.call(hva, null, inn) } ?: throw Nei("ukjent")
                    svar.getString(FEIL)?.let { throw Nei(it) }
                    return JSONArray(JSONTokener(hent(ctx, svar))).get(0).takeIf { it != JSONObject.NULL }
                } catch (e: DeadObjectException) {
                    continue // den starter igjen når vi spør en gang til
                } catch (e: RemoteException) {
                    break
                }
            }
            throw Nei("ukjent")
        }

        private fun mappe(ctx: Context) = File(ctx.cacheDir, "bro").apply { mkdirs() }

        internal fun legg(ctx: Context, b: Bundle, tekst: String) {
            if (tekst.length <= STOR) {
                b.putString(TEKST, tekst)
            } else {
                val navn = UUID.randomUUID().toString()
                File(mappe(ctx), navn).writeText(tekst)
                b.putString(FIL, navn)
            }
        }

        internal fun hent(ctx: Context, b: Bundle?): String? {
            val navn = b?.getString(FIL) ?: return b?.getString(TEKST)
            val fil = File(mappe(ctx), navn)
            return fil.readText().also { fil.delete() }
        }
    }
}

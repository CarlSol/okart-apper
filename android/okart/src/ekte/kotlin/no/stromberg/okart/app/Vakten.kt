package no.stromberg.okart.app

import android.content.Context
import android.os.Messenger
import org.json.JSONObject

/** Vakten til en trener finnes bare i prøveutgaven. */
object Vakten {
    val KAN = emptyList<String>()

    @Suppress("UNUSED_PARAMETER")
    @Throws(Nei::class)
    fun spor(ctx: Context, hva: String, d: JSONObject, skjerm: Messenger): Any? = throw Nei("ukjent")
}

package no.stromberg.okart.app

import android.annotation.SuppressLint
import android.content.Context
import android.os.Messenger
import android.view.View
import org.json.JSONObject
import java.io.File

// Trygg trening er ikke med i utgaven til Google Play. Koden, tillatelsen og tjenesten ligger i src/prove.
// Skall og Bro er de samme i begge utgavene, så her er det de bruker. Telefonen er aldri med, og ingenting sendes.

object TryggLager {
    @Suppress("UNUSED_PARAMETER")
    fun noe(filer: File): Boolean = false
}

object TryggDor {
    @Suppress("UNUSED_PARAMETER")
    @Throws(Nei::class)
    fun spor(ctx: Context, hva: String, data: JSONObject, skjerm: Messenger, synes: Boolean): Any? = throw Nei("ukjent")
}

object TryggMotor {
    /** Nummeret til varselet i prøveutgaven. Det er aldri vist her. */
    const val BESKJED = 4
}

/** Vises aldri: den kommer bare når telefonen er med på Trygg trening. */
@SuppressLint("ViewConstructor")
@Suppress("UNUSED_PARAMETER")
class Tryggskjerm(ctx: Context, ord: Ord, foran: (Boolean) -> Unit, hjelp: () -> Unit, ring: (String) -> Unit) : View(ctx) {
    val holder: Boolean get() = false

    fun vis(t: JSONObject) = Unit
}

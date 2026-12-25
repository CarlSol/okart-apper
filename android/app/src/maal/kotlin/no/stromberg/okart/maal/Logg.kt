package no.stromberg.okart.maal

import android.content.Context
import android.os.SystemClock
import java.io.File
import java.io.FileOutputStream

/**
 * Alt måleappen skriver ned, i appens egen mappe på telefonen. Stedet skrives aldri ned.
 * Tjenesten og nettsiden går i hver sin prosess, og har derfor hver sin fil.
 */
class Filer(ctx: Context) {
    private val mappe = ctx.filesDir
    val tjeneste = File(mappe, "tjeneste.txt")
    val side = File(mappe, "side.txt")
    val tilstand = File(mappe, "tilstand.txt")
    val svar = File(mappe, "svar.txt")

    fun slett() = listOf(tjeneste, side, tilstand, svar).forEach { it.delete() }
}

/** Skriver én linje om gangen: telefonens klokke, hva som skjedde, og tallene til. Linjen er lagret med det samme, så den overlever at appen blir stoppet. */
class Logg(fil: File) {
    private val ut = FileOutputStream(fil, true)

    fun skriv(hva: String, vararg felt: Any) = skrivTil(SystemClock.elapsedRealtime(), hva, *felt)

    @Synchronized
    fun skrivTil(ms: Long, hva: String, vararg felt: Any) {
        ut.write((listOf<Any>(ms, hva) + felt).joinToString(" ", postfix = "\n").toByteArray())
    }
}

/** Hvor langt målingen er kommet. Tjenesten skriver den hvert sekund, og skjermen leser den. */
class Tilstand(val fase: String, val fra: Long, val planlagt: Long, val puls: Long, val punkter: Int, val feil: Float, val startet: Long) {

    fun skriv(fil: File) {
        val ny = File(fil.path + ".ny")
        ny.writeText("$fase $fra $planlagt $puls $punkter $feil $startet")
        ny.renameTo(fil) // hele filen byttes på én gang, så skjermen aldri leser en halv
    }

    companion object {
        const val LETER = "leter"
        const val GAAR = "gaar"
        const val FERDIG = "ferdig"
        const val BRUKER = "bruker"
        const val FANT_IKKE = "fantIkke"
        const val TELEFONEN = "telefonen"

        fun les(fil: File): Tilstand? {
            val d = try { fil.readText().trim().split(' ') } catch (e: java.io.IOException) { return null }
            if (d.size < 7) return null
            return Tilstand(d[0], d[1].toLongOrNull() ?: 0, d[2].toLongOrNull() ?: 0, d[3].toLongOrNull() ?: 0, d[4].toIntOrNull() ?: 0, d[5].toFloatOrNull() ?: 0f, d[6].toLongOrNull() ?: 0)
        }
    }
}

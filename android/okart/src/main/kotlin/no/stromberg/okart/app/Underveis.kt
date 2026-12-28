package no.stromberg.okart.app

import android.app.NotificationChannel
import android.app.NotificationManager

/** Kanalen med tiden og neste post mens løpet går. */
internal const val LOPSKANAL = "lop_synlig"

/**
 * Kanalen til varselet som står mens løpet eller turen går. Det skal synes på låst skjerm, men aldri lage lyd eller riste.
 * Med lav viktighet regner Android det som stille, og kan skjule det på låst skjerm. En kanal som finnes, kan ikke få høyere viktighet, så dette er en ny, og [gammel] tas bort.
 */
internal fun NotificationManager.underveiskanal(id: String, gammel: String, navn: String, om: String) {
    createNotificationChannel(
        NotificationChannel(id, navn, NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = om
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        },
    )
    try { deleteNotificationChannel(gammel) } catch (_: SecurityException) { } // Android nekter mens et varsel i den står oppe. Da går det neste gang
}

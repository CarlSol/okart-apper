package no.stromberg.okart.maal

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.NotificationManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.location.LocationManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.webkit.WebView

/** Det måleappen trenger å vite om telefonen. */
class Telefon(private val ctx: Context) {
    private val apper = ctx.getSystemService(ActivityManager::class.java)
    private val strom = ctx.getSystemService(PowerManager::class.java)

    fun maalingenGaar(): Boolean = apper.runningAppProcesses.orEmpty().any { it.processName.endsWith(":maal") }

    /** Bare det som må rettes før start. */
    fun maaRettes(): List<String> = listOfNotNull(
        "Posisjon er slått av på telefonen. Slå den på.".takeIf { !ctx.getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER) },
        "Telefonen lader. Ta ut laderen, ellers teller ikke svaret.".takeIf { (ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0 },
        "Lyden er lav. Skru opp med knappen på siden, mens du prøver signalet.".takeIf { val s = Signal(ctx); s.volum < s.maks * 0.6 },
        "Strømsparing er på. Slå den av, eller mål en gang med og en gang uten.".takeIf { strom.isPowerSaveMode },
        "Telefonen er satt til å stoppe denne appen i bakgrunnen. Åpne innstillingene for appen, og velg at den kan bruke batteri i bakgrunnen.".takeIf { Build.VERSION.SDK_INT >= 28 && apper.isBackgroundRestricted },
    )

    /** Hvorfor målingen ble borte, slik Android selv sier det. startet er klokka da den begynte. */
    fun stopp(startet: Long): Stopp {
        if (Build.VERSION.SDK_INT < 30) return Stopp(Stopp.Hvem.TELEFONEN, "")
        val u = apper.getHistoricalProcessExitReasons(null, 0, 0).filter { it.processName.endsWith(":maal") && it.timestamp >= startet }.maxByOrNull { it.timestamp }
            ?: return Stopp(Stopp.Hvem.TELEFONEN, "Kanskje ble telefonen slått av.")
        return when (u.reason) {
            ApplicationExitInfo.REASON_USER_REQUESTED, ApplicationExitInfo.REASON_USER_STOPPED -> Stopp(Stopp.Hvem.BRUKEREN, "Android sier at den ble stoppet fra innstillingene eller fra listen over apper som kjører. Gjorde du ikke det selv, var det telefonen.")
            ApplicationExitInfo.REASON_CRASH, ApplicationExitInfo.REASON_CRASH_NATIVE, ApplicationExitInfo.REASON_ANR, ApplicationExitInfo.REASON_INITIALIZATION_FAILURE, ApplicationExitInfo.REASON_EXIT_SELF -> Stopp(Stopp.Hvem.FEIL, "")
            ApplicationExitInfo.REASON_PERMISSION_CHANGE -> Stopp(Stopp.Hvem.BRUKEREN, "Tillatelsene til appen ble endret.")
            ApplicationExitInfo.REASON_PACKAGE_UPDATED, ApplicationExitInfo.REASON_PACKAGE_STATE_CHANGE -> Stopp(Stopp.Hvem.BRUKEREN, "Appen ble oppdatert eller slått av.")
            ApplicationExitInfo.REASON_LOW_MEMORY -> Stopp(Stopp.Hvem.TELEFONEN, "Den trengte minnet til noe annet.")
            ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> Stopp(Stopp.Hvem.TELEFONEN, "Den mente at appen brukte for mye strøm.")
            else -> Stopp(Stopp.Hvem.TELEFONEN, "Grunnen fra Android er nummer ${u.reason}.")
        }
    }

    /** Til rapporten: telefonen og innstillingene som har noe å si. */
    fun rader(): List<Pair<String, String>> = listOf(
        "Telefon" to "${Build.MANUFACTURER} ${Build.MODEL}",
        "Android" to "${Build.VERSION.RELEASE} (${Build.ID})",
        "Nettvisning" to (WebView.getCurrentWebViewPackage()?.versionName ?: "mangler"),
        "Strømsparing" to if (strom.isPowerSaveMode) "På" else "Av",
        "Bakgrunnsbruk" to bakgrunn(),
        "Ikke forstyrr" to if (ctx.getSystemService(NotificationManager::class.java).currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL) "På" else "Av",
        "Måleappen" to (ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: ""),
    )

    private fun bakgrunn(): String {
        val sperret = Build.VERSION.SDK_INT >= 28 && apper.isBackgroundRestricted
        val gruppe = if (Build.VERSION.SDK_INT >= 28) ctx.getSystemService(UsageStatsManager::class.java).appStandbyBucket else 0
        return "${if (sperret) "Sperret" else "Lov"}${if (strom.isIgnoringBatteryOptimizations(ctx.packageName)) ", uten strømsparing" else ""}, gruppe $gruppe"
    }
}

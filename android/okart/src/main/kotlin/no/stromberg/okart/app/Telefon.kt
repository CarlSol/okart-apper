package no.stromberg.okart.app

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.os.Build
import android.os.Handler
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock

/** Det appen trenger å vite om telefonen og tillatelsene. Svarene er ordene i felles/bro/bro.json. */
class Telefon(private val ctx: Context) {
    private val steder = ctx.getSystemService(LocationManager::class.java)
    private val husket = ctx.getSharedPreferences("spurt", Context.MODE_PRIVATE)

    private fun har(lov: String) = ctx.checkSelfPermission(lov) == PackageManager.PERMISSION_GRANTED

    val harNoyaktig: Boolean get() = har(Manifest.permission.ACCESS_FINE_LOCATION)

    /** Er posisjonen på for hele telefonen? */
    val posisjonPaa: Boolean get() = if (Build.VERSION.SDK_INT >= 28) steder.isLocationEnabled else steder.isProviderEnabled(LocationManager.GPS_PROVIDER)

    /** Hvorfor et løp ikke kan følges nå. null når det kan. */
    fun stengt(): String? = if (!harNoyaktig) "posisjon-nei" else if (!posisjonPaa) "posisjon-av" else null

    fun posisjon(skjerm: Activity): String = when {
        !posisjonPaa -> "av"
        harNoyaktig -> "ja"
        har(Manifest.permission.ACCESS_COARSE_LOCATION) -> "omtrentlig"
        else -> nei(skjerm, Manifest.permission.ACCESS_FINE_LOCATION)
    }

    /** Vises tiden og neste post på låst skjerm? Løperen kan også ha slått av bare den kanalen. */
    fun varsler(skjerm: Activity): String = when {
        ctx.getSystemService(NotificationManager::class.java).let { it.areNotificationsEnabled() && it.getNotificationChannel(LOPSKANAL)?.importance != NotificationManager.IMPORTANCE_NONE } -> "ja"
        Build.VERSION.SDK_INT < 33 || har(Manifest.permission.POST_NOTIFICATIONS) -> "aldri" // slått av i innstillingene
        else -> nei(skjerm, Manifest.permission.POST_NOTIFICATIONS)
    }

    /** Android sier ikke selv om noen har spurt før. Etter et nei sier den at vi bør forklare. Gjør den ikke det lenger, spør den ikke mer. */
    private fun nei(skjerm: Activity, lov: String): String = when {
        skjerm.shouldShowRequestPermissionRationale(lov) -> "nei"
        husket.getBoolean(lov, false) -> "aldri"
        else -> "ikke-spurt"
    }

    /** Skriver ned at løperen har sagt nei. */
    fun husk(skjerm: Activity) {
        for (lov in listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.POST_NOTIFICATIONS)) if (skjerm.shouldShowRequestPermissionRationale(lov)) husket.edit().putBoolean(lov, true).apply()
    }

    /** Kan telefonen komme til å stoppe løpet for å spare strøm? */
    fun sparing(): Boolean {
        if (Build.VERSION.SDK_INT < 28) return false
        if (ctx.getSystemService(ActivityManager::class.java).isBackgroundRestricted) return true
        val strom = ctx.getSystemService(PowerManager::class.java)
        return strom.isPowerSaveMode && strom.locationPowerSaveMode !in listOf(PowerManager.LOCATION_MODE_NO_CHANGE, PowerManager.LOCATION_MODE_FOREGROUND_ONLY)
    }

    /** Får appen posisjonen akkurat nå? Etter en omstart fra bakgrunnen kan svaret være nei selv om løperen har sagt ja. */
    fun faarPosisjonen(): Boolean {
        val lov = ctx.getSystemService(AppOpsManager::class.java)
        @Suppress("DEPRECATION")
        val svar = if (Build.VERSION.SDK_INT >= 29) lov.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_FINE_LOCATION, Process.myUid(), ctx.packageName) else lov.checkOpNoThrow(AppOpsManager.OPSTR_FINE_LOCATION, Process.myUid(), ctx.packageName)
        return svar == AppOpsManager.MODE_ALLOWED
    }

    /** Ber om ett sted i sekundet, eller så ofte som hver sier i ms, rett fra GPS-en. Usann når appen ikke har lov. */
    fun lytt(mottar: LocationListener, haand: Handler, hver: Long = 1000): Boolean = try {
        if (Build.VERSION.SDK_INT >= 31) {
            // Høy nøyaktighet er viktig: ellers slår Android av GPS-en når telefonen ligger i ro i dyp hvile, og sender det gamle stedet om igjen
            val onske = LocationRequest.Builder(hver).setMinUpdateIntervalMillis(hver).setQuality(LocationRequest.QUALITY_HIGH_ACCURACY).build()
            steder.requestLocationUpdates(LocationManager.GPS_PROVIDER, onske, { haand.post(it) }, mottar)
        } else {
            steder.requestLocationUpdates(LocationManager.GPS_PROVIDER, hver, 0f, mottar, haand.looper)
        }
        true
    } catch (e: SecurityException) {
        false
    } catch (e: IllegalArgumentException) {
        false // telefonen har ingen GPS
    }

    /** Den siste målingen, når den er under ti sekunder gammel. */
    fun siste(): Location? = try {
        steder.getLastKnownLocation(LocationManager.GPS_PROVIDER)?.takeIf { SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos < 10_000_000_000 }
    } catch (e: SecurityException) {
        null
    }

    fun slutt(mottar: LocationListener) = steder.removeUpdates(mottar)
}

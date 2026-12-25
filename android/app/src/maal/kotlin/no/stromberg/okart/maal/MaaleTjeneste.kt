package no.stromberg.okart.maal

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.ServiceConnection
import android.content.pm.ServiceInfo
import android.location.GnssStatus
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.PowerManager
import android.os.RemoteException
import android.os.SystemClock
import no.stromberg.okart.R
import java.text.DateFormat
import java.util.Date
import java.util.concurrent.Executor

/**
 * Selve målingen: en forgrunnstjeneste for posisjon, slik løpet i den ekte appen skal gå.
 * Den startes mens appen synes, så «Når appen er i bruk» holder, og den går i sin egen prosess.
 *
 * Alt den ser, skrives i loggen med det samme:
 *   start veggklokke planlagt hvert         målingen er bedt om
 *   funnet                                  det første gode punktet. Herfra går timen
 *   puls våken skjerm lader hvile           hvert sekund. Mangler det noen, sto appen stille. hvile: 0 nei, 1 lett, 2 dyp
 *   gps alder feil likt nr                  et punkt. likt: 1 når stedet er helt det samme som sist
 *   sat antall, satAv, satPaa               GPS-en selv, også når den ikke finner stedet
 *   flytt                                   25 meter fra forrige gang
 *   signal nr planlagt spilt lov ristet volum maks ut
 *   batteri prosent ladning
 *   sveip, minne, posisjonAv, posisjonPaa   det telefonen sier fra om
 *   slutt hvorfor
 */
class MaaleTjeneste : Service() {
    private lateinit var filer: Filer
    private lateinit var logg: Logg
    private lateinit var steder: LocationManager
    private lateinit var strom: PowerManager
    private lateinit var signal: Signal
    private val hoved = Handler(Looper.getMainLooper())
    private val arbeid = HandlerThread("maal").apply { start() }
    private val haand = Handler(arbeid.looper)
    private val lydTraad = HandlerThread("lyd").apply { start() } // egen tråd, så et signal aldri holder igjen et GPS-punkt
    private val lyd = Handler(lydTraad.looper)
    private var vekker: PowerManager.WakeLock? = null
    private var nettside: Messenger? = null
    private var koblet = false

    // Brukes bare på tråden «maal»
    private var gaar = false
    private var startet = 0L
    private var veggklokke = 0L
    private var fra = 0L
    private var planlagt = 0L
    private var hvert = 0L
    private var signaler = 0
    private var nr = 0
    private var slagNr = 0
    private var feil = 0f
    private var lader = false
    private var forrige: Location? = null
    private var anker: Location? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        filer = Filer(this)
        logg = Logg(filer.tjeneste)
        steder = getSystemService(LocationManager::class.java)
        strom = getSystemService(PowerManager::class.java)
        signal = Signal(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            START -> {
                val minutter = intent.getIntExtra(MINUTTER, 60)
                val sekunder = intent.getIntExtra(HVERT, 300)
                iForgrunnen(minutter)
                haand.post { begynn(minutter * 60_000L, sekunder * 1000L) }
            }
            STOPP -> haand.post { avslutt(Tilstand.BRUKER) }
            else -> stopSelf()
        }
        return START_NOT_STICKY // blir den stoppet, er det et svar. Den skal ikke starte igjen av seg selv
    }

    private fun iForgrunnen(minutter: Int) {
        val varsler = getSystemService(NotificationManager::class.java)
        varsler.createNotificationChannel(NotificationChannel(KANAL, "Måling", NotificationManager.IMPORTANCE_LOW))
        val ferdig = DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(System.currentTimeMillis() + minutter * 60_000L))
        val v = varsel("Målingen går. Ferdig rundt kl. $ferdig").setOngoing(true)
        if (Build.VERSION.SDK_INT >= 31) v.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        if (Build.VERSION.SDK_INT >= 29) startForeground(1, v.build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) else startForeground(1, v.build())
    }

    private fun varsel(tekst: String): Notification.Builder {
        val aapne = PendingIntent.getActivity(this, 0, Intent(this, MaalActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, KANAL).setSmallIcon(R.drawable.varsel).setContentTitle(applicationInfo.loadLabel(packageManager)).setContentText(tekst).setContentIntent(aapne)
    }

    @SuppressLint("MissingPermission") // skjermen starter ikke målingen før den har lov
    private fun begynn(lengde: Long, mellom: Long) {
        if (gaar) return
        gaar = true
        startet = SystemClock.elapsedRealtime()
        veggklokke = System.currentTimeMillis()
        planlagt = lengde
        hvert = mellom
        vekker = strom.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "okart:maaling").apply { acquire(lengde + 20 * 60_000L) }
        logg.skriv("start", veggklokke, planlagt, hvert)
        try {
            if (Build.VERSION.SDK_INT >= 31) {
                // Høy nøyaktighet er viktig: ellers slår Android av GPS-en når telefonen ligger i ro i dyp hvile, og sender det gamle stedet om igjen
                val onske = LocationRequest.Builder(1000).setMinUpdateIntervalMillis(1000).setQuality(LocationRequest.QUALITY_HIGH_ACCURACY).build()
                steder.requestLocationUpdates(LocationManager.GPS_PROVIDER, onske, Executor { haand.post(it) }, punkter)
            } else {
                steder.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, punkter, arbeid.looper)
            }
            steder.registerGnssStatusCallback(satellitter, haand)
        } catch (e: SecurityException) {
            logg.skriv("posisjonAv")
        }
        koblet = bindService(Intent(this, SideTjeneste::class.java), kobling, Context.BIND_AUTO_CREATE or Context.BIND_IMPORTANT)
        haand.post(puls)
    }

    private val puls = object : Runnable {
        override fun run() {
            if (!gaar) return
            haand.postDelayed(this, 1000)
            slag()
        }
    }

    private fun slag() {
        val naa = SystemClock.elapsedRealtime()
        if (slagNr++ % 30 == 0) batteri()
        logg.skrivTil(naa, "puls", SystemClock.uptimeMillis(), if (strom.isInteractive) 1 else 0, if (lader) 1 else 0, hvile())
        if (fra == 0L) {
            if (naa - startet > LETETID) avslutt(Tilstand.FANT_IKKE) else skrivTilstand(Tilstand.LETER)
            return
        }
        skrivTilstand(Tilstand.GAAR)
        val neste = fra + (signaler + 1) * hvert
        if (naa >= neste && neste <= fra + planlagt) {
            signaler++
            val n = signaler
            lyd.post {
                val ms = SystemClock.elapsedRealtime()
                val u = signal.spill(Signal.POST)
                logg.skrivTil(ms, "signal", n, neste, en(u.spilt), en(u.fikkLyd), en(u.ristet), u.volum, u.maks, u.ut)
            }
        }
        if (naa >= fra + planlagt + 10_000) avslutt(Tilstand.FERDIG) // litt etter det siste signalet, så det kommer med
    }

    private fun en(b: Boolean) = if (b) 1 else 0

    private fun hvile(): Int = when {
        strom.isDeviceIdleMode -> 2
        Build.VERSION.SDK_INT >= 33 && strom.isDeviceLightIdleMode -> 1
        else -> 0
    }

    private fun batteri() {
        val b = getSystemService(BatteryManager::class.java)
        lader = (registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
        logg.skriv("batteri", b.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY), b.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER))
    }

    private fun skrivTilstand(fase: String) = Tilstand(fase, fra, planlagt, SystemClock.elapsedRealtime(), nr, feil, veggklokke).skriv(filer.tilstand)

    private val punkter = object : LocationListener {
        override fun onLocationChanged(l: Location) {
            if (!gaar) return
            val naa = SystemClock.elapsedRealtime()
            val f = forrige
            val likt = f != null && f.latitude == l.latitude && f.longitude == l.longitude
            forrige = l
            feil = l.accuracy
            nr++
            logg.skrivTil(naa, "gps", naa - l.elapsedRealtimeNanos / 1_000_000, l.accuracy, en(likt), nr)
            if (fra == 0L && l.hasAccuracy() && l.accuracy <= 30) {
                fra = naa
                logg.skrivTil(naa, "funnet")
                lyd.post { signal.spill(Signal.START) }
            }
            // Hvor langt, men aldri hvor. Stedet huskes bare her, og skrives ikke ned
            val a = anker
            if (a == null) {
                anker = l
            } else if (l.accuracy <= 25 && a.distanceTo(l) > 25) {
                logg.skrivTil(naa, "flytt")
                anker = l
            }
            try {
                nettside?.send(Message.obtain(null, 1, nr, 0).apply { data = Bundle().apply { putLong("sendt", naa) } })
            } catch (e: RemoteException) {
                nettside = null
            }
        }

        // Før Android 11 må alle disse finnes, ellers krasjer appen når posisjon slås av
        override fun onProviderDisabled(provider: String) = logg.skriv("posisjonAv")
        override fun onProviderEnabled(provider: String) = logg.skriv("posisjonPaa")
        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    private val satellitter = object : GnssStatus.Callback() {
        override fun onSatelliteStatusChanged(status: GnssStatus) = logg.skriv("sat", (0 until status.satelliteCount).count { status.usedInFix(it) })
        override fun onStarted() = logg.skriv("satPaa")
        override fun onStopped() = logg.skriv("satAv")
    }

    private val kobling = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            haand.post { nettside = Messenger(service) }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            haand.post { nettside = null }
        }
    }

    private fun avslutt(hvorfor: String) {
        if (!gaar) return
        batteri()
        gaar = false
        logg.skriv("slutt", hvorfor)
        skrivTilstand(hvorfor)
        steder.removeUpdates(punkter)
        steder.unregisterGnssStatusCallback(satellitter)
        lyd.post {
            if (hvorfor == Tilstand.FERDIG) signal.spill(Signal.SLUTT)
            hoved.post {
                if (hvorfor != Tilstand.BRUKER) getSystemService(NotificationManager::class.java).notify(2, varsel("Målingen er ferdig. Trykk for å se svaret.").setAutoCancel(true).build())
                stopSelf()
            }
        }
    }

    /** Sveipet bort fra listen over apper. På de fleste telefoner går tjenesten videre. */
    override fun onTaskRemoved(rootIntent: Intent?) = logg.skriv("sveip")

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        logg.skriv("minne", level)
    }

    override fun onDestroy() {
        if (gaar) { // vi ba ikke om dette
            gaar = false
            logg.skriv("slutt", Tilstand.TELEFONEN)
            skrivTilstand(Tilstand.TELEFONEN)
            steder.removeUpdates(punkter)
            steder.unregisterGnssStatusCallback(satellitter)
        }
        if (koblet) unbindService(kobling)
        vekker?.let { if (it.isHeld) it.release() }
        stopForeground(STOP_FOREGROUND_REMOVE)
        arbeid.quitSafely()
        lydTraad.quitSafely()
        super.onDestroy()
    }

    companion object {
        const val START = "start"
        const val STOPP = "stopp"
        const val MINUTTER = "minutter"
        const val HVERT = "hvert"
        private const val KANAL = "maaling"
        private const val LETETID = 10 * 60_000L
    }
}

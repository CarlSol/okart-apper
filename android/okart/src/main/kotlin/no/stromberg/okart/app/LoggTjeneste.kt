package no.stromberg.okart.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.location.Location
import android.location.LocationListener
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
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Sporet mens noen synfarer, i prosessen «:logg», på én tråd. Skjermen kan være av, og nettsiden kan være lukket.
 * LoggDor er veien inn fra skjermen, og LoggTjeneste er det som gjør at Android lar oss holde på.
 */
class LoggMotor private constructor(private val ctx: Context) : Turverden {
    val haand = Handler(HandlerThread("logg").apply { start() }.looper)
    private val telefon = Telefon(ctx)
    private val signal = Signal(ctx)
    private val strom = ctx.getSystemService(PowerManager::class.java)
    private val varsler = ctx.getSystemService(NotificationManager::class.java)
    private val ord = Ord(ctx.assets.open("tekster/nb.json").use { it.readBytes().decodeToString() })
    private var vekker: PowerManager.WakeLock? = null
    private var forskjell = System.currentTimeMillis() - SystemClock.elapsedRealtime()
    private var stoppetAvOss = 0
    private var ristet = -VENT // da telefonen sist sa fra om posisjonen
    val turer = Turer(File(ctx.filesDir, "tur"), this)

    /** Skjermen, når den er åpen. */
    var skjerm: Messenger? = null

    init {
        varsler.createNotificationChannel(NotificationChannel(UNDERVEIS, ord.gi("tur_kanal"), NotificationManager.IMPORTANCE_LOW).apply { description = ord.gi("tur_kanal_om") })
        varsler.createNotificationChannel(NotificationChannel(STOPPET, ord.gi("tur_stoppet_kanal"), NotificationManager.IMPORTANCE_HIGH).apply { setSound(null, null); enableVibration(false) })
    }

    // ---------- det turen trenger ----------
    override fun naa(): Long {
        if (turer_?.aktiv == null) forskjell = System.currentTimeMillis() - SystemClock.elapsedRealtime() // stilles klokka underveis, skal ikke tiden hoppe
        return SystemClock.elapsedRealtime() + forskjell
    }

    private val turer_: Turer?
        get() { @Suppress("SENSELESS_COMPARISON") return if (turer == null) null else turer } // turene spør om klokka mens de lages, og da er de ikke her ennå

    override fun stengt(): String? = telefon.stengt()

    override fun folg(tur: Tur): Boolean {
        if (!telefon.lytt(mottar, haand)) return false
        try {
            ctx.startForegroundService(Intent(ctx, LoggTjeneste::class.java).setAction(LoggTjeneste.FOLG))
        } catch (e: IllegalStateException) { // Android sier nei når appen ikke synes
            telefon.slutt(mottar)
            return false
        }
        slippVekker()
        vekker = strom.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "okart:logg").apply { acquire(Turer.LENGST + 60_000L) }
        varsler.cancel(BESKJED)
        haand.removeCallbacks(puls)
        haand.postDelayed(puls, 1000)
        return true
    }

    override fun slipp() {
        haand.removeCallbacks(puls)
        telefon.slutt(mottar)
        haand.post { // en ny tur kan begynne med en gang
            if (turer.aktiv != null) return@post
            slippVekker()
            if (ctx.stopService(Intent(ctx, LoggTjeneste::class.java))) stoppetAvOss++
        }
    }

    private fun slippVekker() {
        vekker?.let { if (it.isHeld) it.release() }
        vekker = null
    }

    override fun send(hva: String, data: JSONObject) {
        try {
            skjerm?.send(Message.obtain().apply { this.data = Bundle().apply { putString("tekst", JSONObject().put("v", 1).put("hva", hva).put("data", data).toString()) } })
        } catch (e: RemoteException) {
            skjerm = null
        }
    }

    /** Under trær kommer og går posisjonen, så telefonen sier fra høyst én gang i minuttet. */
    override fun gpsEndret(borte: Boolean) {
        val naa = SystemClock.elapsedRealtime()
        if (borte && naa - ristet >= VENT) {
            ristet = naa
            signal.rist(listOf(250, 120, 250))
        }
        vis()
    }

    private var vist = ""

    /** Varselet byttes bare når det står noe nytt der. */
    private fun vis() {
        val t = turer.aktiv ?: return
        val naa = tekst(t)
        if (naa != vist) varsler.notify(TUREN, underveis(t))
    }

    private fun tekst(t: Tur?): String {
        val min = t?.let { ((naa() - it.start) / 60_000).coerceAtLeast(0) } ?: 0
        return ord.gi(if (turer_?.borte == true) "tur_borte" else "tur_tekst", "tid" to if (min < 60) "$min min" else "${min / 60} t ${min % 60} min")
    }

    private val puls = object : Runnable {
        override fun run() {
            if (turer.aktiv == null) return
            haand.postDelayed(this, 1000)
            turer.tikk()
            if (strom.isInteractive) vis()
        }
    }

    private val mottar = object : LocationListener {
        override fun onLocationChanged(l: Location) = turer.sted(l.longitude, l.latitude, if (l.hasAccuracy()) l.accuracy.toDouble() else Double.NaN, l.elapsedRealtimeNanos / 1_000_000 + forskjell)

        // Før Android 11 må alle disse finnes, ellers krasjer appen når posisjonen slås av
        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit

        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    // ---------- varslene ----------
    private fun lag(kanal: String, tittel: String, tekst: String): Notification.Builder {
        val aapne = PendingIntent.getActivity(ctx, 3, Intent(ctx, Skall::class.java).setAction(Skall.TUREN), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(ctx, kanal).setSmallIcon(R.drawable.varsel).setColor(ctx.getColor(R.color.ikonBakgrunn)).setContentTitle(tittel).setContentText(tekst)
            .setContentIntent(aapne).setVisibility(Notification.VISIBILITY_PUBLIC).setOnlyAlertOnce(true).setShowWhen(false)
    }

    private fun underveis(t: Tur?): Notification {
        vist = tekst(t)
        val stopp = PendingIntent.getService(ctx, 0, Intent(ctx, LoggTjeneste::class.java).setAction(LoggTjeneste.STOPP), PendingIntent.FLAG_IMMUTABLE)
        val v = lag(UNDERVEIS, ord.gi("tur_tittel"), vist).setOngoing(true)
            .addAction(Notification.Action.Builder(Icon.createWithResource(ctx, R.drawable.varsel), ord.gi("tur_stopp"), stopp).build())
        if (Build.VERSION.SDK_INT >= 31) v.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return v.build()
    }

    // ---------- tjenesten ----------
    fun iForgrunnen(tjeneste: Service): Boolean = try {
        val v = underveis(turer.aktiv)
        if (Build.VERSION.SDK_INT >= 29) tjeneste.startForeground(TUREN, v, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) else tjeneste.startForeground(TUREN, v)
        true
    } catch (e: RuntimeException) { // uten lov til posisjonen, eller startet fra bakgrunnen
        Log.i("okart", "logg forgrunn nei: ${e.javaClass.simpleName}")
        false
    }

    /** Android stoppet appen midt i turen, og har startet tjenesten igjen. */
    fun etterStopp(iForgrunnen: Boolean, ferdig: () -> Unit) {
        val t = turer.avbrutt()
        if (t == null) {
            if (turer.aktiv == null) ferdig()
            return
        }
        val gikk = iForgrunnen && telefon.faarPosisjonen() && turer.fortsett(t)
        Log.i("okart", "logg etter stopp: ${if (gikk) "følger turen igjen" else "trenger løperen"}")
        if (gikk) return
        varsler.notify(BESKJED, lag(STOPPET, ord.gi("stoppet_tittel"), ord.gi("tur_stoppet_tekst")).setAutoCancel(true).build())
        signal.rist(listOf(800, 300, 800))
        haand.postDelayed(ferdig, 2000)
    }

    /** Tjenesten er borte. Var det ikke vi som stoppet den, er turen avbrutt. */
    fun borte() {
        if (stoppetAvOss > 0) {
            stoppetAvOss--
            return
        }
        if (turer.aktiv == null) return
        haand.removeCallbacks(puls)
        telefon.slutt(mottar)
        turer.legg()
        slippVekker()
    }

    companion object {
        private const val UNDERVEIS = "tur"
        private const val STOPPET = "tur_stoppet"
        private const val TUREN = 5
        const val BESKJED = 6
        private const val VENT = 60_000L

        @Volatile
        private var den: LoggMotor? = null

        fun hent(ctx: Context): LoggMotor = den ?: synchronized(this) { den ?: LoggMotor(ctx.applicationContext).also { den = it } }
    }
}

/** Forgrunnstjenesten. Den startes mens siden synes, så «når appen er i bruk» holder, også etter at skjermen er slått av. */
class LoggTjeneste : Service() {
    private lateinit var motor: LoggMotor

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        motor = LoggMotor.hent(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOPP) {
            motor.haand.post { motor.turer.stopp() }
            return START_STICKY
        }
        val gikk = motor.iForgrunnen(this)
        if (intent?.action == FOLG) {
            if (!gikk) stopSelf()
        } else {
            // Android startet oss igjen. Det tar litt før den vet om vi får bruke posisjonen
            motor.haand.postDelayed({ motor.etterStopp(gikk) { Handler(Looper.getMainLooper()).post { stopForeground(STOP_FOREGROUND_REMOVE); stopSelf() } } }, 2000)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        motor.haand.post { motor.borte() }
        super.onDestroy()
    }

    companion object {
        const val FOLG = "folg"
        const val STOPP = "stopp"
    }
}

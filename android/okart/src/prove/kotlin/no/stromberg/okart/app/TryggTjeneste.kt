package no.stromberg.okart.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationListener
import android.net.ConnectivityManager
import android.net.Network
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
import android.provider.Settings
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Trygg trening på telefonen til et barn. Går i prosessen «:trygg», på én tråd, og deler ingenting med løpet: går det galt med den ene, går den andre videre.
 * Hva som sendes og når, står i Trygg.kt. Her er det Android trenger.
 */
class TryggMotor private constructor(private val ctx: Context) : TryggVerden {
    val haand = Handler(HandlerThread("trygg").apply { start() }.looper)
    private val telefon = Telefon(ctx)
    private val signal = Signal(ctx)
    private val nett = Nett(Proveside.tjener(ctx))
    private val varsler = ctx.getSystemService(NotificationManager::class.java)
    private val ord = Ord(ctx.assets.open("tekster/nb.json").use { it.readBytes().decodeToString() })
    private val vekker = ctx.getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "okart:trygg").apply { setReferenceCounted(false) }
    private var tikker = false
    private var fremst = false // tjenesten står i forgrunnen
    private var fremstForsok = 0L
    private val klokke = Klokke(System::currentTimeMillis, SystemClock::elapsedRealtime) { Settings.Global.getInt(ctx.contentResolver, Settings.Global.BOOT_COUNT, 0) }
    val trygg = Trygg(TryggLager(File(ctx.filesDir, TryggLager.NAVN)), klokke, this)

    val staarFremst: Boolean get() = fremst
    val omstartet: Boolean get() = klokke.omstartet

    /** Skjermen, når den er åpen. */
    var skjerm: Messenger? = null

    // ---------- det Trygg trenger ----------
    /** Uten lov til varsler ville telefonen sendt uten at noen så det. Da blir den ikke med. */
    override fun stengt(): String? = telefon.stengt() ?: if (varsler.areNotificationsEnabled()) null else "varsler-nei"

    override fun batteri(): Int? = ctx.getSystemService(BatteryManager::class.java).getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY).takeIf { it in 0..100 }

    override fun folg(): Boolean = try {
        kanaler()
        ctx.startForegroundService(Intent(ctx, TryggTjeneste::class.java).setAction(TryggTjeneste.FOLG))
        varsler.cancel(BESKJED)
        begynn()
        true
    } catch (e: IllegalStateException) { // Android sier nei når appen ikke synes
        false
    }

    override fun slipp(grunn: String) {
        Log.i("okart", "trygg slutt $grunn")
        stans()
        fremst = false
        ctx.stopService(Intent(ctx, TryggTjeneste::class.java))
        varsler.cancel(FAST)
        ord.trygg(trygg.tilstand()).let { (tittel, tekst) -> beskjed(tittel, tekst) }
    }

    override fun leting(hva: Leting): Boolean {
        telefon.slutt(mottar)
        Log.i("okart", "trygg leting $hva")
        return hva == Leting.AV || telefon.faarPosisjonen() && telefon.posisjonPaa && telefon.lytt(mottar, haand, if (hva == Leting.SPAR) SPAR else 1000)
    }

    override fun send(nr: Long, sti: String, billett: String?, tekst: String) = nett.send(sti, billett, tekst) { status, svar -> haand.post { trygg.svar(nr, status, svar) } }

    override fun rist(navn: String) {
        signal.rist(if (navn == "kommer") listOf(300, 150, 300) else listOf(300))
    }

    override fun endret() {
        if (trygg.gaar && fremst) varsler.notify(FAST, fast())
        try {
            skjerm?.send(Message.obtain().apply { data = Bundle().apply { putString("tekst", """{"v":1,"hva":"trygg.endret","data":{}}""") } })
        } catch (e: RemoteException) {
            skjerm = null
        }
    }

    // ---------- det som går ----------
    /** Tikker og holder telefonen våken så lenge en trening går. */
    fun begynn() {
        if (tikker) return
        tikker = true
        ctx.getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(nettet)
        haand.post(puls)
    }

    private fun stans() {
        if (!tikker) return
        tikker = false
        haand.removeCallbacks(puls)
        ctx.getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(nettet)
        if (vekker.isHeld) vekker.release()
    }

    private val puls = object : Runnable {
        override fun run() {
            if (!trygg.iGang) return stans()
            haand.postDelayed(this, 1000)
            vekker.acquire(LAAS) // slipper av seg selv hvis noe går galt
            trygg.tikk()
        }
    }

    private val nettet = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            haand.post { if (tikker) trygg.nettet() }
        }
    }

    private val mottar = object : LocationListener {
        override fun onLocationChanged(l: Location) {
            val tid = klokke.naa() - (SystemClock.elapsedRealtimeNanos() - l.elapsedRealtimeNanos) / 1_000_000
            trygg.sted(Sted(tid, l.latitude, l.longitude, if (l.hasAccuracy()) Math.round(l.accuracy) else UKJENT))
        }

        override fun onProviderDisabled(provider: String) {
            trygg.nektet = true
        }

        override fun onProviderEnabled(provider: String) {
            trygg.nektet = false
        }

        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    /** Appen synes. Ble tjenesten stoppet, kan den startes igjen nå. */
    fun gjenoppta() {
        val naa = SystemClock.elapsedRealtime()
        if (!trygg.gaar || fremst || !telefon.harNoyaktig || naa - fremstForsok < 10_000) return
        fremstForsok = naa
        if (folg()) trygg.vekket()
    }

    // ---------- varslene ----------
    private fun kanaler() {
        varsler.createNotificationChannel(NotificationChannel(KANAL, ord.gi("trygg_kanal"), NotificationManager.IMPORTANCE_LOW).apply { description = ord.gi("trygg_kanal_om") })
        varsler.createNotificationChannel(
            NotificationChannel(KANAL_BESKJED, ord.gi("trygg_beskjed_kanal"), NotificationManager.IMPORTANCE_HIGH).apply {
                description = ord.gi("trygg_beskjed_kanal_om")
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 800, 300, 800) // telefonen ligger i lomma
            },
        )
    }

    private fun lag(kanal: String, tittel: String, tekst: String): Notification.Builder {
        val aapne = PendingIntent.getActivity(ctx, 1, Intent(ctx, Skall::class.java).setAction(Skall.TRYGG_VARSEL), PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(ctx, kanal).setSmallIcon(R.drawable.varsel).setColor(ctx.getColor(R.color.ikonBakgrunn)).setContentTitle(tittel).setContentText(tekst).setStyle(Notification.BigTextStyle().bigText(tekst))
            .setContentIntent(aapne).setVisibility(Notification.VISIBILITY_PUBLIC).setShowWhen(false)
    }

    /** Varselet som står så lenge telefonen er med. Ingen knapper, så ingenting kan trykkes i lomma, og ingen navn, for det synes på en låst skjerm. */
    private fun fast(): Notification {
        val (tittel, tekst) = ord.trygg(trygg.tilstand())
        val v = lag(KANAL, tittel, tekst).setOngoing(true).setOnlyAlertOnce(true).setCategory(Notification.CATEGORY_SERVICE)
        if (Build.VERSION.SDK_INT >= 31) v.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return v.build()
    }

    private fun beskjed(tittel: String, tekst: String) {
        kanaler()
        varsler.notify(BESKJED, lag(KANAL_BESKJED, tittel, tekst).setAutoCancel(true).build())
    }

    // ---------- tjenesten ----------
    /** Sier til Android at telefonen er med. Kalles på hovedtråden, og må skje med en gang. Usann når telefonen ikke tillater det. */
    fun iForgrunnen(tjeneste: Service): Boolean = try {
        kanaler()
        val v = fast()
        if (Build.VERSION.SDK_INT >= 29) tjeneste.startForeground(FAST, v, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) else tjeneste.startForeground(FAST, v)
        true
    } catch (e: RuntimeException) { // uten lov til posisjonen, eller startet fra bakgrunnen
        Log.i("okart", "trygg forgrunn nei: ${e.javaClass.simpleName}")
        false
    }

    fun harForgrunnen(ja: Boolean) {
        fremst = ja && trygg.gaar
        if (fremst) endret()
    }

    /** Appen eller telefonen har vært stoppet. Går videre når det er lov. Ellers får treneren vite at telefonen ikke måler, og barnet at det må åpne appen. ferdig kalles når det ikke er mer å gjøre. */
    fun etterStopp(ja: Boolean, omstart: Boolean, ferdig: () -> Unit) {
        if (!trygg.gaar) return ferdig()
        begynn()
        fremst = fremst || ja && telefon.faarPosisjonen()
        Log.i("okart", "trygg etter stopp: ${if (fremst) "sender igjen" else "trenger barnet"}")
        trygg.vekket()
        if (fremst) return ferdig()
        beskjed(ord.gi(if (omstart) "trygg_omstart" else "stoppet_tittel"), ord.gi("trygg_stoppet_tekst"))
        haand.postDelayed(ferdig, SISTE)
    }

    init {
        haand.post {
            trygg.tikk() // rydder bort det som er for gammelt
            if (trygg.iGang) begynn()
        }
    }

    companion object {
        private const val KANAL = "trygg"
        private const val KANAL_BESKJED = "trygg-beskjed"
        private const val FAST = 3
        const val BESKJED = 4
        private const val SPAR = 20_000L // ms mellom målingene når barnet står stille
        private const val LAAS = 60_000L
        private const val UKJENT = 9999 // meter feil når telefonen ikke sier det
        private const val SISTE = 8_000L // så lenge får den siste meldingen på å komme fram

        @Volatile
        private var den: TryggMotor? = null

        fun hent(ctx: Context): TryggMotor = den ?: synchronized(this) { den ?: TryggMotor(ctx.applicationContext).also { den = it } }
    }
}

/** Forgrunnstjenesten. Startes mens siden synes, så «når appen er i bruk» holder, også etter at skjermen er slått av. */
class TryggTjeneste : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val motor = TryggMotor.hent(this)
        val ja = motor.iForgrunnen(this)
        if (intent?.action == FOLG) {
            motor.haand.post { motor.harForgrunnen(ja) }
            if (!ja) stopSelf()
        } else {
            // Android startet oss igjen. Det tar litt før den vet om vi får bruke posisjonen
            motor.haand.postDelayed({ motor.etterStopp(ja, intent?.action == OMSTART) { if (!motor.staarFremst) Handler(Looper.getMainLooper()).post { stopForeground(STOP_FOREGROUND_REMOVE); stopSelf() } } }, 2000)
        }
        return START_STICKY
    }

    companion object {
        const val FOLG = "folg"
        const val OMSTART = "omstart"
    }
}

/** Telefonen er slått på igjen. Går det en trening, må den fortsette, eller si fra. */
class TryggOppstart : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED || !TryggLager.noe(ctx.filesDir)) return
        if (Build.VERSION.SDK_INT < 30) { // her får appen posisjonen uten at noen åpner den
            ctx.startForegroundService(Intent(ctx, TryggTjeneste::class.java).setAction(TryggTjeneste.OMSTART))
            return
        }
        val venter = goAsync()
        val motor = TryggMotor.hent(ctx)
        // Fra Android 15 kommer den samme beskjeden når noen åpner en app som er tvunget til å stoppe. Da er ikke telefonen slått på igjen, og skjermen starter tjenesten selv
        motor.haand.post { if (motor.omstartet) motor.etterStopp(false, true) { venter.finish() } else venter.finish() }
    }
}

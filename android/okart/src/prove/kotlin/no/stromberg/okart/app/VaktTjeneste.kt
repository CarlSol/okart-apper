package no.stromberg.okart.app

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Message
import android.os.Messenger
import android.os.PowerManager
import android.os.RemoteException
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Vakten til en trener. Går i prosessen «:vakt», på én tråd, og deler ingenting med nettsiden, løpet eller et barn på samme telefon. Reglene står i Vakt.kt. Her er det Android trenger. */
class VaktMotor private constructor(private val ctx: Context) : VaktVerden {
    val haand = Handler(HandlerThread("vakt").apply { start() }.looper)
    private val nett = Nett(Proveside.tjener(ctx))
    private val spiller = Vaktspiller(ctx) { haand.post { vakt.stopLyden() } }
    private val varsler = ctx.getSystemService(NotificationManager::class.java)
    private val ord = Ord(ctx.assets.open("tekster/nb.json").use { it.readBytes().decodeToString() })
    private val vekker = ctx.getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "okart:vakt").apply { setReferenceCounted(false) }
    private val klokke = Klokke(System::currentTimeMillis, SystemClock::elapsedRealtime) { Settings.Global.getInt(ctx.contentResolver, Settings.Global.BOOT_COUNT, 0) }
    private var tikker = false
    private var vist = ""

    @Volatile
    private var sist = Vaktvarsel("", "", null, emptyList(), false) // tjenesten henter det på en annen tråd
    private var alarmen: String? = null // merket på varselet med alarmen
    val vakt: Vakt = Vakt(VaktLager(File(ctx.filesDir, VaktLager.NAVN)), klokke, this)

    /** Skjermen, når den er åpen. */
    var skjerm: Messenger? = null

    init {
        sist = ord.vakt(vakt.tilstand(), klokke.naa(), ::kl)
        spiller.senk()
        haand.post { if (vakt.gaar) begynn() }
    }

    // ---------- det siden gjør ----------
    @Throws(Nei::class)
    fun start(billett: String, id: String, navn: Boolean, adresse: String) {
        kanaler()
        if (hores() == "varsler-nei") throw Nei("varsler-nei") // uten varsler kan treneren ikke svare med skjermen låst
        vakt.start(billett, id, navn, adresse)
        sist = ord.vakt(vakt.tilstand(), klokke.naa(), ::kl)
        try {
            ctx.startForegroundService(Intent(ctx, VaktTjeneste::class.java).setAction(VaktTjeneste.START))
        } catch (e: IllegalStateException) { // Android sier nei når appen ikke synes
            vakt.stopp()
            throw Nei("ukjent")
        }
        begynn()
    }

    /** Spiller alarmen, og spør i et varsel om treneren hørte den. */
    @Throws(Nei::class)
    fun prov() {
        if (!vakt.gaar) throw Nei("finnes-ikke")
        vakt.prov()
        varsler.notify(PROVE, medKnapp(lag(ALARM, ord.gi("vakt_prove"), ord.gi("vakt_prove_tekst")), ord.gi("vakt_prove"), ord.gi("vakt_prove_tekst"), listOf(ord.gi("vakt_prove_ja") to VaktTrykk.HORTE), "").setAutoCancel(true).build())
    }

    fun horte() {
        varsler.cancel(PROVE)
        try {
            vakt.bekreft()
        } catch (e: Nei) {
            Log.i("okart", "vakt prøvealarm nei: ${e.feil}")
        }
    }

    fun trykk(id: String, svar: String) = try {
        vakt.trykk(id, svar)
        Log.i("okart", "vakt trykk $svar")
    } catch (e: Nei) {
        Log.i("okart", "vakt trykk nei: ${e.feil}") // alarmen er over
    }

    fun stopp() {
        vakt.stopp()
        stans()
        for (nr in listOf(PROVE, BESKJED)) varsler.cancel(nr)
        ctx.stopService(Intent(ctx, VaktTjeneste::class.java))
    }

    // ---------- det Vakt trenger ----------
    override fun send(nr: Long, billett: String, tekst: String) = nett.send("vakt", billett, tekst) { status, svar -> haand.post { vakt.svar(nr, status, svar) } }

    override fun lyd(hva: Vaktlyd, id: String?) = spiller.spill(hva) {
        haand.post { if (hva == Vaktlyd.ALARM) if (id != null) vakt.spilt(id) else vakt.provSpilt() }
    }

    override fun stille() = spiller.stopp()

    override fun hores(): String = if (!varsler.areNotificationsEnabled() || varsler.getNotificationChannel(ALARM)?.importance == NotificationManager.IMPORTANCE_NONE) "varsler-nei" else spiller.hores()

    override fun slipp(grunn: String) {
        Log.i("okart", "vakt slutt $grunn")
        val v = ord.vakt(vakt.tilstand(), klokke.naa(), ::kl)
        varsler.notify(BESKJED, lag(ALARM, v.tittel, v.tekst).setAutoCancel(true).build())
        haand.postDelayed({ if (!vakt.gaar) avslutt() }, SISTE) // lyden skal ut først
    }

    private fun avslutt() {
        stans()
        varsler.cancel(PROVE)
        ctx.stopService(Intent(ctx, VaktTjeneste::class.java))
    }

    override fun endret() {
        oppdater()
        try {
            skjerm?.send(Message.obtain().apply { data = Bundle().apply { putString("tekst", """{"v":1,"hva":"vakt.endret","data":{}}""") } })
        } catch (e: RemoteException) {
            skjerm = null
        }
    }

    // ---------- det som går ----------
    /** Tikker og holder telefonen våken så lenge vakten går. */
    fun begynn() {
        if (tikker) return
        tikker = true
        ctx.getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(nettet)
        haand.post(puls)
    }

    private fun stans() {
        tarBort()
        if (!tikker) return
        tikker = false
        haand.removeCallbacks(puls)
        ctx.getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(nettet)
        if (vekker.isHeld) vekker.release()
    }

    private val puls = object : Runnable {
        override fun run() {
            if (!vakt.gaar) return
            haand.postDelayed(this, 1000)
            vekker.acquire(LAAS) // slipper av seg selv hvis noe går galt
            vakt.tikk()
            oppdater()
        }
    }

    private val nettet = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            haand.post { if (tikker) vakt.nettet() }
        }
    }

    // ---------- varslene ----------
    private fun kl(ms: Long) = SimpleDateFormat("HH.mm", Locale.ROOT).format(Date(ms))

    /** Lyden og ristingen lager vi selv, så varslene er stille. */
    fun kanaler() {
        varsler.createNotificationChannel(NotificationChannel(FAST, ord.gi("vakt_kanal"), NotificationManager.IMPORTANCE_LOW))
        varsler.createNotificationChannel(NotificationChannel(ALARM, ord.gi("vakt_alarmkanal"), NotificationManager.IMPORTANCE_HIGH).apply { setSound(null, null); enableVibration(false); lockscreenVisibility = Notification.VISIBILITY_PUBLIC })
    }

    private fun trykket(svar: String, id: String): PendingIntent {
        // Adressen gjør at Android ikke blander knappene til to alarmer
        val i = Intent(ctx, VaktTrykk::class.java).setAction(svar).setData(Uri.fromParts("vakt", id, svar)).putExtra(VaktTrykk.ID, id)
        return PendingIntent.getBroadcast(ctx, 0, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT) // virker også når telefonen er låst
    }

    /** Den første knappen ligger rett i varselet. Android gjemmer de vanlige knappene når varselet er foldet sammen, og det er det når noe annet ligger over. De andre kommer når det foldes ut. */
    private fun medKnapp(b: Notification.Builder, tittel: String, tekst: String, knapper: List<Pair<String, String>>, id: String): Notification.Builder {
        fun vis(linjer: Int) = RemoteViews(ctx.packageName, R.layout.vakt_varsel).apply {
            setTextViewText(R.id.tittel, tittel)
            setTextViewText(R.id.tekst, tekst)
            setInt(R.id.tekst, "setMaxLines", linjer)
            knapper.firstOrNull()?.let { (ord, svar) ->
                setTextViewText(R.id.knapp, ord)
                setViewVisibility(R.id.knapp, View.VISIBLE)
                setOnClickPendingIntent(R.id.knapp, trykket(svar, id))
            }
        }
        for ((ord, svar) in knapper.drop(1)) b.addAction(Notification.Action.Builder(null, ord, trykket(svar, id)).build())
        return b.setStyle(Notification.DecoratedCustomViewStyle()).setCustomContentView(vis(1)).setCustomHeadsUpContentView(vis(1)).setCustomBigContentView(vis(5))
    }

    private fun lag(kanal: String, tittel: String, tekst: String): Notification.Builder {
        val aapne = PendingIntent.getActivity(ctx, 2, Intent(Intent.ACTION_VIEW, Uri.parse(VAAR + vakt.sti), ctx, Skall::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        return Notification.Builder(ctx, kanal).setSmallIcon(R.drawable.varsel).setColor(ctx.getColor(R.color.ikonBakgrunn)).setContentTitle(tittel).setContentText(tekst).setStyle(Notification.BigTextStyle().bigText(tekst))
            .setContentIntent(aapne).setVisibility(Notification.VISIBILITY_PUBLIC).setShowWhen(false).setOnlyAlertOnce(true)
    }

    private fun fast(v: Vaktvarsel): Notification {
        val b = lag(FAST, v.tittel, v.tekst).setOngoing(true).setCategory(Notification.CATEGORY_SERVICE)
        if (Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        return b.build()
    }

    /** Skriver varslene på nytt når teksten er ny. */
    private fun oppdater() {
        if (!vakt.gaar) return tarBort()
        val v = ord.vakt(vakt.tilstand(), klokke.naa(), ::kl)
        sist = v
        val naa = "${v.tittel}|${v.tekst}|${v.alarm}|${v.svar}|${v.haster}"
        if (naa == vist) return
        vist = naa
        varsler.notify(FAST_NR, fast(v))
        val merke = if (v.haster) v.alarm ?: "borte" else null
        if (alarmen != merke) alarmen?.let { varsler.cancel(it, ALARM_NR) }
        alarmen = merke
        if (merke == null) return
        val b = lag(ALARM, v.tittel, v.tekst).setOngoing(true).setCategory(Notification.CATEGORY_ALARM)
        varsler.notify(merke, ALARM_NR, medKnapp(b, v.tittel, v.tekst, v.svar.map { ord.gi("vakt_svar_$it") to it }, v.alarm.orEmpty()).build())
    }

    private fun tarBort() {
        alarmen?.let { varsler.cancel(it, ALARM_NR) }
        alarmen = null
        vist = ""
    }

    // ---------- tjenesten ----------
    /** Sier til Android at vakten går. Kalles på hovedtråden, og må skje med en gang. */
    fun iForgrunnen(tjeneste: Service): Boolean = try {
        kanaler()
        val v = fast(sist)
        if (Build.VERSION.SDK_INT >= 34) tjeneste.startForeground(FAST_NR, v, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE) else tjeneste.startForeground(FAST_NR, v)
        true
    } catch (e: RuntimeException) {
        Log.i("okart", "vakt forgrunn nei: ${e.javaClass.simpleName}")
        false
    }

    /** Appen eller telefonen har vært stoppet. */
    fun etterStopp(ja: Boolean) {
        Log.i("okart", "vakt etter stopp: ${if (vakt.gaar) if (ja) "går igjen" else "uten forgrunn" else if (vakt.tapt) "tapt" else "ingen vakt"}")
        if (vakt.gaar) return begynn()
        if (vakt.tapt) {
            lyd(Vaktlyd.SLUTT, null)
            slipp("gammel")
        } else avslutt()
    }

    companion object {
        private const val FAST = "vakt"
        private const val ALARM = "vakt-alarm"
        private const val FAST_NR = 11
        private const val ALARM_NR = 12
        private const val PROVE = 13
        private const val BESKJED = 14
        private const val LAAS = 60_000L
        private const val SISTE = 8_000L

        @SuppressLint("StaticFieldLeak") // appens egen, som lever like lenge
        @Volatile
        private var den: VaktMotor? = null

        fun hent(ctx: Context): VaktMotor = den ?: synchronized(this) { den ?: VaktMotor(ctx.applicationContext).also { den = it } }
    }
}

/** Forgrunnstjenesten. Android starter den igjen når den er drept. */
class VaktTjeneste : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val motor = VaktMotor.hent(this)
        val ja = motor.iForgrunnen(this)
        if (intent?.action != START) motor.haand.post { motor.etterStopp(ja) }
        return START_STICKY
    }

    companion object {
        const val START = "start"
        const val OMSTART = "omstart"
    }
}

/** Et trykk på en knapp i varselet, også når telefonen er låst. */
class VaktTrykk : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val svar = intent.action ?: return
        val id = intent.getStringExtra(ID).orEmpty()
        val motor = VaktMotor.hent(ctx)
        motor.haand.post { if (svar == HORTE) motor.horte() else motor.trykk(id, svar) }
    }

    companion object {
        const val ID = "id"
        const val HORTE = "horte"
    }
}

/** Telefonen er slått på igjen, og låst opp én gang. */
class VaktOppstart : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED || !File(ctx.filesDir, VaktLager.NAVN).exists()) return
        ctx.startForegroundService(Intent(ctx, VaktTjeneste::class.java).setAction(VaktTjeneste.OMSTART))
    }
}

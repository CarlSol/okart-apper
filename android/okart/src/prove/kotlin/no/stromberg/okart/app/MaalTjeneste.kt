package no.stromberg.okart.app

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.GnssMeasurement
import android.location.GnssMeasurementRequest
import android.location.GnssMeasurementsEvent
import android.location.GnssStatus
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.LocationRequest
import android.location.OnNmeaMessageListener
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import no.stromberg.okart.posisjon.Grader
import no.stromberg.okart.posisjon.Kilde
import no.stromberg.okart.posisjon.Kjent
import no.stromberg.okart.posisjon.Maaling
import no.stromberg.okart.posisjon.Motor
import no.stromberg.okart.posisjon.Plan
import no.stromberg.okart.posisjon.Ramme
import no.stromberg.okart.posisjon.Sted
import no.stromberg.okart.posisjon.Steg
import no.stromberg.okart.posisjon.Stein
import no.stromberg.okart.posisjon.Steiner
import no.stromberg.okart.posisjon.Tur
import no.stromberg.okart.posisjon.gga
import java.io.File
import java.io.IOException
import java.io.Writer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Logger turen i «Mål nøyaktighet» til en fil på telefonen, med skjermen av eller på. Bare i prøveutgaven.
 * Filen har stedet løperen gikk. Den ligger i appens egen mappe, og sendes ingen steder før løperen selv deler den.
 * Formen på linjene står i Rapport.kt.
 */
class MaalTjeneste : Service() {
    /** Det skjermen viser. */
    class Naa(val steg: Steg?, val nr: Int, val av: Int, val igjen: Long?, val feil: Float?, val alder: Long?, val satellitter: Int)

    private val traad = HandlerThread("maal").apply { start() }
    private val haand = Handler(traad.looper)
    private lateinit var steder: LocationManager
    private lateinit var sensorer: SensorManager
    private var vekker: PowerManager.WakeLock? = null

    // Brukes bare på tråden «maal»
    private var ut: Writer? = null
    private var full: Boolean? = null
    @Volatile private var plan: Plan? = null
    private val motor = Motor()

    @Volatile private var steg = emptyList<Steg>()
    @Volatile private var kjente = emptyList<Kjent>()
    @Volatile private var nr = -1
    @Volatile private var frist: Long? = null
    @Volatile private var sist: Location? = null
    @Volatile private var brukt = 0

    /** Filen turen skrives i. */
    @Volatile var filnavn = ""
        private set

    /** Steinene løperen har pekt ut på turen. Brukes bare på tråden til skjermen. */
    val steiner = Steiner()

    @Volatile private var her: Sted? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        steder = getSystemService(LocationManager::class.java)
        sensorer = getSystemService(SensorManager::class.java)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val v = venter
        venter = null
        if (v == null || naa != null) {
            if (naa == null) stopSelf()
            return START_NOT_STICKY
        }
        iForgrunnen()
        kjente = v.second
        steg = v.first
        naa = this
        haand.post(::begynn)
        return START_NOT_STICKY // blir den stoppet, er turen slutt. Det som er skrevet, kan fortsatt regnes ut
    }

    private fun iForgrunnen() {
        val varsler = getSystemService(NotificationManager::class.java)
        varsler.createNotificationChannel(NotificationChannel(KANAL, "Mål nøyaktighet", NotificationManager.IMPORTANCE_LOW))
        val aapne = PendingIntent.getActivity(this, 0, Intent(this, Maalskjerm::class.java), PendingIntent.FLAG_IMMUTABLE)
        val v = Notification.Builder(this, KANAL).setSmallIcon(R.drawable.varsel).setContentTitle("Målingen går").setContentText("Trykk for å se neste steg.").setContentIntent(aapne).setOngoing(true).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(VARSEL, v, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION) else startForeground(VARSEL, v)
    }

    // ---------- turen ----------
    @SuppressLint("MissingPermission") // skjermen starter ikke målingen før den har lov
    private fun begynn() {
        vekker = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "okart:maal").apply { acquire(5 * 3600_000L) }
        val fil = File(mappe(this), SimpleDateFormat("yyyy-MM-dd HHmmss", Locale.ROOT).format(Date()) + (if (steg.size == 1) LOGG else ".txt"))
        try {
            if (!fil.createNewFile()) return avslutt() // en tur skrives aldri over
            ut = fil.bufferedWriter()
            getSharedPreferences("maal", MODE_PRIVATE).edit().putString("steiner ${fil.name}", Tur.steiner(kjente).joinToString("|")).apply()
            filnavn = fil.name
        } catch (e: IOException) {
            return avslutt()
        }
        skriv("# Laget av O-kart prøve. Filen viser hvor telefonen har vært.")
        skriv("# Version: v3.0.0.1 Platform: ${Build.VERSION.RELEASE} Manufacturer: ${Build.MANUFACTURER} Model: ${Build.MODEL}")
        skriv("# Raw,$RAA")
        skriv("# Fix,Provider,LatitudeDegrees,LongitudeDegrees,AltitudeMeters,SpeedMps,AccuracyMeters,BearingDegrees,UnixTimeMillis,SpeedAccuracyMps,BearingAccuracyDegrees,elapsedRealtimeNanos,VerticalAccuracyMeters,MockLocation,NumberOfUsedSignals")
        okart("start", System.currentTimeMillis(), "${Build.MODEL} Android ${Build.VERSION.RELEASE}".replace(',', ' '))
        for (k in kjente) okart("kjent", k.navn, k.sted.lon, k.sted.lat)
        try {
            be(LocationManager.GPS_PROVIDER, gps)
            if (Build.VERSION.SDK_INT >= 31 && steder.hasProvider(LocationManager.FUSED_PROVIDER)) be(LocationManager.FUSED_PROVIDER, fused)
            steder.registerGnssStatusCallback(satellitter, haand)
            steder.addNmeaListener(nmea, haand)
        } catch (e: SecurityException) {
            return avslutt()
        }
        sensorer.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)?.let { sensorer.registerListener(skritt, it, SensorManager.SENSOR_DELAY_FASTEST, haand) }
        sensorer.getDefaultSensor(Sensor.TYPE_PRESSURE)?.let { sensorer.registerListener(trykk, it, 1_000_000, haand) }
        haand.postDelayed(::tom, 5000)
        ga(0)
    }

    @SuppressLint("MissingPermission")
    private fun be(kilde: String, mottar: LocationListener) {
        if (Build.VERSION.SDK_INT >= 31) {
            val onske = LocationRequest.Builder(1000).setMinUpdateIntervalMillis(1000).setQuality(LocationRequest.QUALITY_HIGH_ACCURACY).build()
            steder.requestLocationUpdates(kilde, onske, { haand.post(it) }, mottar)
        } else {
            steder.requestLocationUpdates(kilde, 1000L, 0f, mottar, traad.looper)
        }
    }

    /** Til steg nummer til. Er det ikke flere, er turen slutt. */
    private fun ga(til: Int) {
        if (ut == null) return
        haand.removeCallbacks(tida)
        steg.getOrNull(nr)?.let {
            ved(it)
            okart("ferdig")
        }
        nr = til
        val s = steg.getOrNull(til) ?: return avslutt()
        raamaaling(s.full)
        okart("oppgave", s.slag, s.navn, if (s.full) 1 else 0)
        ved(s)
        frist = s.sekunder?.let { SystemClock.elapsedRealtime() + it * 1000L }
        s.sekunder?.let { haand.postDelayed(tida, it * 1000L) }
    }

    /** Står løperen ved et kjent punkt, er det et «Jeg står her nå». Det skrives både når han begynner og slutter å stå der. */
    private fun ved(s: Steg) {
        if ((s.slag == "staa" || s.slag == "punkt") && kjente.any { it.navn == s.navn }) okart("her", s.navn)
    }

    private val tida = Runnable {
        getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createOneShot(400, VibrationEffect.DEFAULT_AMPLITUDE))
        if (steg.getOrNull(nr)?.videre != false) ga(nr + 1)
    }

    fun neste() = haand.post { ga(nr + 1) }

    fun her(navn: String) = haand.post { okart("her", navn) }

    /** Bevegelsen fra kameraet. */
    fun kamera(tid: Long, x: Float, y: Float, z: Float, sporer: Boolean) = haand.post { skriv("Okart,$tid,vio,$x,$y,$z,${if (sporer) 1 else 0}") }

    fun tetthet(navn: String, ord: String) = haand.post { okart("tetthet", navn, ord) }

    /** Hvor telefonen er nå, i kartets ramme, og kartet stedene er regnet i. null når det ikke er noen fersk posisjon. */
    fun sted(): Pair<Plan, Sted>? {
        val p = plan ?: return null
        val s = her ?: return null
        return if (SystemClock.elapsedRealtime() - s.tid > 10_000) null else p to s
    }

    /** En stein er pekt ut. ms er hvor lang tid det tok. */
    fun satt(s: Stein, ms: Long) {
        val g = (plan ?: return).fra(s.satt)
        haand.post { okart("satt", s.id, s.gruppe, s.navn, g.lon, g.lat, s.feil, s.hoyde ?: "", s.avstand ?: "", if (s.sikker) 1 else 0, ms) }
        if (s.sted != s.satt) plass(listOf(s), "rettet")
    }

    /** Steiner har fått ny plass på kartet. */
    fun plass(l: List<Stein>, hvordan: String) {
        val p = plan ?: return
        for (s in l) {
            val g = p.fra(s.sted)
            haand.post { okart("plass", s.id, g.lon, g.lat, hvordan) }
        }
    }

    fun kartet(ms: Long, antall: Int) = haand.post { okart("kart", ms, antall) }

    fun slutt() = haand.post(::avslutt)

    fun naa(): Naa {
        val l = sist
        val t = SystemClock.elapsedRealtime()
        return Naa(steg.getOrNull(nr), nr + 1, steg.size, frist?.let { maxOf(0, it - t) }, l?.accuracy, l?.let { t - it.elapsedRealtimeNanos / 1_000_000 }, brukt)
    }

    private fun avslutt() {
        val f = ut
        ut = null
        naa = null
        lukk(f) // først, så alt er på plass om telefonen bruker lang tid på å slippe GPS-en
        slippAlt()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun lukk(f: Writer?) {
        try {
            f?.close()
        } catch (e: IOException) {
            return // full telefon. Det som kom med, kan fortsatt leses
        }
    }

    private fun slippAlt() {
        haand.removeCallbacksAndMessages(null)
        steder.removeUpdates(gps)
        steder.removeUpdates(fused)
        steder.unregisterGnssStatusCallback(satellitter)
        steder.unregisterGnssMeasurementsCallback(raa)
        steder.removeNmeaListener(nmea)
        sensorer.unregisterListener(skritt)
        sensorer.unregisterListener(trykk)
        vekker?.let { if (it.isHeld) it.release() }
        vekker = null
    }

    override fun onDestroy() {
        naa = null
        haand.post {
            lukk(ut)
            ut = null
            slippAlt()
            traad.quitSafely()
        }
        super.onDestroy()
    }

    // ---------- loggen ----------
    private fun okart(vararg d: Any) = skriv("Okart,${SystemClock.elapsedRealtime()},${d.joinToString(",")}")

    private fun skriv(l: String) {
        val f = ut ?: return
        try {
            f.write(l)
            f.write("\n")
        } catch (e: IOException) {
            avslutt() // telefonen er full
        }
    }

    /** Hvert femte sekund kommer alt på plass, så lite går tapt om appen stoppes. */
    private fun tom() {
        try { ut?.flush() } catch (e: IOException) { return avslutt() }
        haand.postDelayed(::tom, 5000)
    }

    // ---------- det telefonen sier ----------
    private abstract class Lytter : LocationListener {
        override fun onProviderDisabled(provider: String) = Unit
        override fun onProviderEnabled(provider: String) = Unit

        @Deprecated("Brukes bare av gamle Android")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }

    private val gps = object : Lytter() {
        override fun onLocationChanged(l: Location) {
            sist = l
            fix("GPS", l)
            val g = Ramme.tilEuref89(Grader(l.longitude, l.latitude), 1970 + l.time / 31_556_952_000.0)
            val p = plan ?: Plan(g).also { plan = it }
            val s = motor.maaling(Maaling(p.til(g), l.accuracy.toDouble(), l.elapsedRealtimeNanos / 1_000_000, Kilde.GPS, if (l.hasSpeed()) l.speed.toDouble() else null, if (l.hasBearing()) l.bearing.toDouble() else null, if (l.hasSpeedAccuracy()) l.speedAccuracyMetersPerSecond.toDouble() else null))
            her = s
            val f = p.fra(s.p)
            okart("filter", f.lon, f.lat, String.format(Locale.ROOT, "%.2f", s.feil), s.kilde.navn)
        }
    }

    private val fused = object : Lytter() {
        override fun onLocationChanged(l: Location) = fix("FLP", l)
    }

    private fun fix(navn: String, l: Location) = skriv(
        "Fix,$navn,${l.latitude},${l.longitude},${l.altitude},${if (l.hasSpeed()) l.speed else ""},${l.accuracy},${if (l.hasBearing()) l.bearing else ""},${l.time},${if (l.hasSpeedAccuracy()) l.speedAccuracyMetersPerSecond else ""}," +
            "${if (l.hasBearingAccuracy()) l.bearingAccuracyDegrees else ""},${l.elapsedRealtimeNanos},${if (l.hasVerticalAccuracy()) l.verticalAccuracyMeters else ""},0,",
    )

    private val satellitter = object : GnssStatus.Callback() {
        override fun onSatelliteStatusChanged(s: GnssStatus) {
            val alle = 0 until s.satelliteCount
            val i = alle.filter { s.usedInFix(it) }
            brukt = i.size
            okart("sat", s.satelliteCount, i.size, i.count { s.hasCarrierFrequencyHz(it) && s.getCarrierFrequencyHz(it) < 1.3e9f }, if (i.isEmpty()) 0 else i.map { s.getCn0DbHz(it) }.average().toInt(), alle.count { s.getConstellationType(it) == GnssStatus.CONSTELLATION_SBAS })
        }
    }

    private val nmea = OnNmeaMessageListener { m, _ -> gga(m)?.let { okart("gga", it.kvalitet, it.hdop ?: "") } }

    private val skritt = object : SensorEventListener {
        override fun onAccuracyChanged(s: Sensor?, n: Int) = Unit
        override fun onSensorChanged(e: SensorEvent) {
            val tid = e.timestamp / 1_000_000
            motor.skritt(tid)
            skriv("Okart,$tid,skritt")
        }
    }

    private val trykk = object : SensorEventListener {
        override fun onAccuracyChanged(s: Sensor?, n: Int) = Unit
        override fun onSensorChanged(e: SensorEvent) = skriv("Okart,${e.timestamp / 1_000_000},trykk,${e.values[0]}")
    }

    /** Full måling: brikken slår ikke av for å spare strøm, og sporer alle satellittene på begge frekvensene. Det samme som «Force full GNSS measurements» i utviklervalgene, men bare så lenge vi ber om det. */
    @SuppressLint("MissingPermission")
    private fun raamaaling(paa: Boolean) {
        if (full == paa) return
        full = paa
        steder.unregisterGnssMeasurementsCallback(raa)
        if (Build.VERSION.SDK_INT >= 31) {
            steder.registerGnssMeasurementsCallback(GnssMeasurementRequest.Builder().setFullTracking(paa).build(), { haand.post(it) }, raa)
        } else if (Build.VERSION.SDK_INT != 30) { // de første utgavene av Android 11 krasjer her
            @Suppress("DEPRECATION")
            steder.registerGnssMeasurementsCallback(raa, haand)
        }
    }

    private val raa = object : GnssMeasurementsEvent.Callback() {
        override fun onGnssMeasurementsReceived(e: GnssMeasurementsEvent) {
            val k = e.clock
            val naa = System.currentTimeMillis()
            val felles = "Raw,$naa,${k.timeNanos},${if (k.hasLeapSecond()) k.leapSecond else ""},${if (k.hasTimeUncertaintyNanos()) k.timeUncertaintyNanos else ""},${if (k.hasFullBiasNanos()) k.fullBiasNanos else ""},${if (k.hasBiasNanos()) k.biasNanos else ""}," +
                "${if (k.hasBiasUncertaintyNanos()) k.biasUncertaintyNanos else ""},${if (k.hasDriftNanosPerSecond()) k.driftNanosPerSecond else ""},${if (k.hasDriftUncertaintyNanosPerSecond()) k.driftUncertaintyNanosPerSecond else ""},${k.hardwareClockDiscontinuityCount},"
            val tid = if (Build.VERSION.SDK_INT >= 29 && k.hasElapsedRealtimeNanos()) k.elapsedRealtimeNanos.toString() else ""
            for (m in e.measurements) skriv(felles + rad(m) + "," + tid)
        }
    }

    @Suppress("DEPRECATION") // bærebølgens fase og antall er tomme på nye telefoner, men hører til formen
    private fun rad(m: GnssMeasurement) = listOf(
        m.svid, m.timeOffsetNanos, m.state, m.receivedSvTimeNanos, m.receivedSvTimeUncertaintyNanos, m.cn0DbHz, m.pseudorangeRateMetersPerSecond, m.pseudorangeRateUncertaintyMetersPerSecond, m.accumulatedDeltaRangeState, m.accumulatedDeltaRangeMeters, m.accumulatedDeltaRangeUncertaintyMeters,
        if (m.hasCarrierFrequencyHz()) m.carrierFrequencyHz else "", "", "", "", m.multipathIndicator, if (m.hasSnrInDb()) m.snrInDb else "", m.constellationType, if (m.hasAutomaticGainControlLevelDb()) m.automaticGainControlLevelDb else "",
        if (Build.VERSION.SDK_INT >= 30 && m.hasBasebandCn0DbHz()) m.basebandCn0DbHz else "",
        if (Build.VERSION.SDK_INT >= 30 && m.hasFullInterSignalBiasNanos()) m.fullInterSignalBiasNanos else "", if (Build.VERSION.SDK_INT >= 30 && m.hasFullInterSignalBiasUncertaintyNanos()) m.fullInterSignalBiasUncertaintyNanos else "",
        if (Build.VERSION.SDK_INT >= 30 && m.hasSatelliteInterSignalBiasNanos()) m.satelliteInterSignalBiasNanos else "", if (Build.VERSION.SDK_INT >= 30 && m.hasSatelliteInterSignalBiasUncertaintyNanos()) m.satelliteInterSignalBiasUncertaintyNanos else "",
        if (Build.VERSION.SDK_INT >= 29 && m.hasCodeType()) m.codeType else "",
    ).joinToString(",")

    companion object {
        /** Målingen som går, eller null. Skjermen og tjenesten er i samme prosess. */
        @Volatile var naa: MaalTjeneste? = null
            private set

        private var venter: Pair<List<Steg>, List<Kjent>>? = null

        fun start(ctx: Context, steg: List<Steg>, kjente: List<Kjent>) {
            venter = steg to kjente
            ctx.startForegroundService(Intent(ctx, MaalTjeneste::class.java))
        }

        /** Slutten på navnet til en logg uten tur. */
        const val LOGG = " logg.txt"

        fun mappe(ctx: Context) = File(ctx.filesDir, "maal").apply { mkdirs() }

        private const val KANAL = "maalnoyaktighet"
        private const val VARSEL = 7701
        private const val RAA = "utcTimeMillis,TimeNanos,LeapSecond,TimeUncertaintyNanos,FullBiasNanos,BiasNanos,BiasUncertaintyNanos,DriftNanosPerSecond,DriftUncertaintyNanosPerSecond,HardwareClockDiscontinuityCount,Svid,TimeOffsetNanos,State,ReceivedSvTimeNanos,ReceivedSvTimeUncertaintyNanos,Cn0DbHz," +
            "PseudorangeRateMetersPerSecond,PseudorangeRateUncertaintyMetersPerSecond,AccumulatedDeltaRangeState,AccumulatedDeltaRangeMeters,AccumulatedDeltaRangeUncertaintyMeters,CarrierFrequencyHz,CarrierCycles,CarrierPhase,CarrierPhaseUncertainty,MultipathIndicator,SnrInDb,ConstellationType,AgcDb,BasebandCn0DbHz," +
            "FullInterSignalBiasNanos,FullInterSignalBiasUncertaintyNanos,SatelliteInterSignalBiasNanos,SatelliteInterSignalBiasUncertaintyNanos,CodeType,ChipsetElapsedRealtimeNanos"
    }
}

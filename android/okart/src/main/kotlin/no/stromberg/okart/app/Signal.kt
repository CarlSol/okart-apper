package no.stromberg.okart.app

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.io.IOException

/**
 * Pip og rist ved postene. Kraftig er det vanlige: i alarmkanalen, på høyeste volum, så det høres med lavt medievolum og med «Ikke forstyrr» når den slipper alarmer gjennom.
 * Volumet settes tilbake etterpå, også når appen ble stoppet midt i.
 * Er hodetelefoner koblet til, går lyden dit på et vanlig nivå, og volumet røres ikke. Høy lyd rett i øret er farlig.
 *
 * spill() varer til lyden er ferdig, så den må aldri kalles fra tråden som tar imot GPS. ny() og stopp() kan kalles fra alle.
 */
class Signal(private val ctx: Context, husk: String = "alarmvolum") {
    private val lyd = ctx.getSystemService(AudioManager::class.java)
    private val rister: Vibrator =
        if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(VibratorManager::class.java).defaultVibrator
        else ctx.getSystemService(Vibrator::class.java)
    private val data by lazy { JSONObject(ctx.assets.open("lyd/varsling.json").use { it.readBytes().decodeToString() }) }
    private val alle by lazy { Varsling.alle(data) }
    private val bolger = HashMap<String, ShortArray>() // bare på tråden til lyden
    private val foer = File(ctx.filesDir, husk) // volumet slik det var, så lenge vi har skrudd det opp

    @Volatile
    private var nummer = 0

    @Volatile
    private var hvorfor = "nytt"

    val valgene by lazy { Valgene(data) }
    private val lager by lazy { Valglager(ctx.filesDir, valgene) }

    /** Det løperen har valgt for lyden og ristingen. */
    val valg: Valg get() = lager.les()

    fun velgLyd(navn: String) = lager.velg(lyd = navn)

    fun velgRisting(navn: String) = lager.velg(risting = navn)

    /** Hvor høyt varselet blir, 0 til 100. */
    val volum: Int
        get() = when {
            hodetelefoner() -> prosent(AudioManager.STREAM_MUSIC)
            ctx.getSystemService(NotificationManager::class.java).currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_NONE -> 0 // «Ikke forstyrr» uten unntak
            else -> valg.lyd.volum
        }

    private fun prosent(kanal: Int) = if (lyd.isStreamMute(kanal)) 0 else lyd.getStreamVolume(kanal) * 100 / lyd.getStreamMaxVolume(kanal)

    fun hodetelefoner(): Boolean = Proveside.hodetelefoner(ctx) || lyd.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { it.type in I_ORET }

    /** Så mye lyden i hodetelefoner må dempes når løperen har skrudd dem høyt. */
    fun demping(): Float {
        val m = AudioManager.STREAM_MUSIC
        if (Build.VERSION.SDK_INT < 28) return minOf(1f, VANLIG * lyd.getStreamMaxVolume(m) / maxOf(1, lyd.getStreamVolume(m)))
        val ut = AudioDeviceInfo.TYPE_WIRED_HEADPHONES
        return Varsling.demping(lyd.getStreamVolumeDb(m, lyd.getStreamVolume(m), ut), lyd.getStreamVolumeDb(m, (lyd.getStreamMaxVolume(m) * VANLIG).toInt(), ut))
    }

    // ---------- begynne og slutte ----------
    /** Gir nummeret til et nytt varsel. Det som går, slutter. */
    @Synchronized
    fun ny(): Int {
        hvorfor = "nytt"
        return ++nummer
    }

    /** Løperen er kommet videre, eller har trykket. */
    @Synchronized
    fun stopp(grunn: String) {
        hvorfor = grunn
        nummer++
    }

    /** Lager lydene før løperen trenger dem, så det første pipet ikke kommer for sent. */
    fun gjorKlar() {
        for (navn in listOf("post", "feil", "mål")) bolge(navn, hodetelefoner())
    }

    /** Ble appen stoppet mens volumet var skrudd opp, settes det tilbake nå. */
    fun senk() {
        val v = try { if (foer.exists()) foer.readText().toIntOrNull() else return } catch (e: IOException) { null }
        if (v != null) still(v)
        if (v == null || lyd.getStreamVolume(AudioManager.STREAM_ALARM) == v) foer.delete() // slår løperen på helt stille «Ikke forstyrr» midt i, tar ikke telefonen imot. Da prøver vi igjen neste gang
    }

    /** Alarmen til et vanlig volum, når den er lavere. Med hodetelefoner røres den ikke. */
    fun hevTilVanlig() {
        if (!hodetelefoner()) hev(kotlin.math.ceil(lyd.getStreamMaxVolume(AudioManager.STREAM_ALARM) * VANLIG).toInt())
    }

    /** Alarmen på høyeste volum. senk() setter den tilbake. */
    fun hevHelt() = hev()

    private fun hev(mest: Int = lyd.getStreamMaxVolume(AudioManager.STREAM_ALARM)) {
        val naa = lyd.getStreamVolume(AudioManager.STREAM_ALARM)
        if (naa >= mest) return
        try {
            if (!foer.exists()) foer.writeText(naa.toString()) // først, så det kan settes tilbake om appen stoppes nå
        } catch (e: IOException) {
            return // full telefon. Da rører vi ikke volumet
        }
        still(mest)
    }

    private fun still(v: Int) = try {
        lyd.setStreamVolume(AudioManager.STREAM_ALARM, v, 0)
    } catch (e: SecurityException) {
        Log.i("okart", "signal volumet kan ikke endres") // noen telefoner sier nei under «Ikke forstyrr»
    }

    /** Tonene er de samme på alle trinnene, så løperen kjenner dem igjen. */
    private fun bolge(navn: String, iOret: Boolean): ShortArray = bolger.getOrPut("$navn $iOret") {
        val v = alle.getValue("kraftig").getValue(navn)
        v.bolge(if (iOret) minOf(v.styrke, Varsling.I_ORET) else v.styrke)
    }

    // ---------- selve varselet ----------
    enum class Bare { LYD, RISTING }

    /** Så mange ms etter at varselet begynte, kommer det én gang til. null når det bare kommer én gang. */
    fun igjen(navn: String): Long? = alle.getValue("kraftig").getValue(navn).igjen?.toLong()

    /** svar får vite om lyden går og kan høres, når det har vart i et øyeblikk. bare: spill bare lyden, eller bare ristingen. igjen: det kommer for andre gang. */
    fun spill(nr: Int, navn: String, enRunde: Boolean = false, bare: Bare? = null, igjen: Boolean = false, svar: (Boolean) -> Unit = {}) {
        if (nr != nummer) return svar(false)
        val valg = valg
        val v = alle.getValue("kraftig").getValue(navn)
        val medLyd = v.toner.isNotEmpty() && bare != Bare.RISTING
        val monster = valg.risting.monster?.takeIf { bare != Bare.LYD }?.let { alle.getValue(it).getValue(navn).monster }
        val runder = if (enRunde) 1 else v.runder
        val laast = object : BroadcastReceiver() {
            override fun onReceive(c: Context, i: Intent) = stopp("åpnet")
        }
        val fra = SystemClock.elapsedRealtime()
        var ristet = false
        var spilt = !medLyd
        var volum = 0
        var kanal = "ingen"
        var svart = false
        ctx.registerReceiver(laast, IntentFilter(Intent.ACTION_USER_PRESENT))
        var spor: Spor? = null
        try {
            runde@ for (r in 0 until runder) {
                if (nr != nummer) break
                val iOret = hodetelefoner()
                if (medLyd && spor?.iOret != iOret) {
                    spor?.slutt()
                    spor = aapne(iOret, valg.lyd.demping(iOret))
                }
                val s = spor
                if (s != null) {
                    kanal = if (s.alarm) "alarm" else "hode"
                    volum = prosent(if (s.alarm) AudioManager.STREAM_ALARM else AudioManager.STREAM_MUSIC)
                }
                if (monster != null && (r == 0 && !igjen || valg.risting.gjenta) && rist(monster, valg.risting.kraft)) ristet = true
                val lyden = if (s == null) null else bolge(navn, iOret)
                for (del in 0 until (v.runde + BIT - 1) / BIT) {
                    if (nr != nummer) break@runde
                    if (del % 2 == 1 && hodetelefoner() != iOret) continue@runde // satt i eller tatt ut nå. Neste runde går riktig vei
                    if (s != null && s.lydknapp()) {
                        stopp("lydknapp")
                        break@runde
                    }
                    if (s == null || lyden == null || !s.skriv(lyden, del)) Thread.sleep(BIT.toLong())
                    if (s != null && s.kommet > 0) spilt = true
                    if (!svart && del == 4) {
                        svart = true
                        svar(spilt && volum > 0)
                    }
                }
            }
            if (nr == nummer) spor?.tom { nr != nummer }
        } finally {
            spor?.slutt()
            if (nr != nummer && hvorfor != "nytt") rister.cancel()
            ctx.unregisterReceiver(laast)
            if (!svart) svar(spilt && volum > 0)
            val slutt = if (nr == nummer) "tid" else hvorfor
            Log.i("okart", "signal $navn spilt=$spilt ristet=$ristet volum=$volum kanal=$kanal slutt=$slutt sek=${(SystemClock.elapsedRealtime() - fra) / 100 / 10.0} lyd=${valg.lyd.navn} risting=${valg.risting.navn}") // aldri hvor eller hvem
        }
    }

    /** Veien ut av høyttaleren. null når telefonen ikke vil lage lyd. Da rister den bare. */
    private fun aapne(iOret: Boolean, demping: Float): Spor? = try {
        Spor(iOret, demping)
    } catch (e: RuntimeException) {
        if (!iOret) senk()
        null
    }

    private inner class Spor(val iOret: Boolean, trinn: Float) {
        val alarm = !iOret // i høyttaleren er det alltid alarmkanalen på høyeste volum, og trinnet demper. Slik blir det likt på alle telefoner
        private val bruk = AudioAttributes.Builder().setUsage(if (alarm) AudioAttributes.USAGE_ALARM else AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        private val be = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(bruk).build()
        private val format = AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(Varsling.HZ).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build()
        private val spor = AudioTrack.Builder().setAudioAttributes(bruk).setAudioFormat(format).setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(maxOf(Varsling.HZ * 2 / 5, AudioTrack.getMinBufferSize(Varsling.HZ, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT))).build()
        private var skrevet = 0
        private val volum: Int
        private val media = lyd.getStreamVolume(AudioManager.STREAM_MUSIC)

        init {
            if (alarm) hev()
            volum = lyd.getStreamVolume(AudioManager.STREAM_ALARM)
            spor.setVolume(if (iOret) trinn * demping() else trinn)
            lyd.requestAudioFocus(be)
            spor.play()
        }

        val kommet: Int get() = spor.playbackHeadPosition

        /** Løperen trykket på knappen på siden. Det har samme mening som et trykk på skjermen. De fleste telefoner endrer da medievolumet, også mens en alarm går. */
        fun lydknapp() = alarm && (lyd.getStreamVolume(AudioManager.STREAM_ALARM) < volum || lyd.getStreamVolume(AudioManager.STREAM_MUSIC) != media)

        /** Venter til det er plass. */
        fun skriv(b: ShortArray, del: Int): Boolean {
            val fra = del * BIT * (Varsling.HZ / 100) / 10
            val antall = minOf(BIT * (Varsling.HZ / 100) / 10, b.size - fra)
            if (antall <= 0) return true
            val n = spor.write(b, fra, antall)
            if (n > 0) skrevet += n
            return n > 0
        }

        /** Venter til det siste er ute av høyttaleren. */
        fun tom(avbrutt: () -> Boolean) {
            val frist = SystemClock.elapsedRealtime() + 1500
            while (kommet < skrevet && SystemClock.elapsedRealtime() < frist && !avbrutt()) Thread.sleep(20)
        }

        fun slutt() {
            try {
                spor.pause()
                spor.flush()
            } catch (e: IllegalStateException) {
                Log.i("okart", "signal lyden var alt slutt")
            } finally {
                spor.release()
                lyd.abandonAudioFocusRequest(be)
                if (alarm) senk()
            }
        }
    }

    // ---------- risting ----------
    /** Ett mønster med risting og stille annenhver gang, som begynner med risting. */
    fun rist(monster: List<Long>): Boolean = rist((listOf(0L) + monster).toLongArray(), 255)

    fun stans() = rister.cancel()

    /** Merket som alarm: den typen er lov også fra bakgrunnen og i strømsparing. styrke er 1 til 255. */
    @Suppress("DEPRECATION") // den gamle måten er den eneste før Android 13
    private fun rist(monster: LongArray, styrke: Int): Boolean {
        if (!rister.hasVibrator()) return false
        return try {
            val rist = VibrationEffect.createWaveform(monster, IntArray(monster.size) { if (it % 2 == 1) styrke else 0 }, -1)
            if (Build.VERSION.SDK_INT >= 33) rister.vibrate(rist, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            else rister.vibrate(rist, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            true
        } catch (e: RuntimeException) {
            false
        }
    }

    companion object {
        /** Så lenge kan et varsel vare, i ms, med litt å gå på. */
        const val LENGST = 11_000L
        private const val BIT = 100 // ms lyd om gangen. Så fort kan det stoppes
        private const val VANLIG = 0.6f // av fullt volum

        /** Et bluetooth-anlegg i bilen ser likt ut. Da er det bedre å være forsiktig. */
        private val I_ORET = setOf(
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_HEARING_AID, AudioDeviceInfo.TYPE_BLE_HEADSET,
        )
    }
}

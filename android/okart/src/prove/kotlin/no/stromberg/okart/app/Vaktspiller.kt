package no.stromberg.okart.app

import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.SystemClock
import android.util.Log
import org.json.JSONObject
import java.util.concurrent.Executors

/**
 * Lyden og ristingen til vakten: alltid i alarmkanalen på høyeste volum, uansett hva løperen har valgt for postene. Volumet settes tilbake etterpå.
 * Med hodetelefoner går den både i høyttaleren og, på et vanlig nivå, i øret. Telefonen kan ligge i sekken mens treneren hører musikk, eller hodetelefonene kan ligge i lomma.
 */
class Vaktspiller(private val ctx: Context, private val stoppet: () -> Unit) {
    private val lyd = ctx.getSystemService(AudioManager::class.java)
    private val signal = Signal(ctx, "vaktvolum")
    private val data by lazy { Varsling.alle(JSONObject(ctx.assets.open("lyd/vakt.json").use { it.readBytes().decodeToString() })).getValue("kraftig") }
    private val traad = Executors.newSingleThreadExecutor()

    @Volatile
    private var nummer = 0

    /** Ble appen stoppet midt i en alarm, settes volumet tilbake. */
    fun senk() = traad.execute { signal.senk() }

    fun stopp() {
        nummer++
        signal.stans()
    }

    /** «ja», eller «lydlos» når telefonen stenger alarmer. På Android 8 til 10 sier ikke telefonen om alarmer er med i «Ikke forstyrr», og da er det prøvealarmen som viser det. */
    fun hores(): String {
        val v = ctx.getSystemService(NotificationManager::class.java)
        val stengt = when (v.currentInterruptionFilter) {
            NotificationManager.INTERRUPTION_FILTER_NONE -> true
            NotificationManager.INTERRUPTION_FILTER_PRIORITY -> Build.VERSION.SDK_INT >= 30 && try { v.consolidatedNotificationPolicy.priorityCategories and NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS == 0 } catch (e: SecurityException) { false }
            else -> false
        }
        return if (stengt) "lydlos" else "ja"
    }

    /** hort kalles når lyden går i høyttaleren og telefonen slipper den gjennom. */
    fun spill(hva: Vaktlyd, hort: () -> Unit) {
        val nr = ++nummer
        traad.execute { if (nr == nummer) gaa(nr, hva, hort) }
    }

    private fun gaa(nr: Int, hva: Vaktlyd, hort: () -> Unit) {
        val v = data.getValue(hva.name.lowercase())
        val iOret = signal.hodetelefoner()
        var ut: AudioTrack? = null
        var oret: AudioTrack? = null
        var spilt = false
        var volum = 0
        var slutt = "tid"
        val fra = SystemClock.elapsedRealtime()
        try {
            signal.hevHelt()
            volum = lyd.getStreamVolume(AudioManager.STREAM_ALARM)
            val media = lyd.getStreamVolume(AudioManager.STREAM_MUSIC)
            ut = lag(v, AudioAttributes.USAGE_ALARM, v.styrke)
            if (iOret) {
                ut?.preferredDevice = lyd.getDevices(AudioManager.GET_DEVICES_OUTPUTS).find { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER } // aldri på full styrke rett i øret
                oret = lag(v, AudioAttributes.USAGE_MEDIA, Varsling.I_ORET)?.apply { setVolume(signal.demping()) }
            }
            ut?.play()
            oret?.play()
            var ristet = -1
            while (nr == nummer) {
                val gaatt = SystemClock.elapsedRealtime() - fra
                if (gaatt >= v.ms) break
                val runde = (gaatt / v.runde).toInt()
                if (runde != ristet) {
                    ristet = runde
                    signal.rist(v.monster.drop(1))
                }
                if (!spilt && gaatt >= 300 && (ut?.playbackHeadPosition ?: 0) > 0) {
                    spilt = true
                    if (volum > 0 && hores() == "ja") {
                        Log.i("okart", "vaktlyd ${hva.name.lowercase()} hørt")
                        hort()
                    }
                }
                // Knappen på siden av telefonen. De fleste endrer medievolumet, også mens en alarm går
                if (gaatt > 300 && (lyd.getStreamVolume(AudioManager.STREAM_ALARM) < volum || lyd.getStreamVolume(AudioManager.STREAM_MUSIC) != media)) {
                    slutt = "lydknapp"
                    nummer++
                    signal.stans()
                    stoppet()
                    break
                }
                Thread.sleep(50)
            }
            if (nr != nummer && slutt == "tid") slutt = "stoppet"
        } catch (e: RuntimeException) {
            slutt = e.javaClass.simpleName
        } finally {
            ut?.release()
            oret?.release()
            signal.senk()
            Log.i("okart", "vaktlyd ${hva.name.lowercase()} spilt=$spilt volum=$volum hodetelefoner=$iOret hores=${hores()} slutt=$slutt ms=${SystemClock.elapsedRealtime() - fra}") // aldri hvem
        }
    }

    private fun lag(v: Varsling, bruk: Int, styrke: Double): AudioTrack? = try {
        val b = v.bolge(styrke)
        AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(bruk).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(Varsling.HZ).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(b.size * 2).build().apply {
                write(b, 0, b.size)
                if (v.runder > 1) setLoopPoints(0, b.size, v.runder - 1)
            }
    } catch (e: RuntimeException) {
        Log.i("okart", "vaktlyd nei: ${e.javaClass.simpleName}")
        null
    }
}

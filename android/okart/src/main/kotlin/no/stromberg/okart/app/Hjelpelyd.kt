package no.stromberg.okart.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Handler
import android.os.HandlerThread
import android.util.Log

/**
 * Pipene mens hjelpeknappen holdes inne, og lydene for «sendt» og «ikke sendt». Lyden er bare til hjelp: går den ikke, virker alt likevel.
 * Den går i alarmkanalen, så den høres med lavt medievolum. foran(sann) stopper varslene fra løpet og løfter alarmen til et vanlig volum, og foran(usann) setter alt tilbake.
 */
class Hjelpelyd(ctx: Context, private val tall: Hjelpetall, private val foran: (Boolean) -> Unit) {
    private val signal = Signal(ctx)
    private val traad = HandlerThread("hjelpelyd").apply { start() }
    private val haand = Handler(traad.looper)
    private val bolger = HashMap<String, ShortArray>() // bare på tråden til lyden
    private var spor: AudioTrack? = null // bare på tråden til lyden
    private var navnet = ""

    @Volatile
    private var nummer = 0

    fun begynn() = foran(true)

    /** Ett pip, eller en hel lyd. En ny tar plassen til den forrige. */
    fun spill(navn: String) {
        val nr = ++nummer
        val l = tall.lyd(navn)
        signal.rist(l.rist)
        haand.post {
            rydd()
            if (nr == nummer) lag(navn, l.lyd)
        }
    }

    /** «Sendt» eller «ikke sendt». Varslene fra løpet venter til den er ferdig. */
    fun svar(navn: String) {
        foran(true)
        spill(navn)
        haand.postDelayed({ rydd(); foran(false) }, tall.lyd(navn).lyd.ms + 300L)
    }

    /** Stopper med en gang. */
    fun stopp() {
        nummer++
        signal.stans()
        haand.post { rydd() }
        foran(false)
    }

    fun lukk() {
        stopp()
        traad.quitSafely()
    }

    private fun lag(navn: String, v: Varsling) = try {
        val iOret = signal.hodetelefoner()
        val b = bolger.getOrPut("$navn $iOret") { v.bolge(if (iOret) minOf(v.styrke, Varsling.I_ORET) else v.styrke) }
        val s = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(if (iOret) AudioAttributes.USAGE_MEDIA else AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(Varsling.HZ).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(b.size * 2).build()
        spor = s
        navnet = navn
        s.write(b, 0, b.size)
        if (iOret) s.setVolume(signal.demping())
        s.play()
    } catch (e: RuntimeException) {
        Log.i("okart", "hjelpelyd nei: ${e.javaClass.simpleName}")
    }

    private fun rydd() {
        val s = spor ?: return
        spor = null
        val spilt = try { s.playbackHeadPosition > 0 } catch (e: IllegalStateException) { false }
        s.release()
        Log.i("okart", "hjelpelyd $navnet spilt=$spilt")
    }
}

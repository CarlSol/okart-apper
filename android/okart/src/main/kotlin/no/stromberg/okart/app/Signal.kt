package no.stromberg.okart.app

import android.content.Context
import android.media.AudioAttributes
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
import java.io.IOException

/** Ristingen til hver lyd, i ms med risting og stille annenhver gang. Den samme som under «lyder» i felles/bro/bro.json. */
val RIST: Map<String, List<Long>> = mapOf(
    "start" to listOf(300),
    "post" to listOf(250, 100, 250),
    "mål" to listOf(200, 80, 200, 80, 200, 80, 800),
    "feil" to listOf(600),
    "borte" to listOf(800), // bare risting
)
private val FIL = mapOf("start" to "start", "post" to "post", "mål" to "maal", "feil" to "feil")

/** Hvor mange byte det er før selve lyden i filene fra felles/lyd/lag-lyd.mjs. */
private const val HODE = 44
private const val HZ = 44_100

/** Pip og rist, slik måleappen viste at det virker med skjermen av. spill() venter til lyden er ferdig, så den må aldri kalles fra tråden som tar imot GPS. */
class Signal(private val ctx: Context) {
    private val lyd = ctx.getSystemService(AudioManager::class.java)
    private val rister: Vibrator =
        if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(VibratorManager::class.java).defaultVibrator
        else ctx.getSystemService(Vibrator::class.java)

    /** Lyden for medier, 0 til 100. */
    val volum: Int
        get() = if (lyd.isStreamMute(AudioManager.STREAM_MUSIC)) 0 else lyd.getStreamVolume(AudioManager.STREAM_MUSIC) * 100 / lyd.getStreamMaxVolume(AudioManager.STREAM_MUSIC)

    /** Gir om hele lyden gikk ut av appen. */
    fun spill(navn: String): Boolean {
        val ristet = rist(RIST.getValue(navn))
        val fil = FIL[navn]
        val spilt = if (fil == null) false else pip(fil)
        Log.i("okart", "signal $navn spilt=$spilt ristet=$ristet volum=$volum") // aldri hvor eller hvem
        return spilt
    }

    private fun pip(fil: String): Boolean {
        val bruk = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        val be = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(bruk).build()
        try {
            val bolge = ctx.assets.open("lyd/$fil.wav").use { it.readBytes() }
            val prover = (bolge.size - HODE) / 2
            lyd.requestAudioFocus(be)
            val spor = AudioTrack.Builder()
                .setAudioAttributes(bruk)
                .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(HZ).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(prover * 2)
                .build()
            try {
                spor.write(bolge, HODE, prover * 2)
                spor.play()
                val nok = prover * 95 / 100
                val frist = SystemClock.elapsedRealtime() + prover * 1000L / HZ + 2000
                var kommet = 0
                while (kommet < nok && SystemClock.elapsedRealtime() < frist) {
                    Thread.sleep(20)
                    kommet = maxOf(kommet, spor.playbackHeadPosition)
                }
                Thread.sleep(150) // det siste ligger fortsatt i høyttaleren
                return kommet >= nok
            } finally {
                spor.release()
            }
        } catch (e: IOException) {
            return false
        } catch (e: RuntimeException) {
            return false // telefonen ville ikke lage lyden. Løpet går videre
        } finally {
            lyd.abandonAudioFocusRequest(be)
        }
    }

    /** Merket som alarm: den typen er lov også fra bakgrunnen og i strømsparing. */
    @Suppress("DEPRECATION") // den gamle måten er den eneste før Android 13
    fun rist(monster: List<Long>): Boolean {
        if (!rister.hasVibrator()) return false
        val rist = VibrationEffect.createWaveform((listOf(0L) + monster).toLongArray(), -1) // Android begynner med stillhet
        return try {
            if (Build.VERSION.SDK_INT >= 33) rister.vibrate(rist, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            else rister.vibrate(rist, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            true
        } catch (e: RuntimeException) {
            false
        }
    }
}

package no.stromberg.okart.maal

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
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/** Pip og rist. spill() venter til lyden er ferdig, så den må ikke kalles fra tråden som tar imot GPS. */
class Signal(ctx: Context) {
    private val lyd = ctx.getSystemService(AudioManager::class.java)
    private val rister: Vibrator =
        if (Build.VERSION.SDK_INT >= 31) ctx.getSystemService(VibratorManager::class.java).defaultVibrator
        else ctx.getSystemService(Vibrator::class.java)

    /** toner: [frekvens, millisekunder]. Frekvens 0 er stille. rist: millisekunder stille og rist, annenhver gang. */
    class Slag(val toner: List<Pair<Int, Int>>, val rist: LongArray)

    /**
     * Hva telefonen sier om signalet.
     * spilt: hele lyden gikk ut av appen. fikkLyd: Android ga appen lov til å bruke lyden. Fra Android 17 blir lyd fra bakgrunnen stum uten feilmelding, og da får den nei her.
     * ut: hva slags høyttaler lyden gikk til (AudioDeviceInfo). Om noen hørte den, må løperen svare på.
     */
    class Utfall(val spilt: Boolean, val fikkLyd: Boolean, val ristet: Boolean, val volum: Int, val maks: Int, val ut: Int)

    val volum: Int get() = if (lyd.isStreamMute(AudioManager.STREAM_MUSIC)) 0 else lyd.getStreamVolume(AudioManager.STREAM_MUSIC)
    val maks: Int get() = lyd.getStreamMaxVolume(AudioManager.STREAM_MUSIC)

    fun spill(slag: Slag): Utfall {
        val bruk = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        val be = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK).setAudioAttributes(bruk).build()
        val lov = try { lyd.requestAudioFocus(be) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED } catch (e: RuntimeException) { false }
        val ristet = rist(slag.rist)
        var spilt = false
        var ut = 0
        try {
            val lydbolge = lag(slag.toner)
            val spor = AudioTrack.Builder()
                .setAudioAttributes(bruk)
                .setAudioFormat(AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(HZ).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(lydbolge.size * 2)
                .build()
            try {
                spor.write(lydbolge, 0, lydbolge.size)
                spor.play()
                val frist = SystemClock.elapsedRealtime() + lydbolge.size * 1000L / HZ + 2000
                var kommet = 0
                while (kommet < lydbolge.size * 95 / 100 && SystemClock.elapsedRealtime() < frist) {
                    Thread.sleep(20)
                    kommet = maxOf(kommet, spor.playbackHeadPosition)
                    ut = spor.routedDevice?.type ?: ut
                }
                spilt = kommet >= lydbolge.size * 95 / 100
                Thread.sleep(150) // det siste ligger fortsatt i høyttaleren
            } finally {
                spor.release()
            }
        } catch (e: RuntimeException) {
            spilt = false // telefonen ville ikke lage lyden. Det skal stå i målingen, ikke stoppe den
        }
        lyd.abandonAudioFocusRequest(be)
        return Utfall(spilt, lov, ristet, volum, maks, ut)
    }

    /** Merket som alarm: den typen er lov også fra bakgrunnen og i strømsparing. */
    @Suppress("DEPRECATION") // den gamle måten er den eneste før Android 13
    private fun rist(monster: LongArray): Boolean {
        if (!rister.hasVibrator()) return false
        val rist = VibrationEffect.createWaveform(monster, -1)
        return try {
            if (Build.VERSION.SDK_INT >= 33) rister.vibrate(rist, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            else rister.vibrate(rist, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            true
        } catch (e: RuntimeException) {
            false
        }
    }

    /** Firkantbølge, fordi den høres bedre enn en ren tone fra en liten høyttaler. Kantene er myke, så det ikke knepper. */
    private fun lag(toner: List<Pair<Int, Int>>): ShortArray {
        val ut = ShortArray(toner.sumOf { it.second } * HZ / 1000)
        var i = 0
        for ((hz, ms) in toner) {
            val lengde = min(ms * HZ / 1000, ut.size - i)
            for (k in 0 until lengde) {
                val kant = min(1.0, min(k, lengde - k) / (HZ * 0.008))
                val bolge = if (hz == 0) 0.0 else if (sin(2 * PI * hz * k / HZ) >= 0) 1.0 else -1.0
                ut[i++] = (bolge * kant * 0.6 * Short.MAX_VALUE).toInt().toShort()
            }
        }
        return ut
    }

    companion object {
        private const val HZ = 44_100

        // Tonene er de samme som i O-kart
        /** Målingen er i gang: ett langt pip. */
        val START = Slag(listOf(1400 to 500), longArrayOf(0, 500))

        /** Hvert femte minutt: to pip oppover og to rist, som når en post er tatt. */
        val POST = Slag(listOf(1900 to 160, 0 to 60, 2500 to 300), longArrayOf(0, 250, 100, 250))

        /** Timen er over: fire pip oppover og fire rist, som i mål. */
        val SLUTT = Slag(listOf(1500 to 150, 0 to 60, 1900 to 150, 0 to 60, 2300 to 150, 0 to 60, 3000 to 700), longArrayOf(0, 200, 80, 200, 80, 200, 80, 800))
    }
}

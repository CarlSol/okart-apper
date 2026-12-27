package no.stromberg.okart.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.SystemClock
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.UnavailableException
import kotlin.concurrent.thread

/**
 * Bevegelsen til telefonen, målt av ARCore med kameraet og sensorene. Bare i prøveutgaven.
 * Bare hvor telefonen har flyttet seg, blir skrevet ned. Ingen bilder og ingen dybde lagres, og skytjenestene (Cloud Anchors og Geospatial) er av.
 * Kameraet må være framme og skjermen på. Når skjermen går av, stopper det.
 */
class Kamera(private val skjerm: Activity, private val nytt: (tid: Long, x: Float, y: Float, z: Float, sporer: Boolean) -> Unit) {
    @Volatile private var gaar = true

    /** Det skjermen skal si. */
    @Volatile var status = "Kameraet starter …"
        private set

    @Volatile var ferdig = false
        private set

    private val arbeid = thread(name = "kamera") {
        try {
            folg()
        } catch (e: UnavailableException) {
            status = "ARCore virker ikke på denne telefonen."
        } catch (e: CameraNotAvailableException) {
            status = "Kameraet er opptatt. Lukk andre apper som bruker det."
        } catch (e: RuntimeException) {
            status = "Kameraet stoppet."
        } finally {
            ferdig = true
        }
    }

    fun slutt() {
        gaar = false
        arbeid.join(2000) // kameraet må være sluppet før skjermen blir borte
    }

    private fun folg() {
        // ARCore legger bildet i en tekstur, så det trengs en liten flate å tegne på. Den vises aldri
        val vis = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        EGL14.eglInitialize(vis, IntArray(1), 0, IntArray(1), 0)
        val valg = arrayOfNulls<EGLConfig>(1)
        EGL14.eglChooseConfig(vis, intArrayOf(EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT, EGL14.EGL_NONE), 0, valg, 0, 1, IntArray(1), 0)
        val ctx = EGL14.eglCreateContext(vis, valg[0], EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0)
        val flate = EGL14.eglCreatePbufferSurface(vis, valg[0], intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0)
        var okt: Session? = null
        try {
            EGL14.eglMakeCurrent(vis, flate, flate, ctx)
            val tekstur = IntArray(1)
            GLES20.glGenTextures(1, tekstur, 0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, tekstur[0])
            val s = Session(skjerm)
            okt = s
            s.configure(
                Config(s).apply {
                    updateMode = Config.UpdateMode.BLOCKING
                    planeFindingMode = Config.PlaneFindingMode.DISABLED
                    lightEstimationMode = Config.LightEstimationMode.DISABLED
                    depthMode = Config.DepthMode.DISABLED
                    cloudAnchorMode = Config.CloudAnchorMode.DISABLED
                    geospatialMode = Config.GeospatialMode.DISABLED
                },
            )
            s.setCameraTextureName(tekstur[0])
            s.resume()
            var sist = 0L
            while (gaar) {
                val k = s.update().camera
                val tid = SystemClock.elapsedRealtime()
                if (tid - sist < HVERT) continue
                sist = tid
                val sporer = k.trackingState == TrackingState.TRACKING
                status = if (sporer) "Kameraet følger med." else "Kameraet har mistet tråden. Hold det rolig, og pek det mot bakken et stykke foran deg."
                nytt(tid, k.pose.tx(), k.pose.ty(), k.pose.tz(), sporer)
            }
            s.pause()
        } finally {
            okt?.close()
            EGL14.eglMakeCurrent(vis, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(vis, flate)
            EGL14.eglDestroyContext(vis, ctx)
        }
    }

    enum class Klar { JA, HENTES, NEI }

    companion object {
        private const val HVERT = 200L // ms

        /** Er ARCore på telefonen? spor: Google Play kan spørre om å hente det. Skjermen må da prøve igjen når den kommer tilbake. */
        fun klar(skjerm: Activity, spor: Boolean): Klar {
            val ar = ArCoreApk.getInstance()
            val finnes = ar.checkAvailability(skjerm)
            if (finnes.isUnsupported) return Klar.NEI
            // Uten Google Play krasjer hentingen til ARCore hele appen
            if (finnes != ArCoreApk.Availability.SUPPORTED_INSTALLED && Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=com.google.ar.core")).resolveActivity(skjerm.packageManager) == null) return Klar.NEI
            return try {
                if (ar.requestInstall(skjerm, spor) == ArCoreApk.InstallStatus.INSTALLED) Klar.JA else Klar.HENTES
            } catch (e: UnavailableException) {
                Klar.NEI
            }
        }
    }
}

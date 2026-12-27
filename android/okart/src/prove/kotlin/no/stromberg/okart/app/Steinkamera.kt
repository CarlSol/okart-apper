package no.stromberg.okart.app

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.google.ar.core.Camera
import com.google.ar.core.Config
import com.google.ar.core.Coordinates2d
import com.google.ar.core.DepthPoint
import com.google.ar.core.Frame
import com.google.ar.core.Plane
import com.google.ar.core.Point
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.UnavailableException
import no.stromberg.okart.posisjon.Funn
import no.stromberg.okart.posisjon.Innretting
import no.stromberg.okart.posisjon.Kompass
import no.stromberg.okart.posisjon.Punkt
import no.stromberg.okart.posisjon.Rom
import no.stromberg.okart.posisjon.Sikte
import no.stromberg.okart.posisjon.Sted
import no.stromberg.okart.posisjon.Tur
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.Locale
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.hypot
import kotlin.math.max

/**
 * Pek ut steiner: løperen trykker på foten og så på toppen av steinen i bildet, og telefonen regner ut hvor den er og hvor høy den er. Ingen modell gjetter hva som er en stein.
 * Ingen bilder lagres. Bare i prøveutgaven.
 */
class Steinkamera : Activity(), GLSurfaceView.Renderer, SensorEventListener {
    private lateinit var flate: GLSurfaceView
    private lateinit var tekst: TextView
    private lateinit var knapper: LinearLayout
    private var okt: Session? = null
    private var spurt = false
    private var gruppe = 0
    private var fra = 0L // da løperen begynte å peke på denne steinen

    // Brukes bare på tråden som tegner
    private var tekstur = 0
    private var program = 0
    private val hjorner = floats(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)
    private val bilde = floats(0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f)
    private var bredde = 1
    private var hoyde = 1
    private var bunn: Pair<Rom, Rom?>? = null // retningen til foten, og stedet telefonen fant der
    private var bunnFra: Rom? = null

    @Volatile private var trykk: Pair<Float, Float>? = null
    @Volatile private var kompasset: Punkt? = null
    @Volatile private var misvisning = 0.0
    @Volatile private var venter = Venter.FOT
    private var kompass = Kompass()

    /** Der telefonen var da kameraet startet, i begge kart. Alt fra samme sted får da den samme feilen, og kan flyttes likt. */
    private var start: Pair<Sted, Rom>? = null
    private var tapt = false

    private enum class Venter { FOT, TOPP, SVAR }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        flate = GLSurfaceView(this).apply {
            preserveEGLContextOnPause = true
            setEGLContextClientVersion(2)
            setRenderer(this@Steinkamera)
            setOnTouchListener { v, e ->
                if (e.actionMasked == MotionEvent.ACTION_UP) {
                    v.performClick()
                    if (venter != Venter.SVAR) trykk = e.x to e.y
                }
                true
            }
        }
        tekst = TextView(this).apply {
            textSize = 20f
            setTypeface(typeface, Typeface.BOLD)
            setTextColor(Color.WHITE)
            setBackgroundColor(Color.argb(200, 27, 26, 22))
            setPadding(dp(16), dp(16), dp(16), dp(16))
        }
        knapper = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val ramme = FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            addView(flate, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(tekst, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.TOP))
            addView(knapper, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM))
        }
        ramme.setOnApplyWindowInsetsListener { v, i ->
            if (Build.VERSION.SDK_INT >= 30) i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()).let { v.setPadding(it.left, it.top, it.right, it.bottom) }
            i
        }
        setContentView(ramme)
        gruppe = SystemClock.elapsedRealtime().toInt() and 0xFFFFFF
        be()
    }

    override fun onResume() {
        super.onResume()
        val t = MaalTjeneste.naa
        if (t == null) return finish()
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            if (spurt) return
            spurt = true
            AlertDialog.Builder(this).setTitle("Bruke kameraet?")
                .setMessage("Du peker på steinen i bildet, og telefonen regner ut hvor den er. Ingen bilder lagres. Google Play-tjenester for AR gjør målingen, og kan sende opplysninger om bruken til Google.")
                .setPositiveButton("Ja") { _, _ -> requestPermissions(arrayOf(Manifest.permission.CAMERA), 1) }
                .setNegativeButton("Nei") { _, _ -> finish() }.setOnCancelListener { finish() }.show()
            return
        }
        if (okt == null) {
            when (Kamera.klar(this, !spurt)) {
                Kamera.Klar.JA -> Unit
                Kamera.Klar.HENTES -> {
                    spurt = true
                    return
                }
                Kamera.Klar.NEI -> return utenAr()
            }
            okt = try {
                Session(this).also { s ->
                    s.configure(
                        Config(s).apply {
                            updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                            focusMode = Config.FocusMode.AUTO
                            planeFindingMode = Config.PlaneFindingMode.HORIZONTAL
                            lightEstimationMode = Config.LightEstimationMode.DISABLED
                            depthMode = if (s.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) Config.DepthMode.AUTOMATIC else Config.DepthMode.DISABLED
                            cloudAnchorMode = Config.CloudAnchorMode.DISABLED
                            geospatialMode = Config.GeospatialMode.DISABLED
                        },
                    )
                }
            } catch (e: UnavailableException) {
                return utenAr()
            }
        }
        try {
            okt?.resume()
        } catch (e: CameraNotAvailableException) {
            return utenAr()
        }
        start = null // ble kameraet stoppet, vet vi ikke hvor vi er i dets eget kart
        kompass = Kompass()
        flate.onResume()
        val sensorer = getSystemService(SensorManager::class.java)
        sensorer.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)?.let { sensorer.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
    }

    override fun onPause() {
        getSystemService(SensorManager::class.java).unregisterListener(this)
        flate.onPause() // før økten, ellers spør tegningen en økt som er stoppet
        okt?.pause()
        super.onPause()
    }

    override fun onDestroy() {
        okt?.close()
        okt = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (permissions.isNotEmpty() && grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) finish() else spurt = false
    }

    /** Uten ARCore kan løperen legge steinen på kartet selv. */
    private fun utenAr() {
        AlertDialog.Builder(this).setMessage("Kameraet kan ikke brukes til dette på denne telefonen. Du kan legge steinen på kartet selv.")
            .setPositiveButton("Åpne kartet") { _, _ ->
                startActivity(Intent(this, Steinkart::class.java))
                finish()
            }.setNegativeButton("Avbryt") { _, _ -> finish() }.setOnCancelListener { finish() }.show()
    }

    // ---------- skjermen ----------
    private fun be() {
        venter = Venter.FOT
        fra = SystemClock.elapsedRealtime()
        tekst.text = "Trykk der steinen møter bakken."
        knapper.removeAllViews()
        knapp("Ferdig. Vis kartet") {
            startActivity(Intent(this, Steinkart::class.java))
            finish()
        }
    }

    private fun beOmTopp() {
        venter = Venter.TOPP
        tekst.text = "Trykk på toppen av steinen."
        knapper.removeAllViews()
        knapp("Prøv igjen", ::be)
    }

    private fun vis(f: Funn?, sted: Punkt?, feil: Double) {
        if (f == null || sted == null) {
            tekst.text = if (f == null) "Fant ikke steinen. Gå nærmere, og trykk der den møter bakken." else "Telefonen vet ikke hvor du er ennå. Vent litt, og prøv igjen."
            venter = Venter.FOT
            return
        }
        venter = Venter.SVAR
        val hoy = f.hoyde?.let { ", og ca. ${m(it)} høy" } ?: ". Høyden er ukjent"
        tekst.text = "Ca. ${m(f.avstand)} unna$hoy." + if (f.sikker) "" else "\nAvstanden er usikker. Gå nærmere, eller flytt telefonen litt til siden og prøv igjen."
        knapper.removeAllViews()
        val ms = SystemClock.elapsedRealtime() - fra
        knapp(if ((f.hoyde ?: 0.0) >= 2) "Legg til stor stein" else "Legg til stein") {
            val t = MaalTjeneste.naa ?: return@knapp finish()
            navn(t) { n ->
                t.satt(t.steiner.sett(gruppe, n, sted, feil, f, SystemClock.elapsedRealtime()), ms)
                be()
                tekst.text = "$n er lagt til. Trykk der den neste steinen møter bakken."
            }
        }
        knapp("Prøv igjen", ::be)
    }

    /** På turen heter steinene det samme som i listen, så de kan sammenlignes med målebåndet. */
    private fun navn(t: MaalTjeneste, svar: (String) -> Unit) {
        val s = t.naa().steg
        val valg = if (s?.slag == "pek") (1..4).map { "${s.navn.substringBeforeLast(' ')} $it" } else emptyList()
        if (valg.isEmpty()) return svar("Stein ${t.steiner.liste.size + 1}")
        AlertDialog.Builder(this).setTitle("Hvilken stein er det?").setItems((valg + "En annen").toTypedArray()) { _, i -> svar(valg.getOrNull(i) ?: "Stein ${t.steiner.liste.size + 1}") }.show()
    }

    private fun m(v: Double) = String.format(Locale.ROOT, if (v < 10) "%.1f m" else "%.0f m", v).replace('.', ',')

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    private fun knapp(t: String, gjor: () -> Unit) = knapper.addView(
        Button(this).apply {
            text = t
            textSize = 18f
            isAllCaps = false
            minHeight = dp(60)
            setOnClickListener { gjor() }
        },
        LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { setMargins(dp(16), 0, dp(16), dp(8)) },
    )

    // ---------- kompasset ----------
    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onSensorChanged(e: SensorEvent) {
        val r = FloatArray(9)
        SensorManager.getRotationMatrixFromVector(r, e.values)
        kompasset = Punkt(-r[2].toDouble(), -r[5].toDouble()) // retningen kameraet på baksiden peker, øst og nord
    }

    // ---------- tegningen ----------
    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        val t = IntArray(1)
        GLES20.glGenTextures(1, t, 0)
        tekstur = t[0]
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, tekstur)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        program = GLES20.glCreateProgram()
        for ((slag, kode) in listOf(GLES20.GL_VERTEX_SHADER to "attribute vec4 p; attribute vec2 t; varying vec2 v; void main() { gl_Position = p; v = t; }", GLES20.GL_FRAGMENT_SHADER to "#extension GL_OES_EGL_image_external : require\nprecision mediump float; varying vec2 v; uniform samplerExternalOES b; void main() { gl_FragColor = texture2D(b, v); }")) {
            val s = GLES20.glCreateShader(slag)
            GLES20.glShaderSource(s, kode)
            GLES20.glCompileShader(s)
            GLES20.glAttachShader(program, s)
        }
        GLES20.glLinkProgram(program)
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        bredde = width
        hoyde = height
        GLES20.glViewport(0, 0, width, height)
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        val s = okt ?: return
        val f = try {
            s.setCameraTextureName(tekstur)
            @Suppress("DEPRECATION")
            s.setDisplayGeometry(windowManager.defaultDisplay.rotation, bredde, hoyde)
            s.update()
        } catch (e: CameraNotAvailableException) {
            return
        } catch (e: RuntimeException) {
            return // økten er stoppet, og skjermen er på vei bort
        }
        if (f.timestamp != 0L) tegn(f)
        folg(f)
    }

    private fun tegn(f: Frame) {
        f.transformCoordinates2d(Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES, hjorner, Coordinates2d.TEXTURE_NORMALIZED, bilde)
        GLES20.glUseProgram(program)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, tekstur)
        for ((navn, tall) in listOf("p" to hjorner, "t" to bilde)) {
            val a = GLES20.glGetAttribLocation(program, navn)
            tall.rewind()
            GLES20.glVertexAttribPointer(a, 2, GLES20.GL_FLOAT, false, 0, tall)
            GLES20.glEnableVertexAttribArray(a)
        }
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    }

    private fun folg(f: Frame) {
        val k = f.camera
        if (k.trackingState != TrackingState.TRACKING) {
            if (!tapt) runOnUiThread { tekst.text = "Beveg telefonen rolig til siden, så den ser hvor den er." }
            tapt = true
            start = null // kameraets kart kan ha hoppet
            trykk = null
            return
        }
        if (tapt) {
            tapt = false
            bunn = null
            runOnUiThread(::be)
        }
        val her = Rom(k.pose.tx().toDouble(), k.pose.ty().toDouble(), k.pose.tz().toDouble())
        val sted = MaalTjeneste.naa?.sted()
        if (start == null && sted != null) {
            start = sted.second to her
            val g = sted.first.fra(sted.second.p)
            misvisning = GeomagneticField(g.lat.toFloat(), g.lon.toFloat(), 0f, System.currentTimeMillis()).declination.toDouble()
        }
        val z = k.pose.zAxis
        kompasset?.let { kompass.legg(Punkt(-z[0].toDouble(), z[2].toDouble()), it, misvisning) }
        val (x, y) = trykk ?: return
        trykk = null
        val retning = straale(k, x, y)
        val foten = bunn
        if (venter == Venter.FOT || foten == null) {
            bunn = retning to treff(f, x, y)
            bunnFra = her
            runOnUiThread(::beOmTopp)
            return
        }
        bunn = null
        val oye = bunnFra ?: her
        val funn = Sikte.finn(oye, foten.first, retning, foten.second)
        val d = kompass.svar()
        val st = start
        if (funn == null || d == null || st == null) {
            runOnUiThread { vis(funn, null, 0.0) }
            return
        }
        // Fra der vi startet, til der vi pekte fra, og så til steinen
        val v = Innretting.drei(Punkt(oye.x - st.second.x + funn.fram.x, -(oye.z - st.second.z) + funn.fram.y), d.grader)
        val plass = Punkt(st.first.p.x + v.x, st.first.p.y + v.y)
        val feil = Sikte.feil(funn, max(st.first.feil, 1.0), d.feil)
        runOnUiThread { vis(funn, plass, feil) }
    }

    /** Stedet telefonen selv finner der fingeren traff: dybden, bakken den kjenner, eller et punkt den følger. */
    private fun treff(f: Frame, x: Float, y: Float): Rom? = f.hitTest(x, y).firstOrNull { h ->
        when (val t = h.trackable) {
            is DepthPoint -> true
            is Plane -> t.isPoseInPolygon(h.hitPose)
            is Point -> true
            else -> false
        }
    }?.hitPose?.let { Rom(it.tx().toDouble(), it.ty().toDouble(), it.tz().toDouble()) }

    /** Retningen fra kameraet gjennom punktet på skjermen, med lengde 1. */
    private fun straale(k: Camera, x: Float, y: Float): Rom {
        val p = FloatArray(16)
        val v = FloatArray(16)
        val pv = FloatArray(16)
        val inv = FloatArray(16)
        k.getProjectionMatrix(p, 0, 0.1f, 100f)
        k.getViewMatrix(v, 0)
        Matrix.multiplyMM(pv, 0, p, 0, v, 0)
        Matrix.invertM(inv, 0, pv, 0)
        val ut = FloatArray(4)
        Matrix.multiplyMV(ut, 0, inv, 0, floatArrayOf(2 * x / bredde - 1, 1 - 2 * y / hoyde, 1f, 1f), 0)
        val dx = ut[0] / ut[3] - k.pose.tx()
        val dy = ut[1] / ut[3] - k.pose.ty()
        val dz = ut[2] / ut[3] - k.pose.tz()
        val n = hypot(hypot(dx, dy), dz).toDouble()
        return Rom(dx / n, dy / n, dz / n)
    }

    private fun floats(vararg t: Float): FloatBuffer = ByteBuffer.allocateDirect(t.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply {
        put(t)
        rewind()
    }
}

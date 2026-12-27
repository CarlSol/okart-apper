package no.stromberg.okart.app

import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.view.View
import android.view.WindowInsetsController
import no.stromberg.okart.posisjon.Grader
import no.stromberg.okart.posisjon.Utsnitt
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale

/** Laserterrenget som skygge, fra Kartverkets åpne kart. Hentes hjemme og ligger på telefonen, så det virker uten nett. Bare i prøveutgaven. */
object Terreng {
    private const val PUNKTER = 1200 // 25 cm per punkt
    private const val KART = "https://wms.geonorge.no/skwms1/wms.hoyde-dtm-nhm-25833?service=WMS&version=1.3.0&request=GetMap&layers=NHM_DTM_25833:skyggerelieff&styles=&crs=CRS:84&format=image/png"

    private fun mappe(ctx: Context) = File(ctx.filesDir, "terreng").apply { mkdirs() }

    private fun fil(ctx: Context, u: Utsnitt) = File(mappe(ctx), String.format(Locale.ROOT, "%.6f_%.6f_%.0f.png", u.midt.lon, u.midt.lat, u.side))

    /** Henter bildet hvis det ikke alt ligger der. Må ikke kalles fra tråden til skjermen. */
    fun hent(ctx: Context, u: Utsnitt): Boolean {
        val til = fil(ctx, u)
        if (til.exists()) return true
        return try {
            val k = URL(KART + "&width=$PUNKTER&height=$PUNKTER&bbox=" + u.kanter().joinToString(",") { String.format(Locale.ROOT, "%.8f", it) }).openConnection() as HttpURLConnection
            k.connectTimeout = 15_000
            k.readTimeout = 30_000
            try {
                if (k.responseCode != 200 || k.contentType?.startsWith("image/png") != true) return false
                val b = k.inputStream.use { it.readBytes() }
                if (BitmapFactory.decodeByteArray(b, 0, b.size) == null) return false
                val ny = File(til.path + ".ny")
                ny.writeBytes(b)
                ny.renameTo(til)
            } finally {
                k.disconnect()
            }
        } catch (e: IOException) {
            false
        }
    }

    /** Bildet som dekker stedet, eller null når det ikke er hentet. */
    fun ved(ctx: Context, g: Grader): Pair<Utsnitt, Bitmap>? {
        for (f in mappe(ctx).listFiles().orEmpty().filter { it.name.endsWith(".png") }) {
            val d = f.name.removeSuffix(".png").split('_').mapNotNull { it.toDoubleOrNull() }
            if (d.size != 3) continue
            val u = Utsnitt(Grader(d[0], d[1]), d[2])
            if (u.dekker(g)) return BitmapFactory.decodeFile(f.path)?.let { u to it }
        }
        return null
    }
}

/** Mørke tegn øverst og nederst når bakgrunnen er lys. */
fun Activity.lyseIkoner(r: Resources) {
    val lys = r.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK != Configuration.UI_MODE_NIGHT_YES
    if (Build.VERSION.SDK_INT >= 30) {
        val begge = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        window.insetsController?.setSystemBarsAppearance(if (lys) begge else 0, begge)
    } else {
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = if (lys) View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR else 0
    }
}

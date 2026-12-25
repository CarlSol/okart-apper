package no.stromberg.okart.maal

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Service
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Messenger
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebMessage
import android.webkit.WebMessagePort
import android.webkit.WebView
import android.webkit.WebViewClient

/**
 * Nettsiden vi måler på: hva får JavaScript med seg når skjermen er av?
 * Den får de beste vilkårene en nettside i en app kan ha. Prosessen den går i, holdes i gang av tjenesten, så stopper siden, er det nettvisningen selv som gjør det.
 */
@SuppressLint("StaticFieldLeak") // lukkes når skjermen lukkes
object Side {
    private var visning: WebView? = null
    private var kanal: WebMessagePort? = null
    private var logg: Logg? = null

    /** null når telefonen ikke har noen nettvisning, for eksempel mens den blir oppdatert. Da måler vi resten. */
    @SuppressLint("SetJavaScriptEnabled")
    fun aapne(skjerm: Activity, filer: Filer): WebView? {
        lukk()
        val l = Logg(filer.side)
        logg = l
        val v = try { WebView(skjerm) } catch (e: RuntimeException) { l.skriv("mangler"); return null }
        v.settings.javaScriptEnabled = true
        v.addJavascriptInterface(Bro(l), "Maal")
        v.setRendererPriorityPolicy(WebView.RENDERER_PRIORITY_IMPORTANT, false)
        v.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS // et tall som teller, er bare støy i en skjermleser
        v.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String) {
                if (kanal != null) return
                val ender = view.createWebMessageChannel()
                kanal = ender[0]
                view.postWebMessage(WebMessage("kanal", arrayOf(ender[1])), Uri.parse("*"))
            }

            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                l.skriv("borte")
                visning = null
                kanal = null
                return true // ellers stopper Android hele appen
            }
        }
        v.loadUrl("file:///android_asset/side.html")
        visning = v
        return v
    }

    /** Et GPS-punkt fra tjenesten. Siden får det på to måter, så vi vet om måten har noe å si. */
    fun punkt(nr: Int, sendt: Long) {
        logg?.skriv("fikk", nr, sendt)
        visning?.evaluateJavascript("fikk('a', $nr, $sendt)", null)
        kanal?.postMessage(WebMessage("$nr $sendt"))
    }

    fun lukk() {
        kanal = null
        visning?.let {
            logg?.skriv("lukket")
            it.destroy()
        }
        visning = null
    }

    /** Det siden selv kan kalle. Kommer på en egen tråd, og Logg tåler det. */
    class Bro(private val logg: Logg) {
        @JavascriptInterface
        fun fikk(vei: String, nr: Int, sendt: Double) = logg.skriv(if (vei == "a") "a" else "b", nr, sendt.toLong())

        @JavascriptInterface
        fun tikk(n: Int) = logg.skriv("tikk", n)

        @JavascriptInterface
        fun hendte(hva: String) = logg.skriv(hva.filter { it.isLetter() })
    }
}

/** Tar imot punktene fra tjenesten, som går i en annen prosess. Så lenge den er koblet til, holder Android også denne prosessen i gang. */
class SideTjeneste : Service() {
    private val mottak = Messenger(Handler(Looper.getMainLooper()) { m ->
        Side.punkt(m.arg1, m.data.getLong("sendt"))
        true
    })

    override fun onBind(intent: Intent?): IBinder? = mottak.binder
}

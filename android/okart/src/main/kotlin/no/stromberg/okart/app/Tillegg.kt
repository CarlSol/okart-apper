package no.stromberg.okart.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintManager
import android.provider.MediaStore
import android.util.Base64
import android.webkit.MimeTypeMap
import android.webkit.WebView
import android.widget.Toast
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.util.concurrent.Executors

/**
 * Det nettvisningen mangler, og en nettleser har: nedlasting, utskrift, deling, kopiering og tent skjerm. Siden bruker det som i en nettleser, og felles/bro/android.js sender det hit.
 * Hvem som får bruke det, avgjøres i Skall. tent sier om skjermen skal holdes på. lagreSom brukes før Android 10, der løperen må velge stedet selv.
 */
class Tillegg(private val skjerm: Activity, private val ord: Ord, private val tent: (Boolean) -> Unit, private val lagreSom: (File, String) -> Unit) {
    private val hoved = Handler(Looper.getMainLooper())
    private val ko = Executors.newSingleThreadExecutor() // filene skrives én del om gangen, og aldri på tråden til skjermen
    private var fil: Fil? = null // bare på ko

    private class Fil(val navn: String, val byte: Long, val ut: OutputStream, val sted: Uri?, val her: File?) {
        var skrevet = 0L
    }

    fun ta(side: WebView, tekst: String, svar: (String) -> Unit) {
        val m = try { JSONObject(tekst) } catch (e: JSONException) { return }
        val id = m.opt("id") as? Number ?: return
        val ferdig = { ok: Boolean -> hoved.post { svar(JSONObject().put("id", id).put("ok", ok).toString()) } }
        when (val hva = m.optString("hva")) {
            "fil.ny", "fil.del", "fil.ferdig", "fil.feil" -> ko.execute {
                ferdig(
                    try {
                        filen(hva, m)
                        true
                    } catch (e: IOException) {
                        rydd(si = true)
                        false
                    } catch (e: RuntimeException) { // feil tekst fra siden, eller en telefon som sier nei til filen
                        rydd(si = true)
                        false
                    },
                )
            }
            "skriv" -> skriv(side, m.optString("tittel").take(100).ifBlank { "O-kart" }, m.optString("side")) { ferdig(true) }
            "del" -> ferdig(del(m.optString("tittel").take(200), m.optString("tekst").take(20_000)))
            "kopier" -> {
                skjerm.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("O-kart", m.optString("tekst").take(100_000)))
                ferdig(true)
            }
            "tent" -> {
                tent(m.optBoolean("paa"))
                ferdig(true)
            }
            else -> ferdig(false)
        }
    }

    fun lukk() {
        ko.execute { rydd(si = false) }
        ko.shutdown()
    }

    // ---------- filer ----------
    private fun filen(hva: String, m: JSONObject) {
        when (hva) {
            "fil.ny" -> {
                rydd(si = false)
                val navn = lagbartNavn(m.optString("navn"))
                val byte = m.getLong("byte")
                if (byte !in 0..STORST) throw IOException("for stor")
                fil = if (Build.VERSION.SDK_INT >= 29) {
                    val felt = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, navn)
                        put(MediaStore.MediaColumns.MIME_TYPE, slag(navn))
                        put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                        put(MediaStore.MediaColumns.IS_PENDING, 1) // ingen ser den før hele er der
                    }
                    val sted = skjerm.contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, felt) ?: throw IOException("fikk ikke noe sted")
                    Fil(navn, byte, skjerm.contentResolver.openOutputStream(sted) ?: throw IOException("fikk ikke skrive"), sted, null)
                } else {
                    val her = File(skjerm.cacheDir, "nedlasting")
                    Fil(navn, byte, her.outputStream(), null, her)
                }
            }
            "fil.del" -> {
                val f = fil ?: throw IOException("ingen fil")
                val del = Base64.decode(m.getString("data"), Base64.DEFAULT)
                f.skrevet += del.size
                if (f.skrevet > f.byte) throw IOException("mer enn siden sa")
                f.ut.write(del)
            }
            "fil.ferdig" -> {
                val f = fil ?: throw IOException("ingen fil")
                f.ut.close()
                if (f.skrevet != f.byte) throw IOException("noe mangler")
                fil = null
                if (f.sted != null) {
                    skjerm.contentResolver.update(f.sted, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
                    si("lagret")
                } else if (f.her != null) hoved.post { lagreSom(f.her, f.navn) }
            }
            else -> rydd(si = true)
        }
    }

    /** Tar bort det som er skrevet av en fil som ikke ble ferdig. */
    private fun rydd(si: Boolean) {
        val f = fil
        fil = null
        try { f?.ut?.close() } catch (e: IOException) { /* den er borte uansett */ }
        try { f?.sted?.let { skjerm.contentResolver.delete(it, null, null) } } catch (e: RuntimeException) { /* løperen har tatt den bort selv */ }
        f?.her?.delete()
        if (si) si("ikke_lagret")
    }

    private fun si(hva: String) {
        hoved.post { Toast.makeText(skjerm, ord.gi(hva), Toast.LENGTH_LONG).show() }
    }

    // ---------- utskrift ----------
    /** Telefonens egen utskrift, som også kan lagre en PDF. ferdig kommer når løperen har lukket den, og først da kan siden ta bort arkene. */
    private fun skriv(side: WebView, tittel: String, ark: String, ferdig: () -> Unit) {
        val papir = papir(ark)
        val valg = PrintAttributes.Builder().setColorMode(PrintAttributes.COLOR_MODE_COLOR)
        if (papir != null) valg.setMediaSize(papir).setMinMargins(PrintAttributes.Margins.NO_MARGINS) // kartet har sin egen marg, og målestokken må stemme
        val inni = side.createPrintDocumentAdapter(tittel)
        try {
            skjerm.getSystemService(PrintManager::class.java).print(tittel, object : PrintDocumentAdapter() {
                override fun onStart() = inni.onStart()
                override fun onLayout(for_: PrintAttributes?, ny: PrintAttributes, stopp: CancellationSignal?, svar: LayoutResultCallback, mer: Bundle?) = inni.onLayout(for_, ny, stopp, svar, mer)
                override fun onWrite(sider: Array<out PageRange>, til: ParcelFileDescriptor, stopp: CancellationSignal?, svar: WriteResultCallback) = inni.onWrite(sider, til, stopp, svar)
                override fun onFinish() {
                    inni.onFinish()
                    ferdig()
                }
            }, valg.build())
        } catch (e: RuntimeException) { // telefonen har ingen utskrift
            si("ingen_app")
            ferdig()
        }
    }

    // ---------- deling ----------
    private fun del(tittel: String, tekst: String): Boolean = try {
        skjerm.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, tekst).putExtra(Intent.EXTRA_SUBJECT, tittel), null))
        true
    } catch (e: ActivityNotFoundException) {
        false
    }

    companion object {
        private const val STORST = 500_000_000L

        /** Det telefonen selv kaller en slik fil. Sier vi noe annet, kan den få et tillegg etter .gpx når det er to med samme navn, og da er den ikke lett å kjenne igjen. */
        fun slag(navn: String): String = MimeTypeMap.getSingleton().getMimeTypeFromExtension(navn.substringAfterLast('.', "").lowercase()) ?: "application/octet-stream"

        /** Navnene er dem siden bruker i @page: a4s, a4l, a3s og a3l, der l er liggende. */
        fun papir(ark: String): PrintAttributes.MediaSize? = when (ark) {
            "a4s" -> PrintAttributes.MediaSize.ISO_A4.asPortrait()
            "a4l" -> PrintAttributes.MediaSize.ISO_A4.asLandscape()
            "a3s" -> PrintAttributes.MediaSize.ISO_A3.asPortrait()
            "a3l" -> PrintAttributes.MediaSize.ISO_A3.asLandscape()
            else -> null
        }
    }
}

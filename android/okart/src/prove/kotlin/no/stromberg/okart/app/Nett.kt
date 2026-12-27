package no.stromberg.okart.app

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/** Det eneste stedet i appen som sender noe, og bare til vår egen tjener. rot er adressen dit. Hvert kall har sin egen tråd, så et som henger, aldri holder igjen det neste. */
class Nett(private val rot: String) {
    private val traader = Executors.newCachedThreadPool()

    /** svar får status og tekst, eller null når det ikke kom noe. Billetten står i hodet, aldri i adressen. */
    fun send(sti: String, billett: String?, tekst: String, svar: (Int?, String?) -> Unit) = traader.execute {
        var status: Int? = null
        var ut: String? = null
        try {
            val k = URL("$rot/t/$sti").openConnection() as HttpURLConnection
            try {
                k.connectTimeout = VENT
                k.readTimeout = VENT
                k.instanceFollowRedirects = false
                k.useCaches = false
                k.requestMethod = "POST"
                k.doOutput = true
                k.setRequestProperty("Content-Type", "application/json")
                if (billett != null) k.setRequestProperty("Authorization", "Bearer $billett")
                val inn = tekst.toByteArray()
                k.setFixedLengthStreamingMode(inn.size)
                k.outputStream.use { it.write(inn) }
                val s = k.responseCode
                ut = (if (s < 400) k.inputStream else k.errorStream)?.use { les(it) }
                status = s
            } finally {
                k.disconnect()
            }
        } catch (e: IOException) {
            status = null // ingen dekning, eller den ble borte midt i. Hva som gikk galt, skrives ikke i loggen
        } catch (e: RuntimeException) {
            status = null // noen utgaver av Android kaster andre feil når nettet blir borte
        }
        svar(status, ut)
    }

    private fun les(fra: java.io.InputStream): String {
        val ut = ByteArrayOutputStream()
        val b = ByteArray(8192)
        while (ut.size() < STORST) {
            val n = fra.read(b)
            if (n < 0) break
            ut.write(b, 0, n)
        }
        return ut.toString("UTF-8")
    }

    companion object {
        private const val VENT = Trygg.VENT_SVAR.toInt()
        private const val STORST = 100_000 // svarene er under 1 kB
    }
}

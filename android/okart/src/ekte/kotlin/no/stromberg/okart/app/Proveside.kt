package no.stromberg.okart.app

import android.content.Context
import android.webkit.WebResourceResponse

/** Prøvesidene og prøvetjeneren finnes bare i prøveutgaven. */
object Proveside {
    @Suppress("UNUSED_PARAMETER")
    fun start(ikon: String?): String? = null

    @Suppress("UNUSED_PARAMETER")
    fun tjener(ctx: Context): String = VAAR

    @Suppress("UNUSED_PARAMETER")
    fun hodetelefoner(ctx: Context): Boolean = false

    @Suppress("UNUSED_PARAMETER")
    fun underveis(ctx: Context) = Unit

    @Suppress("UNUSED_PARAMETER")
    fun travel(ctx: Context): Pair<Long, Long>? = null

    @Suppress("UNUSED_PARAMETER")
    fun svar(ctx: Context, url: String): WebResourceResponse? = null
}

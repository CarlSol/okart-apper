package no.stromberg.okart.app

import org.json.JSONObject

/** Ordene i felles/tekster/nb.json. */
class Ord(tekst: String) {
    private val alle = JSONObject(tekst)

    /** Teksten med feltene i klammer byttet ut: gi("post_tittel", "nr" to 3). */
    fun gi(navn: String, vararg felt: Pair<String, Any>): String = felt.fold(alle.getString(navn)) { t, (f, v) -> t.replace("{$f}", v.toString()) }

    /** Det som står i varselet mens løpet går. */
    fun underveis(l: Lop, naa: Long, borte: Boolean): String {
        val tid = "tid" to tid(naa - (l.tilstand.start ?: naa))
        val neste = l.neste
        return when {
            borte -> gi("varsel_borte", tid)
            neste != null && l.igjen > 0 -> gi("varsel_neste", tid, "nr" to l.nummer(neste), "kode" to l.kode(neste))
            neste != null -> gi("varsel_til_mal", tid)
            else -> gi("varsel_plukk", tid, "tatt" to l.antallTatt, "alle" to l.nummer(l.loype.steder.lastIndex))
        }
    }

    /** Tittel og tekst når løpet er slutt. Tiden er med når løperen kom i mål. */
    fun slutt(l: Lop): Pair<String, String> {
        val t = l.tilstand
        val iMaal = l.neste?.let { it in t.tatt } == true && l.igjen == 0
        val tittel = if (iMaal) gi("mal_tittel", "tid" to tid((t.slutt ?: 0) - (t.start ?: 0))) else gi("slutt_tittel")
        return tittel to gi("mal_tekst")
    }
}

/** 12:34, eller 1:02:33. */
fun tid(ms: Long): String {
    val s = maxOf(0, ms / 1000)
    val to = { n: Long -> n.toString().padStart(2, '0') }
    return if (s >= 3600) "${s / 3600}:${to(s / 60 % 60)}:${to(s % 60)}" else "${s / 60}:${to(s % 60)}"
}

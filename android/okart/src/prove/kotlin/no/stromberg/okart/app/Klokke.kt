package no.stromberg.okart.app

import org.json.JSONObject

/**
 * Klokka til Trygg trening, i ms siden 1970. Den bygger på tiden siden telefonen ble slått på, så den hopper ikke når noen stiller telefonen.
 * Alle tidene tjeneren får, kommer herfra. Tjeneren regner ut hvor mye den går feil, og da må den gå jevnt.
 *
 * vegg er den vanlige klokka, gaatt er tiden siden telefonen ble slått på, og oppstart er et tall som er nytt hver gang den slås på.
 */
class Klokke(private val vegg: () -> Long, private val gaatt: () -> Long, private val oppstart: () -> Int) {
    private var forskjell = 0L

    /** Er telefonen slått av og på siden appen sist gikk? */
    var omstartet = false
        private set

    init {
        nullstill()
    }

    fun naa(): Long = gaatt() + forskjell

    /** En ny trening: begynn på den vanlige klokka. En gammel telefon kan ha glemt året, og tjeneren tar ikke imot en tid fra før 2001. */
    fun nullstill() {
        forskjell = maxOf(vegg(), TIDLIGST) - gaatt()
    }

    fun lagres(): JSONObject = JSONObject().put("oppstart", oppstart()).put("forskjell", forskjell).put("skjev", naa() - vegg()).put("sist", naa())

    /** Appen har vært stoppet. Er telefonen slått på igjen siden, regnes tiden fra den vanlige klokka og hvor skjev den var. Den går aldri bakover. */
    fun les(o: JSONObject) {
        omstartet = o.getInt("oppstart") != oppstart()
        forskjell = if (!omstartet) o.getLong("forskjell") else maxOf(vegg() + o.getLong("skjev"), o.getLong("sist")) - gaatt()
    }

    companion object {
        private const val TIDLIGST = 1_750_000_000_000L
    }
}

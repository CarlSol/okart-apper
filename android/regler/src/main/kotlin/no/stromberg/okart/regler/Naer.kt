package no.stromberg.okart.regler

import kotlin.math.max
import kotlin.math.min

/**
 * En måling fra GPS-en. feil er meter, slik telefonen melder den. tid er millisekunder.
 * Vet ikke telefonen feilen, skal den være Double.NaN. Tallet fra Android gjelder bare når hasAccuracy() er sann.
 */
data class Maaling(override val x: Double, override val y: Double, val feil: Double, val tid: Long) : Punkt {
    /** Er dette et ekte sted med en ekte feil? */
    internal val gyldig: Boolean
        get() = x.isFinite() && y.isFinite() && feil.isFinite() && feil >= 0.0
}

/** Hva Naer sier om en måling. */
internal enum class Svar {
    OK,
    HULL, // brukt, men vi begynte på nytt etter et hull
    GROV,
    GAMMEL,
    HOPP, // for langt unna til å være sant
}

/** De siste målingene vi tror på. Et enkelt vilt punkt kommer aldri med. */
internal class Naer(private val r: Regler) {
    var trodd: MutableList<Maaling> = mutableListOf()
        private set
    private var tvil: MutableList<Maaling> = mutableListOf() // et nytt sted som ikke har holdt seg lenge nok ennå

    fun legg(q: Maaling): Svar {
        if (!q.gyldig || q.feil > r.grov) return Svar.GROV
        val s = trodd.lastOrNull()
        if (s == null) {
            trodd.add(q)
            return Svar.OK
        }
        if (q.tid <= s.tid) return Svar.GAMMEL
        val sek = (q.tid - s.tid) / 1000.0
        // Fortere enn dette flytter ingen seg. Mens vi er i tvil, må målingen være nærmere det vi trodde før
        val lov = if (tvil.isEmpty()) r.slark + r.fart * sek else 2.0 * r.slark + r.fart / 2.0 * sek
        if (langt(q, s) > lov) return hopp(q)
        val hull = sek > r.hull
        if (hull) trodd.clear()
        tvil.clear()
        trodd.add(q)
        // Den siste målingen før vinduet blir med, for streken derfra går inn i det
        while (trodd.size > 2 && q.tid - trodd[1].tid > r.vindu * 1000.0) trodd.removeAt(0)
        return if (hull) Svar.HULL else Svar.OK
    }

    /** Målingen er for langt unna de andre. Holder det nye stedet seg, var det det gamle som var feil. */
    private fun hopp(q: Maaling): Svar {
        if (trodd.size < 3) { // helt i starten vet vi ikke hvilken av dem som er riktig, så vi begynner på nytt
            trodd.clear()
            trodd.add(q)
            return Svar.OK
        }
        val h = tvil.lastOrNull()
        if (h == null || langt(q, h) > r.slark + r.fart * (q.tid - h.tid) / 1000.0) {
            tvil.clear()
            tvil.add(q)
            return Svar.HOPP
        }
        tvil.add(q)
        if (q.tid - tvil[0].tid < r.hopp * 1000.0 || tvil.size < 3) return Svar.HOPP
        trodd = tvil
        tvil = mutableListOf()
        return Svar.OK
    }

    /** Radien rundt en post nå. Den midterste av de fem siste feilene avgjør, så én dårlig måling ikke betyr noe. */
    fun ring(tak: Double): Double {
        val feil = trodd.takeLast(5).map { it.feil }.sorted()
        val midt = if (feil.isEmpty()) 0.0 else feil[feil.size / 2]
        val u = min(1.0, max(0.0, (midt - r.bra) / (r.darlig - r.bra)))
        return max(r.minst, min(tak, r.ring + u * (r.vid - r.ring)))
    }

    /** Har løperen vært ved c etter tiden fra? Svaret må være det samme om vi tar bort hvilken som helst enkelt måling, så ett vilt punkt ikke avgjør noe. */
    fun vedden(c: Punkt, tak: Double, fra: Long): Boolean {
        val s = trodd.lastOrNull() ?: return false
        val radius = ring(tak)
        if (langt(s, c) > radius + r.fart * r.vindu) return false
        if (sekunder(c, radius * r.inner, fra, -1) < r.kort && sekunder(c, radius, fra, -1) < r.lenge) return false
        return trodd.indices.all { sekunder(c, radius * r.uten, fra, it) > 0.0 }
    }

    /** Sekunder i sirkelen rundt c, målt langs streken mellom målingene. uten er plassen til en måling vi later som ikke finnes, eller -1. */
    private fun sekunder(c: Punkt, radius: Double, fra: Long, uten: Int): Double {
        var sum = 0.0
        var a: Maaling? = null
        for (i in trodd.indices) {
            val b = trodd[i]
            if (i == uten || b.tid < fra) continue
            if (a != null) {
                val sek = (b.tid - a.tid) / 1000.0
                if (sek <= r.hull) sum += sek * delInne(a, b, c, radius)
            }
            a = b
        }
        return sum
    }
}

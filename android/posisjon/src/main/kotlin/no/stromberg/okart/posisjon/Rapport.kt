package no.stromberg.okart.posisjon

import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.sqrt

/** Hvor langt en kilde bommer: midt er feilen til snittet, vanlig er medianen, og innenfor er andelen som ligger innenfor det telefonen lover. Den skal være rundt 0,68. */
data class Treff(val antall: Int, val midt: Double, val vanlig: Double, val verst: Double, val innenfor: Double)

object Sammenlign {
    fun mot(sann: Punkt, l: List<Maaling>): Treff? {
        if (l.isEmpty()) return null
        val d = l.map { it.p.til(sann) }
        return Treff(l.size, midten(l).til(sann), median(d), andel(d, 0.95), l.count { it.p.til(sann) <= it.feil } / l.size.toDouble())
    }

    /** Feilen når det måles i så mange sekunder om gangen. null når det ikke er langt nok til ett snitt. */
    fun snitt(sann: Punkt, l: List<Maaling>, sekunder: Int): Double? {
        val fra = l.firstOrNull()?.tid ?: return null
        val deler = l.groupBy { (it.tid - fra) / (sekunder * 1000L) }.values.filter { (it.last().tid - it.first().tid) / 1000.0 >= sekunder * 0.85 }
        return if (deler.isEmpty()) null else median(deler.map { Midling.maal(it)!!.p.til(sann) })
    }

    /** Hvor langt den andre runden ligger fra den første. Sier hvor likt det blir, ikke hvor riktig. */
    fun runder(a: List<Punkt>, b: List<Punkt>): Pair<Double, Double>? {
        if (a.size < 2 || b.isEmpty()) return null
        val d = b.map { p -> (1 until a.size).minOf { avstand(p, a[it - 1], a[it]) } }
        return median(d) to andel(d, 0.95)
    }

    private fun midten(l: List<Maaling>) = Punkt(l.sumOf { it.p.x } / l.size, l.sumOf { it.p.y } / l.size)

    private fun avstand(p: Punkt, a: Punkt, b: Punkt): Double {
        val x = b.x - a.x
        val y = b.y - a.y
        val n = x * x + y * y
        val t = if (n == 0.0) 0.0 else (((p.x - a.x) * x + (p.y - a.y) * y) / n).coerceIn(0.0, 1.0)
        return hypot(p.x - a.x - t * x, p.y - a.y - t * y)
    }
}

/** Fasiten for en stein: avstandene fra A og B med målebånd, og hvilken side av linjen fra A til B den ligger på. */
data class Baand(val fraA: Double, val fraB: Double, val hoyre: Boolean) {
    /** Hvor steinen er. null når avstandene ikke går opp: de når ikke sammen, eller en av dem er for lang. */
    fun sted(a: Punkt, b: Punkt): Punkt? {
        val d = a.til(b)
        if (d < 1 || fraA <= 0 || fraB <= 0) return null
        val langs = (fraA * fraA - fraB * fraB + d * d) / (2 * d)
        val h2 = fraA * fraA - langs * langs
        if (h2 < -(0.3 * max(fraA, 1.0)).let { it * it }) return null
        val h = sqrt(max(h2, 0.0)) * if (hoyre) 1 else -1
        val ex = (b.x - a.x) / d
        val ey = (b.y - a.y) / d
        return Punkt(a.x + langs * ex + h * ey, a.y + langs * ey - h * ex)
    }

    companion object {
        /** «Gran 2; 8,4; 11,2; h»: meter fra A og fra B, og h for høyre eller v for venstre. null når linjen ikke kan leses eller ikke er fylt ut. */
        fun les(linje: String): Pair<String, Baand>? {
            val d = linje.split(';').map { it.trim() }
            if (d.size != 4) return null
            val side = d[3].lowercase().firstOrNull()
            if (side != 'h' && side != 'v') return null
            val a = d[1].replace(',', '.').toDoubleOrNull() ?: return null
            val b = d[2].replace(',', '.').toDoubleOrNull() ?: return null
            return d[0].replace(Regex("\\s+"), " ") to Baand(a, b, side == 'h')
        }
    }
}

/**
 * Leser loggen fra «Mål nøyaktighet» og regner ut resultatet. Går gjennom filen linje for linje, for den kan være stor.
 *
 * Linjene Fix og Raw har samme form som i Googles GnssLogger, så andre programmer kan lese dem. Resten er våre og begynner med Okart:
 *   Okart,tid,start,ms siden 1970,telefon
 *   Okart,tid,kjent,navn,lengde,bredde           stedet er i EUREF89
 *   Okart,tid,oppgave,slag,navn,full             slag: fri, staa, punkt, stein, gaa, runde. full: 1 når «full måling» er på
 *   Okart,tid,ferdig                             oppgaven er slutt
 *   Okart,tid,her,navn                           «Jeg står her nå», ved et kjent punkt
 *   Okart,tid,skritt
 *   Okart,tid,trykk,hPa
 *   Okart,tid,sat,sett,brukt,L5 brukt,dB-Hz,SBAS sett
 *   Okart,tid,gga,kvalitet,hdop                  kvalitet 2: rettet med EGNOS eller lignende
 *   Okart,tid,filter,lengde,bredde,feil,kilde
 *   Okart,tid,vio,x,y,z,sporer                   kameraets eget kart, i meter. y er opp
 *   Okart,tid,satt,id,gruppe,navn,lengde,bredde,feil,høyde,avstand,sikker,ms   en stein pekt ut med kameraet, der telefonen satte den. EUREF89
 *   Okart,tid,plass,id,lengde,bredde,hvordan     der den er nå. hvordan: rettet, en, alle, angret. Forskjellen fra satt viser hvor mye posisjonen bommer
 *   Okart,tid,kart,ms,antall                     så lenge flyttingen tok, for så mange steiner
 *   Okart,tid,tetthet,navn,ord                   hvor fort det går å løpe i et område
 *   Okart,0,baand,stein,fra A,fra B,side         målt med bånd. side: h eller v. «Gran A-B» har bare avstanden mellom A og B. Den siste linjen for en stein gjelder
 * tid er telefonens egen klokke i ms. Filter er også i EUREF89. Fix er slik telefonen sa det.
 */
class Rapport(private val aar: Double? = null) {
    private class Oppgave(val slag: String, val navn: String, val full: Boolean, val fra: Long, var til: Long = Long.MAX_VALUE)
    private class Satt(val navn: String, val satt: Grader, val ms: Long) {
        var plass = satt
    }
    private class Vio(val tid: Long, val x: Double, val y: Double, val sporer: Boolean)

    private var plan: Plan? = null
    private var epoke = aar ?: 2027.0
    private val kjente = LinkedHashMap<String, Grader>()
    private val gps = ArrayList<Maaling>()
    private val fused = ArrayList<Maaling>()
    private val oppgaver = ArrayList<Oppgave>()
    private val her = ArrayList<Pair<Long, String>>()
    private val skritt = ArrayList<Long>()
    private val vio = ArrayList<Vio>()
    private val satt = LinkedHashMap<String, Satt>()
    private val kartet = ArrayList<Double>()
    private val baandet = HashMap<String, Baand>()
    private val mellom = LinkedHashMap<String, Double>()
    private var raa = 0
    private var fase = 0
    private var brudd = 0
    private var l5 = 0
    private var gga = 0
    private var egnos = 0
    private val brukte = ArrayList<Double>()

    fun les(linjer: Sequence<String>): Rapport {
        for (l in linjer) linje(l)
        return this
    }

    private fun linje(l: String) {
        if (l.startsWith("Raw,")) return raa(l)
        val d = l.split(',')
        try {
            when {
                d[0] == "Fix" -> fix(d)
                d[0] != "Okart" -> Unit
                d[2] == "start" -> epoke = aar ?: (1970 + d[3].toLong() / 31_556_952_000.0)
                d[2] == "kjent" -> kjente[d[3]] = Grader(d[4].toDouble(), d[5].toDouble())
                d[2] == "oppgave" -> {
                    slutt(d[1].toLong())
                    oppgaver.add(Oppgave(d[3], d[4], d[5] == "1", d[1].toLong()))
                }
                d[2] == "ferdig" -> slutt(d[1].toLong())
                d[2] == "her" -> her.add(d[1].toLong() to d[3])
                d[2] == "skritt" -> skritt.add(d[1].toLong())
                d[2] == "vio" -> vio.add(Vio(d[1].toLong(), d[3].toDouble(), -d[5].toDouble(), d[6] == "1"))
                d[2] == "baand" -> if (d[3].endsWith(" A-B")) mellom[d[3].dropLast(4)] = d[4].toDouble() else Baand.les(d.subList(3, 7).joinToString(";"))?.let { baandet[it.first] = it.second }
                d[2] == "satt" -> satt[d[3]] = Satt(d[5], Grader(d[6].toDouble(), d[7].toDouble()), d[12].toLong())
                d[2] == "plass" -> satt[d[3]]?.plass = Grader(d[4].toDouble(), d[5].toDouble())
                d[2] == "kart" -> if (d[4].toInt() > 0) kartet.add(d[3].toDouble() / d[4].toInt())
                d[2] == "sat" -> brukte.add(d[4].toDouble())
                d[2] == "gga" -> {
                    gga++
                    if (d[3] == "2") egnos++
                }
            }
        } catch (e: RuntimeException) {
            return // den siste linjen kan være kuttet når appen ble stoppet
        }
    }

    private fun slutt(tid: Long) {
        oppgaver.lastOrNull()?.let { if (it.til == Long.MAX_VALUE) it.til = tid }
    }

    private fun fix(d: List<String>) {
        val g = Ramme.tilEuref89(Grader(d[3].toDouble(), d[2].toDouble()), epoke)
        val pl = plan ?: Plan(kjente.values.firstOrNull() ?: g).also { plan = it }
        val m = Maaling(pl.til(g), d[6].toDouble(), d[11].toLong() / 1_000_000, if (d[1] == "FLP") Kilde.FUSED else Kilde.GPS, d[5].toDoubleOrNull(), d[7].toDoubleOrNull(), d[9].toDoubleOrNull())
        (if (m.kilde == Kilde.FUSED) fused else gps).add(m)
    }

    /** Teller bare. Fasen er brukbar når den er gyldig og ikke er brutt siden sist. */
    private fun raa(l: String) {
        val d = l.split(',')
        val s = d.getOrNull(19)?.toIntOrNull() ?: return
        raa++
        if (s and 1 != 0) fase++
        if (s and 6 != 0) brudd++
        if ((d.getOrNull(22)?.toDoubleOrNull() ?: 0.0) in 1.1e9..1.3e9) l5++
    }

    /** Filteret kjørt på nytt over hele turen. feste: tid og sted for «Jeg står her nå», som brukes både framover og bakover. */
    private fun rettet(feste: List<Pair<Long, Punkt>>): Rettet {
        val m = Motor(husk = true)
        val ny = ArrayList<Maaling>()
        var s = 0
        var f = 0
        for (q in gps) {
            while (s < skritt.size && skritt[s] <= q.tid) m.skritt(skritt[s++])
            while (f < feste.size && feste[f].first <= q.tid) m.fest(feste[f].second, 1.0, feste[f++].first)
            val v = m.maaling(q)
            ny.add(Maaling(v.p, v.feil, v.tid, v.kilde))
        }
        while (f < feste.size) m.fest(feste[f].second, 1.0, feste[f++].first)
        return Rettet(ny, m.etterpaa().map { Maaling(it.p, it.feil, it.tid, Kilde.FILTER) })
    }

    private class Rettet(val naa: List<Maaling>, val etterpaa: List<Maaling>)

    /** Resultatet, linje for linje. baand er fasiten for steinene, etter navn. Punktene steinene er målt fra, står i navnet: «Gran 2» er målt fra «Gran A» og «Gran B». */
    fun lag(baand: Map<String, Baand> = emptyMap()): List<String> {
        val ut = ArrayList<String>()
        val pl = plan ?: return listOf("Telefonen fant aldri posisjonen.")
        val sann = kjente.mapValues { pl.til(it.value) }
        val feste = her.mapNotNull { (t, n) -> sann[n]?.let { t to it } }
        val uten = rettet(emptyList())
        val med = rettet(feste)
        fun List<Maaling>.i(o: Oppgave) = filter { it.tid in o.fra..o.til }

        // Å stå stille
        for (o in oppgaver.filter { it.slag == "staa" || it.slag == "punkt" }) {
            val p = sann[o.navn]
            val sted = p ?: Midling.maal(gps.i(o))?.p ?: continue
            ut.add("## Sto ved ${o.navn} (full måling ${if (o.full) "på" else "av"})")
            if (p == null) ut.add("Punktet er ikke kjent. Tallene er spredning, ikke feil.")
            for ((navn, l) in listOf("GPS" to gps, "Androids blanding" to fused, "Vårt filter" to uten.naa)) {
                val t = Sammenlign.mot(sted, l.i(o)) ?: continue
                ut.add("$navn: vanlig feil ${m(t.vanlig)}, snittet bommer ${m(t.midt)}, 95 % under ${m(t.verst)}. ${prosent(t.innenfor)} lå innenfor det som ble lovet (skal være 68 %).")
            }
            val s = listOf(10 to "10 s", 60 to "1 min", 120 to "2 min", 285 to "5 min").mapNotNull { (sek, navn) -> Sammenlign.snitt(sted, gps.i(o), sek)?.let { "$navn ${m(it)}" } }
            if (s.isNotEmpty()) ut.add("Feil når GPS-en måler i: ${s.joinToString(", ")}")
        }

        // «Jeg står her nå», prøvd ved å gjemme ett punkt om gangen
        if (feste.size > 1) {
            val foer = ArrayList<Double>()
            val etter = ArrayList<Double>()
            for (i in feste.indices) {
                val (t, p) = feste[i]
                val andre = feste.filter { abs(it.first - t) > if (it.second == p) 600_000 else 60_000 } // hele stoppet ved punktet gjemmes
                if (andre.isEmpty()) continue
                foer.add(ved(uten.naa, t)?.til(p) ?: continue)
                etter.add(ved(rettet(andre).etterpaa, t)?.til(p) ?: continue)
            }
            if (foer.isNotEmpty()) {
                ut.add("## «Jeg står her nå»")
                ut.add("Hvert kjent punkt ble gjemt, og sporet rettet med de andre. Vanlig feil gikk fra ${m(median(foer))} til ${m(median(etter))} (${foer.size} trykk).")
            }
        }

        steiner(ut, baandet + baand, sann, pl, uten, med, feste)

        for ((sted, m) in mellom) {
            val kart = sann["$sted A"]?.let { a -> sann["$sted B"]?.til(a) } ?: continue
            ut.add("Mellom $sted A og B: ${m(m)} med bånd og ${m(kart)} på kartet." + if (abs(kart - m) > 1) " Minst ett av punktene er dårlig, så feilen til steinene er usikker." else "")
        }

        // Den samme runden to ganger
        val runder = oppgaver.filter { it.slag == "runde" }
        for (i in 1 until runder.size) {
            if (i == 1) ut.add("## Samme runde om igjen")
            for ((navn, l) in listOf("GPS" to gps, "Androids blanding" to fused, "Vårt filter" to uten.naa, "Rettet med kjente punkter" to med.etterpaa)) {
                val (v, w) = Sammenlign.runder(l.i(runder[0]).map { it.p }, l.i(runder[i]).map { it.p }) ?: continue
                ut.add("$navn: runde ${i + 1} lå vanligvis ${m(v)} fra runde 1, og 95 % under ${m(w)}.")
            }
        }
        if (runder.size > 1) ut.add("Dette sier hvor likt det blir, ikke hvor riktig.")

        ut.add("## Om målingen")
        if (brukte.isNotEmpty()) ut.add("${tall(median(brukte), 0)} satellitter i bruk til vanlig.")
        if (gga > 0) ut.add("Telefonen sa at den brukte rettinger (EGNOS eller lignende) i ${prosent(egnos / gga.toDouble())} av tiden.")
        if (raa > 0) ut.add("Råmålinger: ${prosent(l5 / raa.toDouble())} på L5. Fase i ${prosent(fase / raa.toDouble())}, brutt eller nullstilt i ${prosent(brudd / raa.toDouble())}.")
        if (vio.isNotEmpty()) ut.add("Kameraet fulgte med i ${prosent(vio.count { it.sporer } / vio.size.toDouble())} av tiden det var på.")
        ut.add("GPS-stedene er flyttet ${m(Plan(Grader(0.0, 0.0)).let { val g = pl.fra(Punkt(0.0, 0.0)); pl.til(g).til(pl.til(Ramme.tilEuref89(g, epoke))) })} til rammen kartet bruker.")
        return ut
    }

    private fun steiner(ut: MutableList<String>, baand: Map<String, Baand>, sann: Map<String, Punkt>, pl: Plan, uten: Rettet, med: Rettet, feste: List<Pair<Long, Punkt>>) {
        val alle = oppgaver.filter { it.slag == "stein" }
        if (alle.isEmpty()) return
        ut.add("## Steinene")
        val feil = LinkedHashMap<String, ArrayList<Double>>()
        fun legg(maate: String, d: Double?) {
            if (d != null) feil.getOrPut(maate) { ArrayList() }.add(d)
        }
        var steder = 0
        val gikk = ArrayList<Double>()
        for (o in alle) {
            val flokk = o.navn.substringBeforeLast(' ')
            val a = sann["$flokk A"]
            val b = sann["$flokk B"]
            val p = if (a == null || b == null) null else baand[o.navn]?.sted(a, b)
            if (p == null) {
                ut.add(if (o.navn in baand) "${o.navn}: avstandene går ikke opp. Se over dem." else "${o.navn}: skriv inn avstandene, så regnes feilen ut.")
                continue
            }
            steder++
            val her = gps.filter { it.tid in o.fra..o.til }
            legg("Ett trykk", ved(gps, o.fra + 1000)?.til(p))
            legg("Snitt i 10 s", Midling.maal(her.filter { it.tid < o.fra + 10_000 })?.p?.til(p))
            legg("Snitt i 2 min", Midling.maal(her)?.p?.til(p))
            legg("Vårt filter", ved(uten.naa, o.til)?.til(p))
            legg("Rettet med «Jeg står her nå»", Midling.maal(med.etterpaa.filter { it.tid in o.fra..o.til })?.p?.til(p))
            legg("Kamera fra kjent punkt", kamera(o, feste)?.til(p))
            val pekt = satt.values.lastOrNull { it.navn == o.navn }
            legg("Pekt ut med kameraet", pekt?.let { pl.til(it.satt).til(p) })
            legg("Pekt ut og flyttet for hånd", pekt?.let { pl.til(it.plass).til(p) })
            oppgaver.lastOrNull { it.slag == "gaa" && it.navn == o.navn && it.til <= o.fra }?.let { gikk.add((it.til - it.fra) / 1000.0 + 10) }
        }
        for ((maate, l) in feil) ut.add("$maate: ${l.count { it <= 5 }} av ${l.size} innen 5 m. Vanlig feil ${m(median(l))}, verst ${m(l.max())}.")
        val ett = feil["Ett trykk"]
        for (maate in listOf("Rettet med «Jeg står her nå»", "Pekt ut og flyttet for hånd")) {
            val best = feil[maate] ?: continue
            if (steder < 12 || ett == null || best.size < 12) continue
            val inne = best.count { it <= 5 } * 12.0 / best.size
            ut.add("$maate: " + if (inne >= 10 && median(best) <= 0.7 * median(ett)) "kravet er nådd, minst 10 av 12 innen 5 m og minst 30 % bedre enn ett trykk." else if (inne >= 8) "usikkert. Ta én tur til." else "kravet er ikke nådd.")
        }
        if (steder in 1..11) ut.add("$steder steiner er for få til å si om kravet er nådd. Tallene viser hvilken vei det går.")
        val pek = satt.values.filter { it.ms > 0 }.map { it.ms / 1000.0 }
        if (gikk.isNotEmpty() && pek.isNotEmpty()) {
            val flytt = if (kartet.isEmpty()) "" else ", og ${tall(median(kartet) / 1000, 0)} s mer med flytting"
            ut.add("Tid per stein: ${tall(median(gikk), 0)} s å gå dit og trykke, ${tall(median(pek), 0)} s med kameraet$flytt.")
        }
    }

    /**
     * Fra det siste kjente punktet til steinen, målt av kameraet. Kameraet må ha fulgt med uten brudd hele veien.
     * Retningen mot nord finnes fra to kjente punkter når kameraet har vært ved begge, og ellers ved å sammenligne med GPS-sporet.
     */
    private fun kamera(o: Oppgave, feste: List<Pair<Long, Punkt>>): Punkt? {
        val (t, a) = feste.lastOrNull { it.first <= o.fra } ?: return null
        val naa = vio.indexOfFirst { it.tid >= o.fra }.takeIf { it >= 0 && vio[it].tid - o.fra < 3000 } ?: return null
        fun hel(i: Int) = vio[i].sporer && vio[i - 1].sporer && vio[i].tid - vio[i - 1].tid < 3000
        var fra = naa
        while (fra > 0 && hel(fra)) fra--
        var til = naa
        while (til + 1 < vio.size && hel(til + 1)) til++
        val bit = vio.subList(fra, til + 1)
        fun sted(tid: Long) = bit.minByOrNull { abs(it.tid - tid) }?.takeIf { it.sporer && abs(it.tid - tid) < 3000 }?.let { Punkt(it.x, it.y) }
        val start = sted(t) ?: return null
        val slutt = sted(o.fra) ?: return null
        val kjent = feste.mapNotNull { (tid, p) -> sted(tid)?.let { it to p } }
        val lengst = kjent.flatMap { q -> kjent.map { q to it } }.maxByOrNull { (q, r) -> q.second.til(r.second) }
        val grader = if (lengst != null && lengst.first.second.til(lengst.second.second) >= 8) {
            val (q, r) = lengst
            (atan2(r.second.y - q.second.y, r.second.x - q.second.x) - atan2(r.first.y - q.first.y, r.first.x - q.first.x)) * 180 / PI
        } else {
            val par = bit.filterIndexed { i, _ -> i % max(1, bit.size / 300) == 0 }.mapNotNull { v -> ved(gps, v.tid)?.let { Punkt(v.x, v.y) to it } }
            Innretting.finn(par.map { it.first }, par.map { it.second }, 3.0)?.grader ?: return null
        }
        val steg = Innretting.drei(Punkt(slutt.x - start.x, slutt.y - start.y), grader)
        return Punkt(a.x + steg.x, a.y + steg.y)
    }

    private fun ved(l: List<Maaling>, tid: Long): Punkt? {
        var a = 0
        var b = l.size
        while (a < b) {
            val c = (a + b) / 2
            if (l[c].tid < tid) a = c + 1 else b = c
        }
        return listOfNotNull(l.getOrNull(a - 1), l.getOrNull(a)).minByOrNull { abs(it.tid - tid) }?.takeIf { abs(it.tid - tid) < 5000 }?.p
    }

    private fun m(v: Double) = "${tall(v, 1)} m"

    private fun tall(v: Double, d: Int) = String.format(Locale.ROOT, "%.${d}f", v).replace('.', ',')

    private fun prosent(v: Double) = "${tall(v * 100, 0)} %"
}

/** Det telefonen sier om stedet sitt i en GGA-setning. kvalitet: 0 ingen, 1 vanlig, 2 rettet med EGNOS eller lignende, 4 og 5 RTK. */
data class Gga(val kvalitet: Int, val hdop: Double?)

/** Leser GGA fra alle systemer. null for andre setninger, og når sjekksummen er feil. */
fun gga(nmea: String): Gga? {
    val s = nmea.trim()
    val stjerne = s.lastIndexOf('*')
    if (!s.startsWith('$') || stjerne < 7 || s.length < stjerne + 3) return null
    val sum = s.substring(1, stjerne).fold(0) { a, c -> a xor c.code }
    if (s.substring(stjerne + 1, stjerne + 3).toIntOrNull(16) != sum) return null
    val d = s.substring(1, stjerne).split(',')
    if (d.size < 9 || d[0].drop(2) != "GGA") return null
    return Gga(d[6].toIntOrNull() ?: return null, d[8].toDoubleOrNull()?.takeIf { it < 50 }) // 99,99 betyr at den ikke vet
}

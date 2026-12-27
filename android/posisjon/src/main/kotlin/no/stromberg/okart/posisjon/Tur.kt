package no.stromberg.okart.posisjon

/** Ett steg på turen. sekunder er hvor lenge det varer av seg selv, eller null når løperen selv sier fra. full: «full måling» på. kamera: kameraet kan være framme. */
data class Steg(val slag: String, val navn: String, val tittel: String, val tekst: String, val sekunder: Int? = null, val full: Boolean = true, val kamera: Boolean = false)

/** Den felles turen: kjente punkter, steiner og en runde to ganger. Appen viser ett steg om gangen. */
object Tur {
    /** Stedene på turen, ut fra navnene på de kjente punktene: «Gran A» og «Gran B» gir stedet «Gran». */
    fun steder(kjente: List<Kjent>): List<String> = kjente.map { it.navn }.filter { it.endsWith(" A") }.map { it.dropLast(2) }.filter { s -> kjente.any { it.navn == "$s B" } }

    fun steiner(kjente: List<Kjent>): List<String> = steder(kjente).flatMap { s -> (1..4).map { "$s $it" } }

    fun lag(kjente: List<Kjent>): List<Steg> {
        val steder = steder(kjente)
        if (steder.isEmpty()) return emptyList()
        val ut = arrayListOf(Steg("fri", "start", "Stå i det åpne", "Hold telefonen fritt foran deg, med skjermen opp. Ikke i lomma.", 120))
        for ((i, s) in steder.withIndex()) {
            ut += Steg("gaa", "$s A", "Gå til $s A", "Trykk når du står helt inntil punktet.")
            // Fem minutter, med og uten full måling, bare på det siste stedet, så turen ikke blir for lang
            if (i == steder.lastIndex) ut += Steg("staa", "$s A", "Stå ved $s A", "Stå stille i fem minutter. Nå er full måling av.", 300, full = false)
            ut += Steg("staa", "$s A", "Stå ved $s A", "Stå stille. Slå gjerne på kameraet nå, og la det stå på til du er tilbake her.", if (i == steder.lastIndex) 300 else 120, kamera = true)
            for (n in 1..4) {
                if (n == 3) {
                    ut += Steg("gaa", "$s B", "Gå til $s B", "Trykk når du står helt inntil punktet.", kamera = true)
                    ut += Steg("punkt", "$s B", "Stå ved $s B", "Stå stille.", 30, kamera = true)
                }
                ut += Steg("gaa", "$s $n", "Gå til stein $n", "Gå rett dit. Er kameraet på, så hold det fram. Trykk når du står ved steinen, på siden løperen kommer fra.", kamera = true)
                ut += Steg("stein", "$s $n", "Stå ved stein $n", "Stå stille i to minutter.", 120, kamera = true)
            }
            ut += Steg("gaa", "$s A", "Gå tilbake til $s A", "Trykk når du står helt inntil punktet.", kamera = true)
            ut += Steg("punkt", "$s A", "Stå ved $s A", "Stå stille.", 30, kamera = true)
            ut += Steg("pek", "$s A", "Pek ut steinene med kameraet", "Stå ved $s A, eller gå litt nærmere. Trykk «Pek ut steiner», og pek på stein 1 til 4. Dra dem på plass på kartet etterpå. Trykk her når du er ferdig.")
            ut += Steg("baand", s, "Mål med bånd og ta bilder ved $s", "Mål vannrett fra $s A og fra $s B til midten av hver stein. Skriv ned tallene, og om steinen er til høyre eller venstre når du står ved $s A og ser mot $s B. Ta bilder av steinene. Trykk når du er ferdig.")
        }
        for ((navn, stein) in listOf("Steinete 1" to true, "Vanlig 1" to false, "Steinete 2" to true, "Vanlig 2" to false)) {
            ut += Steg("omraade", navn, if (stein) "Finn et område med mye stein" else "Finn vanlig skogbunn uten stein", (if (stein) "Gå rundt kanten av det, hvis det er trygt. Ikke gå ut i ur. " else "") + "Ta tre bilder rett ned og tre framover med kamera-appen. Trykk «Hvor fort kan du løpe her?», og så «Neste».")
        }
        val s = steder.last()
        for (n in 1..2) ut += Steg("runde", "runde $n", "Gå runden, gang $n av 2", if (n == 1) "Gå fra $s A, forbi steinene og $s B, og tilbake. Husk hvor du går. Trykk når du er tilbake." else "Gå nøyaktig den samme veien. Trykk når du er tilbake.")
        return ut
    }

    /** De to øvelsene uten steiner: stå ved de kjente punktene, og gå samme runde to ganger. */
    fun enkel(kjente: List<Kjent>): List<Steg> = buildList {
        add(Steg("fri", "start", "Stå i det åpne", "Hold telefonen fritt foran deg, med skjermen opp. Ikke i lomma.", 120))
        for (navn in kjente.map { it.navn }.ifEmpty { listOf("et fast sted") }) {
            add(Steg("gaa", navn, "Gå til $navn", "Trykk når du står helt inntil."))
            add(Steg("staa", navn, "Stå ved $navn", "Stå stille i fem minutter.", 300, kamera = true))
        }
        for (n in 1..2) add(Steg("runde", "runde $n", "Gå en runde, gang $n av 2", if (n == 1) "Gå i ti minutter, og husk hvor du går. Trykk når du er tilbake." else "Gå nøyaktig den samme veien. Trykk når du er tilbake.", kamera = true))
    }

    /** Så lenge stegene varer til sammen når det går greit å gå mellom dem, i minutter. */
    fun minutter(l: List<Steg>): Int = l.sumOf { it.sekunder ?: when (it.slag) { "runde" -> 240; "baand" -> 840; "pek" -> 240; "omraade" -> 150; else -> 60 } } / 60
}

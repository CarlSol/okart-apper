/// Hvor lenge noen har holdt inne hjelpeknappen. Et kort trykk skal aldri bli et rop om hjelp, heller ikke på en treg telefon.
///
/// Står appen stille, får den ikke vite at fingeren er borte før den går igjen, og da kan tiden på klokka ha gått forbi to sekunder. Derfor teller bare tid der appen har sett etter hele veien, og den må ha gått jevnt en stund til slutt, så et slipp som ligger og venter, blir lest først.
struct Hold {
    static let HOLD = 2.0 // sekunder
    static let HULL = 0.15 // så lenge mellom to ganger er et opphold, og teller ikke
    static let JEVNT = 0.25 // så lenge må den ha gått jevnt etter et opphold

    private var sist: Double
    private var holdt = 0.0
    private var jevnt = 0.0

    /// naa er sekunder på en klokke som aldri går bakover.
    init(_ naa: Double) { sist = naa }

    /// Kalles ofte så lenge fingeren er nede. Sann når den er holdt lenge nok.
    mutating func gaar(_ naa: Double) -> Bool {
        let gikk = naa - sist
        sist = naa
        if gikk > Hold.HULL {
            jevnt = 0
            return false
        }
        holdt += gikk
        jevnt += gikk
        return holdt >= Hold.HOLD && jevnt >= Hold.JEVNT
    }

    /// Fra 0 til 1.
    var del: Double { min(1, holdt / Hold.HOLD) }
}

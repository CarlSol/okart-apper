/// Så lenge hjelpen går foran varslene om poster. Det siste som ble sagt, gjelder, også når det er kortere. Tiden går ut av seg selv, så en side som blir borte, aldri gjør appen stille for godt.
struct Stillhet {
    static let LENGST = 15_000 // ms
    private var til = 0.0

    /// naa er sekunder på en klokke som aldri går bakover.
    mutating func be(_ ms: Int, _ naa: Double) { til = ms == 0 ? 0 : naa + Double(ms) / 1000 }
    func gjelder(_ naa: Double) -> Bool { naa < til }
}

/// Hjelpeknappen, som må holdes inne lenge. Tallene er de samme som i felles/lyd/hjelp.json, på nettsiden og på Android.
///
/// Et kort trykk skal aldri bli et rop om hjelp, heller ikke på en treg telefon. Står appen stille, får den ikke vite at fingeren er borte før den går igjen. Derfor regnes tiden mellom tidspunktene fingeren traff og slapp, og når tiden er ute, venter knappen litt, så et slipp som ligger og venter, blir lest først.
/// Et langt nok trykk går aldri tapt, selv om fingeren alt er borte når appen får vite det.
struct Hold {
    static let SEKUNDER = 10
    static let UTENFOR = 80.0 // så langt utenfor knappen fingeren kan være, i punkter
    static let KO = 0.1 // sekunder den venter når tiden er ute
    static let STAAR = 6.0 // sekunder beskjeden står når den slippes for tidlig
    static let HULL = 0.15 // går det lenger enn dette mellom to ganger, sto appen stille
    static let JEVNT = 0.25 // så lenge må den ha gått jevnt etterpå

    private let ned: Double
    private var sist: Double
    private var jevntFra: Double

    /// Fingeren traff knappen. Alle tidene er sekunder på den samme klokka, som aldri går bakover: ned er tiden på trykket, og naa er når vi fikk vite det.
    init(_ ned: Double, _ naa: Double) { (self.ned, sist, jevntFra) = (ned, naa, naa) }

    /// Kalles ofte så lenge fingeren er nede. Sann når det er et rop om hjelp.
    mutating func gaar(_ naa: Double) -> Bool {
        if naa - sist > Hold.HULL { jevntFra = naa }
        sist = naa
        return naa - ned >= Double(Hold.SEKUNDER) + Hold.KO && naa - jevntFra >= Hold.JEVNT
    }

    /// Fingeren slapp. Sann når den hadde holdt lenge nok.
    func slapp(_ tid: Double) -> Bool { tid - ned >= Double(Hold.SEKUNDER) }

    /// Fra 0 til 1.
    var del: Double { min(1, max(0, (sist - ned) / Double(Hold.SEKUNDER))) }

    /// Sekundene som er igjen: 10, 9 … 1.
    var igjen: Int { min(Hold.SEKUNDER, max(1, Hold.SEKUNDER - Int(max(0, sist - ned)))) }
}

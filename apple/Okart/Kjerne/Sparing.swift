/// Hvor hardt GPS-en skal jobbe.
enum Innsats: String {
    /// Så nøyaktig telefonen kan. Alltid når løperen er i bevegelse.
    case full
    /// Løperen har stått stille lenge, og målingene er gode. Omtrent ti meter holder.
    case rolig
    /// GPS-en har lett lenge uten å finne noe. Den tar en liten pause før den leter igjen.
    case hvile
}

/// Sparer strøm når det ikke går ut over løpet. En post skal aldri gå tapt, så det er strenge krav før GPS-en får jobbe mindre, og den går tilbake til full innsats ved den første målingen som sier noe annet.
/// Målingene kommer like ofte hele tiden. Ellers ville reglene sett et hull i GPS-en.
struct Sparing {
    static let STILLE: Int64 = 120_000 // ms løperen må ha stått stille
    static let FLYTTET = 12.0 // meter. Mer enn dette er ikke stille
    static let GOD = 15.0 // meter feil. Er målingene dårligere, trengs full innsats
    static let LETT: Int64 = 600_000 // ms GPS-en må ha lett uten å finne noe
    static let RUNDE: Int64 = 60_000 // ms. Halvparten av runden leter den, og halvparten hviler den

    private var anker: (x: Double, y: Double, tid: Int64)?
    private let fra: Int64
    private var sistGod: Int64
    private var sisteFeil = Double.infinity
    private let grov: Double

    /// grov er tallet i reglene: målinger med større feil blir ikke brukt.
    init(fra: Int64, grov: Double) {
        self.fra = fra
        sistGod = fra
        self.grov = grov
    }

    /// x og y er meter fra et fast sted. feil er under 0 når telefonen ikke vet hvor den er.
    mutating func maaling(x: Double, y: Double, feil: Double, tid: Int64) {
        guard feil >= 0, feil <= grov, tid >= fra else { return } // det første stedet iPhone sender, kan være gammelt
        if tid - sistGod >= Lop.BORTE_ETTER { anker = nil } // ingen vet om løperen sto stille mens GPS-en var borte
        sistGod = max(sistGod, tid)
        sisteFeil = feil
        if let a = anker, ((x - a.x) * (x - a.x) + (y - a.y) * (y - a.y)).squareRoot() <= Sparing.FLYTTET { return }
        anker = (x, y, tid)
    }

    func innsats(_ naa: Int64) -> Innsats {
        let borte = naa - sistGod
        if borte >= Sparing.LETT { return (borte - Sparing.LETT) % Sparing.RUNDE < Sparing.RUNDE / 2 ? .hvile : .full }
        guard let a = anker, borte < Lop.BORTE_ETTER, sisteFeil <= Sparing.GOD, naa - a.tid >= Sparing.STILLE else { return .full }
        return .rolig
    }
}

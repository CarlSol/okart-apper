import Foundation

/// De to settene med lyder og risting i felles/lyd/varsling.json.
enum Styrke { case kraftig, rolig }

/// Trinnene løperen kan velge. Det første er det vanlige. Tonene er de samme på alle, så løperen kjenner dem igjen.
/// En iPhone lar ingen app skru opp lyden, så «høyest» er så høyt som telefonen står, og de andre er lavere enn det.
enum Lydstyrke: String, CaseIterable {
    case hoyest, hoy, middels, lav

    /// Desibel i høyttaleren, og i hodetelefoner.
    var db: (ute: Double, oret: Double) {
        switch self {
        case .hoyest: return (0, 0)
        case .hoy: return (-8, -4)
        case .middels: return (-16, -8)
        case .lav: return (-26, -12)
        }
    }

    /// Fra 0 til 1.
    func faktor(iOret: Bool) -> Double { pow(10, (iOret ? db.oret : db.ute) / 20) }
}

/// Valget for ristingen. Kraftig kommer i hver runde, og rolig bare i den første.
enum Risting: String, CaseIterable {
    case kraftig, rolig, av

    var sett: Styrke? { self == .av ? nil : self == .rolig ? .rolig : .kraftig }
    var kraft: Double { self == .av ? 0 : self == .rolig ? 0.6 : 1 }
    var gjenta: Bool { self == .kraftig }
}

/// Er det så stille at løperen lett går forbi en post?
func lettAaMiste(_ l: Lydstyrke, _ r: Risting) -> Bool { l == .lav && r == .av }

/// Lyden og ristingen til én hendelse: én runde, og hvor mange ganger den gjentas.
/// De tre viktigste skal være lette å skille, også for den som bare kjenner ristingen:
///   post   raske, lyse pip, og tre lange støt
///   feil   lange, mørke toner nedover, og ett langt støt
///   mål    toner oppover til en lang, og tre korte støt og ett langt
struct Varsling: Equatable {
    struct Tone: Equatable { let hz: Double, ms: Int } // 0 hertz er stille
    struct Stot: Equatable { let fra: Int, ms: Int }

    let toner: [Tone]
    let rist: [Stot]
    let runde: Int // ms. Runden er stille til slutt når tonene er kortere
    let runder: Int
    let styrke: Double // av det høyeste filen kan gi
    var kraft = 1.0 // ristingen, av det sterkeste
    var gjenta = true // kommer ristingen i hver runde?

    static let I_ORET = 0.3 // så høy er lyden høyst i hodetelefoner, så den ikke er høyere enn vanlig musikk
    var igjen: Int? // ms fra varselet begynte til det kommer én gang til, når løperen fortsatt er der

    var ms: Int { runde * runder }

    static func av(_ navn: String, _ styrke: Styrke) -> Varsling? { HJELP[navn] ?? (styrke == .kraftig ? KRAFTIG : ROLIG)[navn] }

    /// Tonene fra det kraftige settet, og ristingen løperen har valgt. Hjelpeknappen følger ikke valget.
    static func valgt(_ navn: String, _ r: Risting) -> Varsling? {
        guard HJELP[navn] == nil, let v = KRAFTIG[navn] else { return HJELP[navn] }
        var ut = Varsling(toner: v.toner, rist: r.sett.flatMap { av(navn, $0)?.rist } ?? [], runde: v.runde, runder: v.runder, styrke: v.styrke, kraft: r.kraft, gjenta: r.gjenta)
        ut.igjen = v.igjen
        return ut
    }

    /// Når støtene kommer, i ms fra varselet begynner.
    var stot: [Stot] { (0..<(gjenta ? runder : 1)).flatMap { nr in rist.map { Stot(fra: nr * runde + $0.fra, ms: $0.ms) } } }

    var utenLyd: Varsling { Varsling(toner: [], rist: rist, runde: runde, runder: runder, styrke: styrke, kraft: kraft, gjenta: gjenta) }
    var utenRisting: Varsling { Varsling(toner: toner, rist: [], runde: runde, runder: runder, styrke: styrke) }

    /// Bare én runde, til den som prøver lyden før start.
    var enRunde: Varsling { Varsling(toner: toner, rist: rist, runde: runde, runder: 1, styrke: styrke, kraft: kraft, gjenta: gjenta) }

    private init(toner: [Tone], rist: [Stot], runde: Int, runder: Int, styrke: Double, kraft: Double = 1, gjenta: Bool = true) {
        self.toner = toner
        self.rist = rist
        self.runde = runde
        self.runder = runder
        self.styrke = styrke
        self.kraft = kraft
        self.gjenta = gjenta
    }

    private init(_ toner: [(Double, Int)], _ rist: [(Int, Int)], runde: Int, runder: Int, igjen: Int? = nil, styrke: Double) {
        self.init(toner: toner.map { Tone(hz: $0.0, ms: $0.1) }, rist: rist.map { Stot(fra: $0.0, ms: $0.1) }, runde: runde, runder: runder, styrke: styrke)
        self.igjen = igjen
    }

    // Tonene ligger mellom 1 og 3 kilohertz. Der er høyttaleren i telefonen sterkest og øret mest følsomt, og stoff i en lomme demper mindre enn for lysere toner
    private static let KRAFTIG: [String: Varsling] = [
        "start": Varsling([(1500, 900)], [(0, 900)], runde: 1000, runder: 1, styrke: 1),
        "post": Varsling([(2100, 110), (0, 40), (2800, 110), (0, 40), (2100, 110), (0, 40), (2800, 110), (0, 40), (2100, 110), (0, 40), (2800, 450), (0, 150), (2100, 110), (0, 40), (2800, 110), (0, 40), (2100, 110), (0, 40), (2800, 110), (0, 40), (2100, 110), (0, 40), (2800, 450)], [(0, 800), (900, 800), (1800, 800)], runde: 2700, runder: 1, igjen: 4500, styrke: 1),
        "feil": Varsling([(1200, 750), (0, 60), (900, 850)], [(0, 1660)], runde: 2000, runder: 1, igjen: 3600, styrke: 1),
        "mål": Varsling([(1500, 170), (0, 40), (1900, 170), (0, 40), (2300, 170), (0, 40), (3000, 1500)], [(0, 400), (500, 400), (1000, 400), (1500, 1300)], runde: 3200, runder: 3, styrke: 1),
        "borte": Varsling([], [(0, 900), (1200, 900), (2400, 900)], runde: 3300, runder: 1, styrke: 1),
    ]

    /// De samme tonene som i felles/bro/bro.json, én gang.
    private static let ROLIG: [String: Varsling] = [
        "start": Varsling([(1400, 500)], [(0, 300)], runde: 600, runder: 1, styrke: 0.6),
        "post": Varsling([(1900, 160), (0, 60), (2500, 300)], [(0, 250), (450, 250)], runde: 800, runder: 1, styrke: 0.6),
        "feil": Varsling([(420, 450)], [(0, 600)], runde: 700, runder: 1, styrke: 0.6),
        "mål": Varsling([(1500, 150), (0, 60), (1900, 150), (0, 60), (2300, 150), (0, 60), (3000, 700)], [(0, 200), (450, 200), (900, 800)], runde: 1900, runder: 1, styrke: 0.6),
        "borte": Varsling([], [(0, 800)], runde: 900, runder: 1, styrke: 0.6),
    ]

    /// Hjelpeknappen i Trygg trening, de samme tallene som i felles/lyd/hjelp.json. Rolige varsler gjelder ikke her.
    ///   hold    hele tiden den holdes inne, i ett: ett pip i sekundet, og to i sekundet til slutt. Slik kommer pipene jevnt også når appen er treg
    ///   sendt   oppover, når tjeneren har svart
    ///   ikke    nedover, når ropet ikke kom fram
    static let HJELP: [String: Varsling] = {
        let rolig = 7, raskt = 6
        var pip: [(Double, Int)] = [], stot: [(Int, Int)] = []
        for i in 0..<rolig + raskt {
            pip += i < rolig ? [(880, 120), (0, 880)] : [(1320, 120), (0, 380)]
            stot.append((i < rolig ? i * 1000 : rolig * 1000 + (i - rolig) * 500, 60))
        }
        return [
            "hold": Varsling(pip, stot, runde: Hold.SEKUNDER * 1000, runder: 1, styrke: 0.9),
            "sendt": Varsling([(660, 150), (990, 150), (1320, 150), (1760, 600)], [(0, 200), (300, 200), (600, 600)], runde: 1200, runder: 1, styrke: 0.9),
            "ikke": Varsling([(440, 350), (220, 700)], [(0, 600), (800, 600)], runde: 1400, runder: 1, styrke: 0.9),
        ]
    }()

    // ---------- lyden ----------
    static let TAKT = 44_100.0 // målinger i sekundet

    /// Én runde som tall fra -1 til 1. En firkantbølge bærer mest lyd av alle når toppen er den samme. Delene over det filen kan gjengi, er tatt bort, så den ikke skurrer.
    var bolge: [Double] {
        var ut: [Double] = []
        ut.reserveCapacity(Int(Double(runde) * Varsling.TAKT / 1000))
        for t in toner {
            let antall = Int(Double(t.ms) * Varsling.TAKT / 1000)
            let deler = t.hz == 0 ? [] : stride(from: 1.0, to: Varsling.TAKT / 2 / t.hz, by: 2).map { $0 }
            for k in 0..<antall {
                let kant = min(1, Double(min(k, antall - k)) / (Varsling.TAKT * 0.005)) // myk kant, så det ikke knepper
                let v = deler.reduce(0.0) { $0 + sin(2 * .pi * $1 * t.hz * Double(k) / Varsling.TAKT) / $1 } * 4 / .pi
                ut.append(max(-1, min(1, v)) * kant * styrke * 0.98)
            }
        }
        let resten = Int(Double(runde) * Varsling.TAKT / 1000) - ut.count
        return ut + [Double](repeating: 0, count: max(0, resten))
    }

    /// En lydfil med én runde. nil når det bare skal riste.
    var wav: Data? {
        if toner.isEmpty { return nil }
        let lyd = bolge, byte = UInt32(lyd.count * 2), takt = UInt32(Varsling.TAKT)
        var d = Data(capacity: 44 + lyd.count * 2)
        func tall<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); tall(36 + byte); d.append(contentsOf: Array("WAVEfmt ".utf8))
        tall(UInt32(16)); tall(UInt16(1)); tall(UInt16(1)); tall(takt); tall(takt * 2); tall(UInt16(2)); tall(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); tall(byte)
        for v in lyd { tall(Int16(v * Double(Int16.max))) }
        return d
    }
}

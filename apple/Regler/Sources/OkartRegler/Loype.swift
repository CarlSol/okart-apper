/// Hva slags sted det er. Tallene er de samme som i pakken.
public enum Slag: Int, Decodable, Sendable {
    case start = 0
    case post = 1
    case maal = 2
}

/// Et sted i utsnittet, i meter fra hjørnet øverst til venstre. y går nedover.
public protocol Punkt {
    var x: Double { get }
    var y: Double { get }
}

/// Et sted i løypa. kode er tallet på posten, og 0 for start og mål.
public struct Sted: Punkt, Decodable, Equatable, Sendable {
    public let slag: Slag
    public let kode: Int
    public let x: Double
    public let y: Double

    public init(slag: Slag, kode: Int, x: Double, y: Double) {
        self.slag = slag
        self.kode = kode
        self.x = x
        self.y = y
    }

    /// Slik stedet står i pakken: [slag, kode, x, y, …], der x og y er desimeter. Resten av listen er tekst til skjermene, og leses ikke her.
    public init(from decoder: Decoder) throws {
        var liste = try decoder.unkeyedContainer()
        slag = try liste.decode(Slag.self)
        kode = try liste.decode(Int.self)
        x = try liste.decode(Double.self) / 10.0
        y = try liste.decode(Double.self) / 10.0
    }

    /// Er dette den samme posten, satt opp to ganger i løypa?
    func samme(_ b: Sted) -> Bool {
        return slag == b.slag && kode == b.kode && langt(self, b) <= 5.0
    }
}

/// Tallene i reglene. De står i hver løype, så de kan endres uten en ny app. Hva de betyr, står i felles/fasit/les-meg.md.
/// Mangler et av dem, kan løypa ikke leses. Appen har ingen egne å bruke i stedet.
public struct Regler: Codable, Equatable, Sendable {
    public let ring: Double
    public let vid: Double
    public let bra: Double
    public let darlig: Double
    public let grov: Double
    public let inner: Double
    public let kort: Double
    public let lenge: Double
    public let minst: Double
    public let fart: Double
    public let slark: Double
    public let uten: Double
    public let hopp: Double
    public let hull: Double
    public let vindu: Double
    public let ute: Double
}

/// Løypa: stedene i rekkefølge, og om postene skal tas slik (rekke) eller som løperen vil.
public struct Loype: Sendable {
    public let rekke: Bool
    public let steder: [Sted]
    public let regler: Regler

    /// For hvert sted: halve veien til den nærmeste andre posten, så to poster aldri kan forveksles. Starten teller ikke, og heller ikke en post som er satt opp to ganger.
    let tak: [Double]

    /// Gir nil når løypa ikke kan brukes. Da må den hentes på nytt.
    public init?(rekke: Bool, steder: [Sted], regler: Regler) {
        if steder.count < 2 || regler.darlig <= regler.bra {
            return nil
        }
        self.rekke = rekke
        self.steder = steder
        self.regler = regler
        var tak: [Double] = []
        for a in steder {
            var minst = Double.infinity
            for b in steder where b.slag != .start && !b.samme(a) {
                minst = min(minst, langt(a, b) / 2.0)
            }
            tak.append(minst)
        }
        self.tak = tak
    }
}

func langt(_ a: some Punkt, _ b: some Punkt) -> Double {
    let dx = b.x - a.x
    let dy = b.y - a.y
    return (dx * dx + dy * dy).squareRoot()
}

/// Hvor stor del av streken fra a til b som ligger i sirkelen rundt c, 0 til 1.
func delInne(_ a: some Punkt, _ b: some Punkt, _ c: some Punkt, _ radius: Double) -> Double {
    let dx: Double = b.x - a.x
    let dy: Double = b.y - a.y
    let fx: Double = a.x - c.x
    let fy: Double = a.y - c.y
    // Streken krysser sirkelen der lengde·t² + 2·mot·t + ute = 0, og t er 0 i a og 1 i b
    let lengde: Double = dx * dx + dy * dy
    let mot: Double = fx * dx + fy * dy
    let ute: Double = fx * fx + fy * fy - radius * radius
    if lengde < 1e-9 {
        return ute <= 0.0 ? 1.0 : 0.0
    }
    let under: Double = mot * mot - lengde * ute
    if under <= 0.0 {
        return 0.0
    }
    let rot: Double = under.squareRoot()
    let inn: Double = max(0.0, (-mot - rot) / lengde)
    let ut: Double = min(1.0, (-mot + rot) / lengde)
    return max(0.0, ut - inn)
}

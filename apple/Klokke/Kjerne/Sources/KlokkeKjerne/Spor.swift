import OkartRegler

/// Et sted løperen har vært. hull betyr at GPS-en var borte, eller at appen sto, rett før: veien hit fra stedet før er ukjent.
public struct Sporpunkt: Punkt, Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let tid: Int64
    public let hull: Bool

    public init(x: Double, y: Double, tid: Int64, hull: Bool = false) {
        self.x = x
        self.y = y
        self.tid = tid
        self.hull = hull
    }
}

/// De stedene i sporet som trengs for å tegne det: minst så mange meter mellom dem, og alltid det første, det siste og begge sidene av et hull.
public func glissent(_ alle: [Sporpunkt], _ minst: Double) -> [Sporpunkt] {
    var ut: [Sporpunkt] = []
    for (i, p) in alle.enumerated() {
        let kant = i == 0 || i == alle.count - 1 || p.hull || alle[i - 1].hull || alle[i + 1].hull
        if kant || meter(ut[ut.count - 1], p) >= minst { ut.append(p) }
    }
    return ut
}

/// Veien tilbake: løperens eget spor, bakover. Den tar aldri en snarvei, og peker aldri dit løperen ikke har gått.
/// Punktene går fra målet til der sporet slutter. Går løperen tilbake, tas de bort bakfra. Går løperen et annet sted, legges de nye til, så veien fortsatt er hel.
public struct Veien: Equatable, Sendable {
    static let fremst = 60.0 // meter bakover i sporet vi leter etter løperen. Lenger unna kan være en annen del av skogen
    static let folger = 30.0 // meter løperen må ha fulgt en eldre del av sporet før vi hopper dit
    static let framme = 15.0
    static let feil = 30.0 // meter lenger å gå enn på det korteste, før vi sier at det er feil vei

    public private(set) var punkter: [Sporpunkt]
    public private(set) var her: Sporpunkt
    private var lengder: [Double] // meter fra målet til hvert punkt
    private var paaVei: [Sporpunkt] = [] // stedene siden siste punkt i sporet, så en avstikker blir med slik den ble gått
    private var eldre: (fra: Int, i: Int)? // en eldre del av sporet løperen kanskje følger
    private var kortest: Double

    /// spor er alt løperen har gått, og maal er plassen i det. Gir nil når det ikke er noe å følge.
    public init?(_ spor: [Sporpunkt], til maal: Int) {
        guard spor.indices.contains(maal), let sist = spor.last, maal < spor.count - 1 else { return nil }
        punkter = Array(spor[maal...])
        her = sist
        lengder = [0]
        for i in 1..<punkter.count { lengder.append(lengder[i - 1] + meter(punkter[i - 1], punkter[i])) }
        kortest = 0
        kortest = igjen
    }

    /// Meter igjen å gå langs sporet.
    public var igjen: Double {
        let sist = punkter.count - 1, m = lengder[sist] + meter(punkter[sist], her)
        return hullForan ? min(m, lengder[sist - 1] + meter(punkter[sist - 1], her)) : m
    }

    public var erFramme: Bool { return igjen <= Veien.framme }
    public var feilVei: Bool { return igjen > kortest + Veien.feil }

    /// Det som er igjen, fra løperen til målet.
    public var linje: [Sporpunkt] {
        return [her] + punkter.reversed()
    }

    /// Løperen er her nå. feil er meter, slik klokka melder den.
    public mutating func gikk(_ p: Sporpunkt, feil: Double) {
        let naer = max(12.0, min(25.0, 1.5 * feil))
        her = p
        let sist = punkter.count - 1, ende = lengder[sist]
        // Leter bakover fra enden, etter det nærmeste stedet. Er flere like nær, vinner det som er nærmest målet
        var i = sist
        var fra: [Double] = [] // meter fra løperen til hvert sted, det siste i sporet først
        while i >= 0 && ende - lengder[i] <= Veien.fremst {
            fra.append(fraStykket(p, i))
            i -= 1
            if punkter[i + 1].hull { break } // aldri over et hull før løperen selv har kommet over det
        }
        let naermest = fra.min() ?? .infinity
        if naermest <= naer, let k = fra.lastIndex(where: { $0 <= min(naer, naermest + 1) }) {
            if k > 0 {
                kutt(sist - k)
                eldre = nil
                kortest = min(kortest, igjen)
                return
            }
            if meter(p, punkter[sist]) > (paaVei.last.map { meter($0, punkter[sist]) } ?? 0) + 3 {
                paaVei.append(p)
            }
            folg(p, naer, til: i)
        } else if hullForan {
            if meter(p, punkter[sist - 1]) <= naer { kutt(sist - 1) } else { folg(p, naer, til: i) }
        } else {
            for q in paaVei + [p] {
                lengder.append(lengder[lengder.count - 1] + meter(punkter[punkter.count - 1], q))
                punkter.append(q)
            }
            paaVei = []
            folg(p, naer, til: i)
        }
        kortest = min(kortest, igjen)
    }

    /// Meter fra p til stykket fra punkt i og bort til det neste. Er p nærmest det neste, hører den til der, og da er svaret avstanden til i.
    private func fraStykket(_ p: Sporpunkt, _ i: Int) -> Double {
        guard i + 1 < punkter.count, !punkter[i + 1].hull else { return meter(p, punkter[i]) }
        let a = punkter[i], c = punkter[i + 1]
        return (p.x - c.x) * (c.x - a.x) + (p.y - c.y) * (c.y - a.y) < 0 ? fraStreken(p, a, c) : meter(p, a)
    }

    /// Har løperen fulgt en eldre del av sporet en stund, er han der, og ikke der sporet sluttet. til er det siste stedet som regnes som eldre.
    private mutating func folg(_ p: Sporpunkt, _ naer: Double, til: Int) {
        var funnet: Int?, kort = naer
        for i in stride(from: 0, through: min(til, eldre?.i ?? til), by: 1) where meter(p, punkter[i]) <= kort { // bare mot målet
            funnet = i
            kort = meter(p, punkter[i])
        }
        guard let j = funnet else { eldre = nil; return }
        let fra = eldre?.fra ?? j
        eldre = (fra, j)
        if lengder[fra] - lengder[j] >= Veien.folger {
            kutt(j)
            eldre = nil
        }
    }

    private mutating func kutt(_ i: Int) {
        punkter.removeSubrange((i + 1)...)
        lengder.removeSubrange((i + 1)...)
        paaVei = []
    }

    /// Stedet pila skal peke mot: så mange meter fram på veien, men aldri forbi et hull i sporet.
    public func mot(_ langt: Double = 20) -> Sporpunkt {
        var m = 0.0, forrige = her
        for p in linje.dropFirst() {
            m += meter(forrige, p)
            forrige = p
            if m >= langt || p.hull { break }
        }
        return forrige
    }

    /// Er det neste stykket et sted der GPS-en var borte? Der vet ingen hvor løperen gikk, så der skal det ikke være noen pil.
    public var hullForan: Bool {
        return punkter.count > 1 && punkter[punkter.count - 1].hull
    }

    public static func == (a: Veien, b: Veien) -> Bool {
        return a.punkter == b.punkter && a.her == b.her
    }
}

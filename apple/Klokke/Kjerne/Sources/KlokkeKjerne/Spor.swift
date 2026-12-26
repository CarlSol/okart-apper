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

/// Veien tilbake: løperens eget spor, bakover. Den tar aldri en snarvei, og peker aldri dit løperen ikke har gått.
/// Punktene går fra målet til stedet der løperen er nå. Går løperen tilbake, tas de bort bakfra. Går løperen et annet sted, legges de nye til, så veien fortsatt er hel.
public struct Veien: Equatable, Sendable {
    static let fremst = 60.0 // meter bakover i sporet vi leter etter løperen. Lenger unna kan være en annen del av skogen
    static let folger = 30.0 // meter løperen må ha fulgt en eldre del av sporet før vi hopper dit
    static let framme = 15.0
    static let feil = 30.0 // meter lenger å gå enn på det korteste, før vi sier at det er feil vei

    public private(set) var punkter: [Sporpunkt]
    public private(set) var her: Sporpunkt
    private var lengder: [Double] // meter fra målet til hvert punkt
    private var utenfor: [Sporpunkt] = [] // der løperen har vært siden sist han var på sporet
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
        var m = lengder[lengder.count - 1], forrige = punkter[punkter.count - 1]
        for p in utenfor { m += meter(forrige, p); forrige = p }
        m += meter(forrige, her)
        return hullForan ? min(m, lengder[lengder.count - 2] + meter(punkter[punkter.count - 2], her)) : m
    }

    public var erFramme: Bool { return igjen <= Veien.framme }
    public var feilVei: Bool { return igjen > kortest + Veien.feil }

    /// Det som er igjen, fra løperen til målet.
    public var linje: [Sporpunkt] {
        return [her] + utenfor.reversed() + punkter.reversed()
    }

    /// Løperen er her nå. feil er meter, slik klokka melder den.
    public mutating func gikk(_ p: Sporpunkt, feil: Double) {
        let naer = max(12.0, min(25.0, 1.5 * feil))
        her = p
        // Leter bakover fra enden. Det punktet som er nærmest målet, vinner
        var i = punkter.count - 1, best = -1
        let ende = lengder[i]
        while i >= 0 && ende - lengder[i] <= Veien.fremst {
            if meter(p, punkter[i]) <= naer || (i + 1 < punkter.count && fraStreken(p, punkter[i], punkter[i + 1]) <= naer) { best = i }
            if punkter[i].hull { break } // aldri over et hull før løperen selv har kommet over det
            i -= 1
        }
        if best < 0, i >= 1, punkter[i].hull, meter(p, punkter[i - 1]) <= naer { best = i - 1 } // på den andre siden av hullet
        if best >= 0 {
            kutt(best)
            eldre = nil
        } else {
            utenfor.append(p)
            folg(p, naer)
        }
        kortest = min(kortest, igjen)
    }

    /// Fulgte løperen en eldre del av sporet en stund, er han der, og ikke der sporet sluttet.
    private mutating func folg(_ p: Sporpunkt, _ naer: Double) {
        var funnet: Int?, kort = naer
        for i in 0...(eldre?.i ?? punkter.count - 1) where meter(p, punkter[i]) <= kort { // bare mot målet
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
        utenfor = []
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
        return a.punkter == b.punkter && a.her == b.her && a.utenfor == b.utenfor
    }
}

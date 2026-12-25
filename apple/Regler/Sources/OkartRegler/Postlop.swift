/// Det som kan skje. Ordene er de nettsiden og fasiten bruker.
public enum Hva: String, Codable, Sendable {
    case post = "post"
    case maal = "mål"
    case annen = "annen" // ved en post som ikke er den neste
    case hull = "hull" // GPS-en har vært borte. Meldes ved den første målingen etterpå, og i er -1
}

/// Slik ble posten tatt. Ordene er de nettsiden bruker.
public enum Hvordan: String, Codable, Sendable {
    case gps = "gps"
    case knapp = "knapp"
    case hoppet = "hoppet" // løperen ga opp å finne den
}

/// Er det grunn til å spørre en gang til før «Jeg er ved posten» gjelder?
public enum Tvil: Sendable {
    case nei
    case uten // telefonen vet ikke hvor den er
    case langt // telefonen mener løperen er et annet sted
}

public struct Hendelse: Equatable, Sendable {
    public let hva: Hva
    public let i: Int
    public let tid: Int64
}

/// m er meter fra posten, slik telefonen så det, og feil er meter, slik den meldte den. Begge er nil når den ikke visste, og når posten er hoppet over.
public struct Tatt: Codable, Equatable, Sendable {
    public let tid: Int64
    public let hvordan: Hvordan
    public let m: Int?
    public let feil: Int?
}

/// Alt som må lagres for å fortsette løpet. Som JSON har den samme form som på nettsiden.
public struct Tilstand: Codable, Equatable, Sendable {
    public internal(set) var start: Int64?
    public internal(set) var slutt: Int64?
    public internal(set) var tatt: [Int: Tatt] = [:] // etter plassen i løypa
    public internal(set) var hull: [[Int64]] = [] // [fra, til] for hver gang GPS-en var borte
    public internal(set) var hjelp: [Int64] = [] // når løperen så hvor han var på kartet

    public init() {}
}

/// Ett løp på en løype. Tar imot målinger og knappetrykk, og svarer med det som skjedde.
/// Tidene er millisekunder og kommer utenfra. i er plassen i loype.steder.
public struct Postlop: Sendable {
    public private(set) var tilstand: Tilstand

    /// Målingene vi begynte å tro på ved den siste målingen. De skal inn i sporet. Et nytt sted som har holdt seg, gir flere på en gang.
    public private(set) var nye: [Maaling] = []

    private let loype: Loype
    private let steder: [Sted]
    private let r: Regler
    private var naer: Naer
    private var sagt: Int? // posten vi sist sa fra om
    private var fraTid: Int64 // da forrige post ble tatt. Det løperen gjorde før, teller ikke for den neste

    /// fra er tilstanden som ble lagret, når løpet skal fortsette etter at appen har stoppet. Løypa må være den samme.
    public init(_ loype: Loype, fra: Tilstand = Tilstand()) {
        self.loype = loype
        steder = loype.steder
        r = loype.regler
        naer = Naer(loype.regler)
        tilstand = fra
        var sist: Int64 = fra.start ?? 0
        for t in fra.tatt.values where t.hvordan != .hoppet { // en post som er hoppet over, flytter den ikke
            sist = max(sist, t.tid)
        }
        fraTid = sist
    }

    public var iGang: Bool {
        return tilstand.start != nil && tilstand.slutt == nil
    }

    /// Postene som ikke er tatt eller hoppet over.
    public var igjen: [Int] {
        return steder.indices.filter { steder[$0].slag == .post && tilstand.tatt[$0] == nil }
    }

    /// Den løperen skal til nå. nil i postplukk, der alle som er igjen, er like gode, og når alt er tatt i en løype uten mål.
    public var neste: Int? {
        if let post = igjen.first {
            return loype.rekke ? post : nil
        }
        return steder.lastIndex(where: { $0.slag == .maal })
    }

    public mutating func begynn(_ tid: Int64) {
        tilstand.start = tid
        fraTid = tid
    }

    public mutating func avslutt(_ tid: Int64) {
        if iGang {
            tilstand.slutt = tid
        }
    }

    /// Løperen så hvor han var på kartet. Det står i resultatet.
    public mutating func hjelp(_ tid: Int64) {
        if iGang {
            tilstand.hjelp.append(tid)
        }
    }

    /// Tar imot en måling. Svaret er det som skjedde, som oftest ingenting. Send også de dårlige.
    public mutating func maaling(_ m: Maaling) -> [Hendelse] {
        nye = []
        guard iGang else {
            return []
        }
        let sist: Int64 = naer.trodd.last?.tid ?? Int64.min
        let svar = naer.legg(m)
        guard svar == .ok || svar == .hull else {
            return []
        }
        nye = naer.trodd.filter { $0.tid > sist }

        var ut: [Hendelse] = []
        if svar == .hull {
            tilstand.hull.append([sist, m.tid])
            ut.append(Hendelse(hva: .hull, i: -1, tid: m.tid))
        }
        if let forrige = sagt, langt(m, steder[forrige]) > naer.ring(loype.tak[forrige]) * r.ute {
            sagt = nil
        }

        let maal = neste
        let mulige: [Int] = maal.map { [$0] } ?? igjen
        if let her = mulige.first(where: { ved($0) }) {
            ut.append(ta(her, m.tid, .gps, m))
            return ut
        }
        if let maal = maal, loype.rekke, sagt == nil {
            for i in igjen where i != maal && !steder[i].samme(steder[maal]) {
                if langt(m, steder[i]) <= naer.ring(loype.tak[i]) && ved(i) {
                    sagt = i
                    ut.append(Hendelse(hva: .annen, i: i, tid: m.tid))
                    break
                }
            }
        }
        return ut
    }

    /// Skal appen spørre en gang til før knapp()? p er den siste målingen, eller nil når den ikke er fersk.
    public func tviler(_ i: Int, _ p: Maaling?) -> Tvil {
        guard let p = p, p.gyldig, p.feil <= r.grov else {
            return .uten
        }
        return langt(p, steder[i]) > r.vid + 1.6 * p.feil ? .langt : .nei // 1,6 ganger feilen er der løperen nesten helt sikkert er
    }

    /// «Jeg er ved posten». p er som i tviler(). Resultatet viser hvor langt unna telefonen mente løperen var.
    /// Gir nil når posten ikke kan tas nå. Det skjer når GPS-en tok den like før trykket kom fram.
    @discardableResult
    public mutating func knapp(_ i: Int, _ tid: Int64, _ p: Maaling?) -> Hendelse? {
        guard iGang, i == neste || igjen.contains(i) else {
            return nil
        }
        return ta(i, tid, .knapp, p)
    }

    /// Løperen gir opp å finne posten. Gjør ingenting når den alt er tatt.
    public mutating func hoppOver(_ i: Int, _ tid: Int64) {
        guard iGang, igjen.contains(i) else {
            return
        }
        tilstand.tatt[i] = Tatt(tid: tid, hvordan: .hoppet, m: nil, feil: nil)
        sagt = nil
    }

    private mutating func ta(_ i: Int, _ tid: Int64, _ hvordan: Hvordan, _ p: Maaling?) -> Hendelse {
        var m: Int?
        var feil: Int?
        if let p = p, p.gyldig {
            m = Int(langt(p, steder[i]).rounded())
            feil = Int(p.feil.rounded())
        }
        tilstand.tatt[i] = Tatt(tid: tid, hvordan: hvordan, m: m, feil: feil)
        sagt = i
        fraTid = tid
        if steder[i].slag == .maal {
            tilstand.slutt = tid
            return Hendelse(hva: .maal, i: i, tid: tid)
        }
        return Hendelse(hva: .post, i: i, tid: tid)
    }

    private func ved(_ i: Int) -> Bool {
        return naer.vedden(steder[i], loype.tak[i], fraTid)
    }
}

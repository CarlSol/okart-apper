import Foundation
import OkartRegler

/// Hvor langt løperen har løpt: summen av rette stykker på minst åtte meter. Ellers ville GPS-en «løpt» mens løperen står stille.
struct Lengde: Equatable {
    private(set) var meter = 0.0
    private(set) var vedPost = 0.0 // lengden da den siste posten ble tatt
    private var sist: Sporpunkt?
    private var nylig: [Sted] = []

    private struct Sted: Equatable { let tid: Int64; let meter: Double }

    mutating func legg(_ p: Sporpunkt) {
        guard let s = sist else { sist = p; nylig = [Sted(tid: p.tid, meter: 0)]; return }
        let d = KlokkeKjerne.meter(s, p)
        if d >= 8 {
            meter += d
            sist = p
        }
        nylig.append(Sted(tid: p.tid, meter: meter))
        while nylig.count > 2 && p.tid - nylig[1].tid >= 30_000 { nylig.removeFirst() }
    }

    mutating func post() { vedPost = meter }

    /// Millisekunder per kilometer i det siste halve minuttet. nil når løperen nesten står stille, eller GPS-en er borte.
    func farten(_ naa: Int64) -> Int64? {
        guard let a = nylig.first, let z = nylig.last, naa - z.tid < 15_000 else { return nil }
        return Tider.perKm(z.tid - a.tid, z.meter - a.meter, minst: 25)
    }
}

/// Tidene løperen kan se på egne sider. Reglene står i felles/tider/les-meg.md, og alle klokkene prøves mot de samme eksemplene.
public struct Tider: Equatable, Sendable {
    public let total: Int64
    public let strekket: Int64
    public let perKm: Int64?
    public let strekketPerKm: Int64?
    public let naaPerKm: Int64?
    public let perPost: Int64?
    public let maal: Int64? // antatt tid på hele løypa
    public let posterIgjen: Int
    public let meterIgjen: Double? // langs strekkene fra forrige post, slik nettsiden måler dem. Står stille på strekket, for ellers røper den hvor løperen er
    public let forsinket: Int64 // så mye mer enn vanlig tok det siste strekket. 0 når det var omtrent som vanlig
    public let siste: [Rad] // de siste strekkene, det nyeste først
    public let lengde: Double

    static func perKm(_ ms: Int64, _ meter: Double, minst: Double = 100) -> Int64? {
        return meter < minst ? nil : Int64(Double(ms) / meter * 1000)
    }

    init(_ p: Pakke, _ l: Postlop, _ lengde: Lengde, _ rader: [Rad], _ naa: Int64) {
        self.init(p.steder, p.rekke, p.lengder, l.tilstand, lengde, rader, naa)
    }

    /// lengder er meter på de strekkene som ikke er luftlinja.
    init(_ steder: [Sted], _ rekke: Bool, _ lengder: [Int: Double] = [:], _ tilstand: Tilstand, _ lengde: Lengde, _ rader: [Rad], _ naa: Int64) {
        let start = tilstand.start ?? naa, slutt = steder.count - 1
        var tatt: [(i: Int, tid: Int64)] = [] // i den rekkefølgen løperen tok dem, og fra start
        for (i, t) in tilstand.tatt where t.hvordan != .hoppet { tatt.append((i, t.tid - start)) }
        tatt.sort { ($0.tid, $0.i) < ($1.tid, $1.i) }
        let poster = tatt.filter { steder[$0.i].slag == .post }.count
        let igjen = steder.indices.filter { steder[$0].slag == .post && tilstand.tatt[$0] == nil }
        func luft(_ a: Int, _ z: Int) -> Double {
            var m = 0.0
            for i in stride(from: a + 1, through: z, by: 1) { m += lengder[i] ?? meter(steder[i - 1], steder[i]) }
            return m
        }
        let sist = tatt.last?.i ?? 0, sistTid = tatt.last?.tid ?? 0
        total = naa - start
        strekket = total - sistTid
        self.lengde = lengde.meter
        perKm = Tider.perKm(total, lengde.meter)
        strekketPerKm = Tider.perKm(strekket, lengde.meter - lengde.vedPost)
        naaPerKm = lengde.farten(naa)
        perPost = poster == 0 ? nil : sistTid / Int64(poster)
        posterIgjen = igjen.count
        meterIgjen = rekke ? luft(sist, slutt) : nil
        siste = tatt.reversed().prefix(4).compactMap { t in rader.first { $0.i == t.i } }

        var fort = 0.0, sent = 0.0 // resten i samme fart fra forrige post, og fra nå når løperen har brukt lengre tid på strekket enn ventet
        if rekke {
            let foer = luft(0, sist), fart: Double = foer < 1 ? 0 : Double(sistTid) / foer
            fort = Double(sistTid) + fart * luft(sist, slutt)
            sent = Double(total) + fart * luft(igjen.first ?? slutt, slutt)
            maal = poster < 2 || foer < 1 ? nil : Int64(max(fort, sent))
        } else {
            let fart: Double = poster == 0 ? 0 : Double(sistTid) / Double(poster)
            let rest = igjen.count + (steder[slutt].slag == .maal ? 1 : 0)
            fort = Double(sistTid) + fart * Double(rest)
            sent = Double(total) + fart * Double(max(0, rest - 1))
            maal = poster < 2 ? nil : Int64(max(fort, sent))
        }

        var strekk: [(ms: Double, m: Double)] = [], forrige = (i: 0, tid: Int64(0))
        for t in tatt {
            strekk.append((Double(t.tid - forrige.tid), rekke ? luft(forrige.i, t.i) : meter(steder[forrige.i], steder[t.i])))
            forrige = t
        }
        let fart = strekk.dropLast().filter { $0.m >= 1 }.map { $0.ms / $0.m }.sorted()
        if strekk.count >= 3, fart.count >= 2, let s = strekk.last, s.m >= 1 {
            let k = fart.count / 2, midt: Double = fart.count % 2 == 1 ? fart[k] : (fart[k - 1] + fart[k]) / 2
            let vanlig = midt * s.m, mer = s.ms - vanlig
            forsinket = mer > 30_000 && mer > vanlig / 4 ? Int64(mer) : 0
        } else {
            forsinket = 0
        }
    }
}

extension Tider {
    /// «6:30», eller en strek når klokka ikke vet det ennå.
    public static func tekst(_ ms: Int64?) -> String { return ms.map { Klokke.klokke($0) } ?? "–" }

    /// «1,2 km» eller «350 m».
    public static func langt(_ m: Double) -> String {
        if m < 995 { return "\(Int((m / 10).rounded()) * 10)\u{A0}m" }
        let t = Int((m / 100).rounded())
        return "\(t / 10),\(t % 10)\u{A0}km"
    }

    /// Hele minutter, for svaret er bare omtrent.
    public static func omtrent(_ ms: Int64) -> String {
        let m = max(1, (ms + 30_000) / 60_000)
        return m < 60 ? "\(m)\u{A0}min" : "\(m / 60)\u{A0}t \(m % 60)\u{A0}min"
    }
}

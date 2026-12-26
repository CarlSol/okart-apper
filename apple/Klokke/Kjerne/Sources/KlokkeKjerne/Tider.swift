import Foundation
import OkartRegler

/// Hvor langt løperen har løpt. Et nytt sted teller først når det er fem meter fra det forrige, ellers ville GPS-en «løpt» mens løperen står stille.
struct Lengde: Equatable {
    static let steg = 5.0
    static let naa: Int64 = 30_000 // farten «nå» er snittet av så mange ms
    private var talt = 0.0
    private var rest = 0.0 // fra det siste stedet som teller, til der løperen er nå
    var meter: Double { return talt + rest }
    private(set) var vedPost = 0.0 // lengden da den siste posten ble tatt
    private var sist: Sporpunkt?
    private var nylig: [Sted] = []

    private struct Sted: Equatable { let tid: Int64; let meter: Double }

    mutating func legg(_ p: Sporpunkt) {
        if let s = sist {
            let d = KlokkeKjerne.meter(s, p)
            if d >= Lengde.steg {
                talt += d
                rest = 0
                sist = p
            } else {
                rest = d
            }
        } else {
            sist = p
        }
        nylig.append(Sted(tid: p.tid, meter: meter))
        while nylig.count > 2 && p.tid - nylig[1].tid >= Lengde.naa { nylig.removeFirst() }
    }

    mutating func post() { vedPost = meter }

    /// Millisekunder per kilometer akkurat nå. nil når løperen nesten står stille, eller GPS-en er borte.
    func farten(_ naa: Int64) -> Int64? {
        guard let a = nylig.first, let z = nylig.last, naa - z.tid < 15_000, z.tid - a.tid >= 10_000 else { return nil }
        return Tider.perKm(z.tid - a.tid, z.meter - a.meter, minst: 15)
    }
}

/// Tidene løperen kan se på egne sider. Regnes likt på alle klokkene:
///   per kilometer     tid delt på lengden løperen har løpt. Vises først etter 100 meter, og på strekket etter 50
///   per post          tiden da den siste posten ble tatt, delt på hvor mange som er tatt
///   omtrent i mål     tiden per meter luftlinje fram til den siste posten, ganget med luftlinjen som er igjen. Først etter to poster, og ikke i postplukk
///   meter igjen       luftlinjen i løypa fra den siste posten løperen tok. Den sier altså ikke hvor langt det er til posten akkurat nå
/// Poster løperen har hoppet over, er ikke med i luftlinjen.
public struct Tider: Equatable, Sendable {
    public let total: Int64
    public let strekket: Int64
    public let perKm: Int64?
    public let strekketPerKm: Int64?
    public let naaPerKm: Int64?
    public let perPost: Int64?
    public let maal: Int64? // omtrent så lang tid bruker løperen på hele løypa
    public let posterIgjen: Int
    public let meterIgjen: Double?
    public let siste: [Rad] // de siste strekkene, det nyeste først
    public let lengde: Double

    static func perKm(_ ms: Int64, _ meter: Double, minst: Double) -> Int64? {
        guard meter >= minst else { return nil }
        let v = Double(ms) / meter * 1000
        return v < 3_600_000 ? Int64(v) : nil // over en time per kilometer er ikke løping
    }

    init(_ p: Pakke, _ l: Postlop, _ lengde: Lengde, _ rader: [Rad], _ naa: Int64) {
        let start = l.tilstand.start ?? naa
        let tatt = l.tilstand.tatt.filter { $0.value.hvordan != .hoppet && p.steder[$0.key].slag == .post }
        let sist = tatt.max { $0.value.tid < $1.value.tid }
        total = naa - start
        strekket = naa - (sist?.value.tid ?? start)
        self.lengde = lengde.meter
        perKm = Tider.perKm(total, lengde.meter, minst: 100)
        strekketPerKm = Tider.perKm(strekket, lengde.meter - lengde.vedPost, minst: 50)
        naaPerKm = lengde.farten(naa)
        perPost = sist.map { ($0.value.tid - start) / Int64(tatt.count) }
        posterIgjen = l.igjen.count
        siste = Array(rader.filter { r in r.tatt && tatt[r.i] != nil }.sorted { (tatt[$0.i]?.tid ?? 0) > (tatt[$1.i]?.tid ?? 0) }.prefix(4))
        guard p.rekke else { meterIgjen = nil; maal = nil; return }
        let gjort: [Int] = [0] + tatt.keys.sorted()
        let ved: Int = gjort[gjort.count - 1], igjenNaa = Set(l.igjen)
        let rest: [Int] = [ved] + p.steder.indices.filter { $0 > ved && (igjenNaa.contains($0) || p.steder[$0].slag == .maal) }
        func langt(_ v: [Int]) -> Double {
            var m = 0.0
            for (a, z) in zip(v, v.dropFirst()) { m += meter(p.steder[a], p.steder[z]) }
            return m
        }
        let igjen = langt(rest), foer = langt(gjort)
        meterIgjen = igjen
        guard tatt.count >= 2, let s = sist, foer >= 50 else { maal = nil; return }
        let perMeter = Double(s.value.tid - start) / foer
        let etterNeste = rest.count > 2 ? langt(Array(rest.dropFirst())) : 0
        // Bruker løperen lenger tid på strekket enn ventet, flyttes målet etter hvert som tiden går
        let ventet: Double = Double(s.value.tid - start) + perMeter * igjen
        let tidligst: Double = Double(naa - start) + perMeter * etterNeste
        maal = Int64(max(ventet, tidligst))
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

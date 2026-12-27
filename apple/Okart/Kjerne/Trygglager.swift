import Foundation
#if canImport(Glibc)
import Glibc
#endif

/// Et sted slik tjeneren vil ha det: tid, bredde, lengde og feil i hele meter.
struct Tryggsted: Equatable {
    let tid: Int64, lat: Double, lon: Double, feil: Int

    var json: Json { .liste([.nr(tid), .nr(rund(lat)), .nr(rund(lon)), .nr(feil)]) }

    init(tid: Int64, lat: Double, lon: Double, feil: Int) { (self.tid, self.lat, self.lon, self.feil) = (tid, lat, lon, feil) }

    init(_ j: Json) throws {
        guard let l = j.somListe, l.count == 4, let tid = l[0].somHeltall, let lat = l[1].somDesimal, let lon = l[2].somDesimal, let feil = l[3].somHeltall else { throw UgyldigJson() }
        self.init(tid: tid, lat: lat, lon: lon, feil: Int(clamping: feil))
    }

    /// Meter til et annet sted. Nøyaktig nok på korte avstander.
    func meter(_ b: Tryggsted) -> Double {
        let nord = b.lat - lat, ost = (b.lon - lon) * cos(lat * .pi / 180)
        return (nord * nord + ost * ost).squareRoot() * 111_195
    }

    private func rund(_ v: Double) -> Double { (v * 1e5).rounded() / 1e5 }
}

/// En melding som ikke er kommet fram. laget er når den ble til.
struct Melding {
    let n: Int64, laget: Int64, p: [Tryggsted], b: Int?, g: String, h: Int64

    private var felt: [Json.Felt] {
        [.init(navn: "n", verdi: .nr(n)), .init(navn: "p", verdi: .liste(p.map(\.json))), .init(navn: "b", verdi: b.map { Json.nr($0) } ?? .null), .init(navn: "g", verdi: .tekst(g)), .init(navn: "h", verdi: .nr(h))]
    }

    var lagres: Json { .objekt(felt + [.init(navn: "laget", verdi: .nr(laget))]) }

    /// Slik den sendes. naa er klokka når den går, og ko er hvor mange andre som venter.
    func sendes(_ naa: Int64, _ ko: Int) -> String { Json.objekt(felt + [.init(navn: "naa", verdi: .nr(naa)), .init(navn: "ko", verdi: .nr(ko))]).utskrift }

    static func lagret(_ j: Json) throws -> Melding {
        Melding(n: try j.hentHeltall("n"), laget: try j.hentHeltall("laget"), p: try (j["p"]?.somListe ?? []).map(Tryggsted.init), b: try j.valgfrittHeltall("b").map { Int(clamping: $0) }, g: try j.hentTekst("g"), h: try j.hentHeltall("h"))
    }
}

/// Det telefonen husker om Trygg trening, så den fortsetter etter at appen eller telefonen har vært stoppet:
///   okt      billetten, numrene, hjelpen og det siste svaret. Byttes i ett, så den aldri er halv
///   slutt    bare hvorfor treningen sluttet, og når
///   ko/<n>   én fil for hver melding som ikke er kommet fram. Slettes når tjeneren har svart
/// Mappen finnes ikke når delen ikke er i bruk.
final class Trygglager {
    let mappe: URL
    private var ko: URL { mappe.appendingPathComponent("ko", isDirectory: true) }
    /// Kjøres når mappen er laget. Appen sier der at den ikke skal til iCloud.
    var nyMappe: ((URL) -> Void)?

    init(_ mappe: URL) { self.mappe = mappe }

    func okt() -> Json? { les(mappe.appendingPathComponent("okt")) }
    func slutt() -> Json? { les(mappe.appendingPathComponent("slutt")) }
    func skrivOkt(_ o: Json) throws { try skriv(mappe.appendingPathComponent("okt"), o.utskrift) }

    /// Køen. En ødelagt fil tas bort.
    func koen() -> [Int64: Melding] {
        var ut: [Int64: Melding] = [:]
        for navn in (try? FileManager.default.contentsOfDirectory(atPath: ko.path)) ?? [] {
            let f = ko.appendingPathComponent(navn)
            if let j = les(f), let m = try? Melding.lagret(j), navn == String(m.n) { ut[m.n] = m } else { try? FileManager.default.removeItem(at: f) }
        }
        return ut
    }

    func legg(_ m: Melding) throws { try skriv(ko.appendingPathComponent(String(m.n)), m.lagres.utskrift) }
    func fjern(_ n: Int64) { try? FileManager.default.removeItem(at: ko.appendingPathComponent(String(n))) }

    /// Treningen er slutt. Alt som sier hvem barnet er og hvor det har vært, slettes.
    func slettAlt(_ slutt: Json?) {
        try? FileManager.default.removeItem(at: mappe)
        if let slutt { try? skriv(mappe.appendingPathComponent("slutt"), slutt.utskrift) }
    }

    private func les(_ f: URL) -> Json? { (try? String(contentsOf: f, encoding: .utf8)).flatMap { Json($0) } }

    private func skriv(_ til: URL, _ tekst: String) throws {
        if !FileManager.default.fileExists(atPath: til.deletingLastPathComponent().path) {
            try FileManager.default.createDirectory(at: til.deletingLastPathComponent(), withIntermediateDirectories: true)
            nyMappe?(mappe)
        }
        let ny = til.appendingPathExtension("ny")
        guard FileManager.default.createFile(atPath: ny.path, contents: nil) else { throw FulltLager() }
        let f = try FileHandle(forWritingTo: ny)
        defer { try? f.close() }
        try f.write(contentsOf: Data(tekst.utf8))
        try f.synchronize()
        guard rename(ny.path, til.path) == 0 else { throw FulltLager() }
    }
}

/// Klokka til Trygg trening, i ms siden 1970. Den bygger på tiden siden telefonen ble slått på, så den hopper ikke når noen stiller telefonen.
/// Alle tidene tjeneren får, kommer herfra. Tjeneren regner ut hvor mye den går feil, og da må den gå jevnt.
final class Tryggklokke {
    static let TIDLIGST: Int64 = 1_750_000_000_000
    private let vegg: () -> Int64, gaatt: () -> Int64, oppstart: () -> String
    private var forskjell: Int64 = 0
    /// Er telefonen slått av og på siden appen sist gikk?
    private(set) var omstartet = false

    /// vegg er den vanlige klokka, gaatt er tiden siden telefonen ble slått på, og oppstart er en tekst som er ny hver gang den slås på.
    init(vegg: @escaping () -> Int64, gaatt: @escaping () -> Int64, oppstart: @escaping () -> String) {
        (self.vegg, self.gaatt, self.oppstart) = (vegg, gaatt, oppstart)
        nullstill()
    }

    func naa() -> Int64 { gaatt() + forskjell }

    /// En ny trening: begynn på den vanlige klokka. En telefon kan ha glemt året, og tjeneren tar ikke imot en tid fra før 2001.
    func nullstill() { forskjell = max(vegg(), Tryggklokke.TIDLIGST) - gaatt() }

    var lagres: Json {
        .objekt([.init(navn: "oppstart", verdi: .tekst(oppstart())), .init(navn: "gaatt", verdi: .nr(gaatt())), .init(navn: "forskjell", verdi: .nr(forskjell)), .init(navn: "skjev", verdi: .nr(naa() - vegg())), .init(navn: "sist", verdi: .nr(naa()))])
    }

    /// Appen har vært stoppet. Er telefonen slått på igjen siden, regnes tiden fra den vanlige klokka og hvor skjev den var. Den går aldri bakover.
    func les(_ j: Json) throws {
        let foer = try j.hentHeltall("forskjell"), skjev = try j.hentHeltall("skjev"), sist = try j.hentHeltall("sist")
        omstartet = try j.hentTekst("oppstart") != oppstart() || gaatt() < (try j.hentHeltall("gaatt"))
        forskjell = omstartet ? max(vegg() + skjev, sist) - gaatt() : foer
    }
}

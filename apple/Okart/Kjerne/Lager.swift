import Foundation
import OkartRegler
#if canImport(Glibc)
import Glibc
#endif

struct FulltLager: Error {}

/// Løpene på telefonen. Hvert løp er tre filer:
///   <id>.lop       det siden sendte. Skrives én gang
///   <id>.tilstand  det som har skjedd. Byttes i ett, så den aldri er halv
///   <id>.spor      en linje for hver måling: tid x y feil
/// Filene har den vanlige låsen til iPhone: de kan skrives mens telefonen er låst, så lenge den har vært låst opp én gang siden den ble slått på.
final class Lager {
    static let HOYST = 2000 // målinger om gangen til siden
    static let BEHOLD = 20
    let mappe: URL
    /// Så mange ganger noe er skrevet til fil. Brukes til å måle hva appen gjør.
    private(set) var skrevet = 0

    init(_ mappe: URL) {
        self.mappe = mappe
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
    }

    private func fil(_ id: String, _ slag: String) -> URL { mappe.appendingPathComponent("\(id).\(slag)") }

    func nytt(_ lop: Lop) throws {
        do {
            try skrivHel(fil(lop.id, "lop"), lop.fast.utskrift, trygt: true)
            guard FileManager.default.createFile(atPath: fil(lop.id, "spor").path, contents: nil) else { throw FulltLager() }
            try skriv(lop, trygt: true)
        } catch {
            slett(lop.id)
            throw error
        }
    }

    /// trygt: venter til telefonen har lagt det helt på plass, så det tåler at den går tom for strøm. Det koster litt, så det gjøres bare når noe har skjedd.
    func skriv(_ lop: Lop, trygt: Bool) throws { try skrivHel(fil(lop.id, "tilstand"), lop.lagres().utskrift, trygt: trygt) }

    private func skrivHel(_ til: URL, _ tekst: String, trygt: Bool) throws {
        let ny = til.appendingPathExtension("ny")
        guard FileManager.default.createFile(atPath: ny.path, contents: nil) else { throw FulltLager() }
        let f = try FileHandle(forWritingTo: ny)
        defer { try? f.close() }
        try f.write(contentsOf: Data(tekst.utf8))
        if trygt { try f.synchronize() }
        guard rename(ny.path, til.path) == 0 else { throw FulltLager() }
        skrevet += 1
    }

    func leggSpor(_ id: String, _ nye: [Maaling]) throws {
        if nye.isEmpty { return }
        let f = try FileHandle(forWritingTo: fil(id, "spor"))
        defer { try? f.close() }
        try f.seekToEnd()
        try f.write(contentsOf: Data(nye.map { "\($0.tid) \(rund($0.x)) \(rund($0.y)) \(rund($0.feil))\n" }.joined().utf8))
        skrevet += 1
    }

    /// Ble appen stoppet midt i en linje, tas den halve linja bort.
    func rettSpor(_ id: String) {
        guard let d = try? Data(contentsOf: fil(id, "spor")), let f = try? FileHandle(forWritingTo: fil(id, "spor")) else { return }
        let slutt = d.lastIndex(of: 0x0a).map { d.distance(from: d.startIndex, to: $0) + 1 } ?? 0
        try? f.truncate(atOffset: UInt64(slutt))
        try? f.close()
    }

    func spor(_ id: String, _ fra: Int) -> Json {
        let linjer = ((try? String(contentsOf: fil(id, "spor"), encoding: .utf8)) ?? "").split(separator: "\n").dropFirst(max(0, fra)).prefix(Lager.HOYST)
        return .liste(linjer.compactMap { l in
            let d = l.split(separator: " ")
            guard d.count == 4, Int64(d[0]) != nil, d.dropFirst().allSatisfy({ Double($0)?.isFinite == true }) else { return nil }
            return Json.liste(d.map { Json.tall(String($0)) })
        })
    }

    func les(_ id: String) -> Lop? {
        guard erUuid(id), let fast = json(fil(id, "lop")), let endret = json(fil(id, "tilstand")) else { return nil }
        return Lop.lagret(fast, endret)
    }

    private func json(_ f: URL) -> Json? { (try? String(contentsOf: f, encoding: .utf8)).flatMap { Json($0) } }

    /// Alle løpene, det nyeste først.
    func alle() -> [Lop] {
        let navn = (try? FileManager.default.contentsOfDirectory(atPath: mappe.path)) ?? []
        return navn.filter { $0.hasSuffix(".lop") }.compactMap { les(String($0.dropLast(4))) }.sorted { ($0.tilstand.start ?? 0) > ($1.tilstand.start ?? 0) }
    }

    func slett(_ id: String) {
        guard erUuid(id) else { return }
        for slag in ["lop", "tilstand", "spor", "lop.ny", "tilstand.ny"] { try? FileManager.default.removeItem(at: fil(id, slag)) }
    }

    /// Beholder de siste løpene til hver person.
    func rydd() {
        for l in Dictionary(grouping: alle(), by: { $0.hvem }).values { l.dropFirst(Lager.BEHOLD).forEach { slett($0.id) } }
    }

    private func rund(_ v: Double) -> Double { (v * 10).rounded() / 10 }
}

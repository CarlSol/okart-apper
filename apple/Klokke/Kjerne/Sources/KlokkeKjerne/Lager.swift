import Foundation
import OkartRegler

/// En løype som ligger på klokka.
public struct Lagret: Codable, Equatable, Sendable {
    public let id: String
    public let navn: String
    public let kart: String
    public let billett: String // åpner kartet hos O-kart i to timer
}

/// Løpet som går, eller som ikke er lagret i Trening ennå.
struct LagretLop: Codable, Equatable {
    var id: String
    var sist: Int64 // den siste gode målingen
    var tilstand: Tilstand
    var visning: Int
    var vei: Bool // «Vis veien tilbake» er brukt
    var lagres: Bool? // løperen har sagt ja til Trening, men klokka har ikke fått bekreftet at turen ligger der
}

/// Det som ligger på klokka når appen er lukket, som filer i én mappe:
///   loyper.json     de siste løypene, den nyeste først
///   valg.json       rolig varsling, puls, og sidene løperen ikke vil ha
///   <id>.json       løypa slik den kom
///   <id>.okk        løypa med kartet
///   lop.json        løpet som går
///   spor.txt        sporet i det løpet, én linje per sted: tid, x, y, hull, breddegrad, lengdegrad og feil
public final class Lager {
    static let mange = 5
    private let mappe: URL
    private let filer = FileManager.default

    public init(_ mappe: URL) {
        self.mappe = mappe
        try? filer.createDirectory(at: mappe, withIntermediateDirectories: true)
    }

    private func fil(_ navn: String) -> URL { return mappe.appendingPathComponent(navn) }
    private func les(_ navn: String) -> Data? { return try? Data(contentsOf: fil(navn)) }

    private func skriv(_ navn: String, _ d: Data) -> Bool {
        do { try d.write(to: fil(navn), options: .atomic); return true } catch { return false }
    }

    private func slettFil(_ navn: String) { try? filer.removeItem(at: fil(navn)) }

    /// Navnet på filene. id kommer fra nettet, så bare bokstaver og tall slipper gjennom.
    private func trygt(_ id: String) -> String {
        return String(id.unicodeScalars.filter { ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) }.map(Character.init).prefix(40))
    }

    private func les<T: Decodable>(_ type: T.Type, _ navn: String) -> T? {
        return les(navn).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    // Skjermen spør om disse hvert sekund, så de leses bare én gang
    public private(set) lazy var loyper: [Lagret] = les([Lagret].self, "loyper.json") ?? []

    private func settLoyper(_ l: [Lagret]) -> Bool {
        loyper = l
        return (try? JSONEncoder().encode(l)).map { skriv("loyper.json", $0) } ?? false
    }

    /// Legger løypa øverst. Den samme løypa sendt på nytt tar plassen til den gamle. Svarer false når klokka er full.
    func legg(_ json: Data, _ p: Pakke, _ billett: String) -> Bool {
        slett(p.id)
        var alle = loyper
        while alle.count >= Lager.mange { slett(alle[alle.count - 1].id); alle = loyper }
        guard skriv("L" + trygt(p.id) + ".json", json) else { return false }
        return settLoyper([Lagret(id: p.id, navn: p.navn, kart: p.kart, billett: billett)] + alle)
    }

    func loype(_ id: String) -> Data? { return les("L" + trygt(id) + ".json") }
    func kart(_ id: String) -> Data? { return les("L" + trygt(id) + ".okk") }
    func leggKart(_ id: String, _ d: Data) -> Bool { return skriv("L" + trygt(id) + ".okk", d) }

    func slett(_ id: String) {
        slettFil("L" + trygt(id) + ".json")
        slettFil("L" + trygt(id) + ".okk")
        let alle = loyper, uten = alle.filter { $0.id != id }
        if uten.count != alle.count { _ = settLoyper(uten) }
    }

    // ---------- valg ----------
    private struct Valgt: Codable {
        var rolig = false
        var puls = false
        var avslaatt: [Bildevalg] = []
    }

    private lazy var valgt: Valgt = les(Valgt.self, "valg.json") ?? Valgt()
    private func husk() { if let d = try? JSONEncoder().encode(valgt) { _ = skriv("valg.json", d) } }

    var rolig: Bool {
        get { return valgt.rolig }
        set { valgt.rolig = newValue; husk() }
    }

    var puls: Bool {
        get { return valgt.puls }
        set { valgt.puls = newValue; husk() }
    }

    /// Sidene løperen ikke vil ha med.
    var avslaatt: [Bildevalg] {
        get { return valgt.avslaatt }
        set { valgt.avslaatt = newValue; husk() }
    }

    // ---------- løpet ----------
    var lop: LagretLop? {
        get { return les(LagretLop.self, "lop.json") }
        set {
            if let l = newValue, let d = try? JSONEncoder().encode(l) { _ = skriv("lop.json", d) } else { slettFil("lop.json"); slettFil("spor.txt") }
        }
    }

    /// Legger de nye stedene til sporet. Går strømmen midt i en linje, mister vi bare den.
    func leggSpor(_ nye: [Gaatt]) {
        guard !nye.isEmpty else { return }
        let d = Data(nye.map { "\n\($0.punkt.tid) \($0.punkt.x) \($0.punkt.y) \($0.punkt.hull ? 1 : 0) \($0.lat) \($0.lon) \($0.feil)" }.joined().utf8)
        if let f = try? FileHandle(forWritingTo: fil("spor.txt")) {
            defer { try? f.close() }
            if (try? f.seekToEnd()) != nil { try? f.write(contentsOf: d) }
        } else {
            _ = skriv("spor.txt", d)
        }
    }

    var spor: [Gaatt] {
        guard let d = les("spor.txt") else { return [] }
        return String(decoding: d, as: UTF8.self).split(separator: "\n").compactMap { linje in
            let t = linje.split(separator: " ")
            guard t.count == 7, let tid = Int64(t[0]), let x = Double(t[1]), let y = Double(t[2]), let lat = Double(t[4]), let lon = Double(t[5]), let feil = Double(t[6]) else { return nil }
            return Gaatt(punkt: Sporpunkt(x: x, y: y, tid: tid, hull: t[3] == "1"), lat: lat, lon: lon, feil: feil)
        }
    }
}

/// Et sted i sporet med GPS-en ved siden av, så turen kan lagres i Trening med rute.
public struct Gaatt: Equatable, Sendable {
    public let punkt: Sporpunkt
    public let lat: Double
    public let lon: Double
    public let feil: Double
}

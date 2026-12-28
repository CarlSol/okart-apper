import Darwin
import Foundation

/// Det bare prøvene i simulatoren bruker: valg når appen starter, og en logg over hva den gjør. Stedet skrives aldri ned. Er tomt i utgavene som sendes ut (se «KROK» i Okart.xcodeproj).
enum Krok {
    struct Antall { var steder = 0, ukjent = 0, vink = 0, varsler = 0 }
    static var antall = Antall()

    #if KROK
    private static let ord = ProcessInfo.processInfo.arguments
    private static let ko = DispatchQueue(label: "krok")
    private static let fil = URL.applicationSupportDirectory.appendingPathComponent("krok.txt")

    static func har(_ navn: String) -> Bool { ord.contains("-" + navn) }
    static func verdi(_ navn: String) -> String? { ord.firstIndex(of: "-" + navn).flatMap { $0 + 1 < ord.count ? ord[$0 + 1] : nil } }

    /// Kode som kjøres i siden når den er åpnet. Skjermprøvene sender den som base64, for hermetegn blir borte på veien.
    static var kode: String? { verdi("js") ?? verdi("js64").flatMap { Data(base64Encoded: $0) }.map { String(decoding: $0, as: UTF8.self) } }

    static func start() {
        if har("nullstill") {
            try? FileManager.default.removeItem(at: fil)
            for mappe in ["lop", "trygg", "tur"] { try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appendingPathComponent(mappe)) }
        }
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        logg("oppstart")
    }

    static func logg(_ tekst: String) {
        let linje = "\(Int(Date().timeIntervalSince1970 * 1000)) \(tekst)\n"
        ko.async {
            if !FileManager.default.fileExists(atPath: fil.path) { _ = FileManager.default.createFile(atPath: fil.path, contents: nil) }
            guard let f = try? FileHandle(forWritingTo: fil) else { return }
            _ = try? f.seekToEnd()
            try? f.write(contentsOf: Data(linje.utf8))
            try? f.close()
        }
    }

    /// Hva appen har gjort siden den startet: tiden prosessoren har brukt, og hvor mange ganger hver ting har skjedd.
    static func puls(_ innsats: Innsats, _ skrevet: Int, _ synes: Bool) {
        var r = rusage()
        getrusage(RUSAGE_SELF, &r)
        let ms = (Int(r.ru_utime.tv_sec) + Int(r.ru_stime.tv_sec)) * 1000 + (Int(r.ru_utime.tv_usec) + Int(r.ru_stime.tv_usec)) / 1000
        logg("puls \(innsats.rawValue) \(synes ? 1 : 0) \(ms) \(antall.steder) \(antall.ukjent) \(skrevet) \(antall.vink) \(antall.varsler)")
    }
    #else
    static func har(_ navn: String) -> Bool { false }
    static func verdi(_ navn: String) -> String? { nil }
    static var kode: String? { nil }
    static func start() {}
    static func logg(_ tekst: @autoclosure () -> String) {}
    static func puls(_ innsats: Innsats, _ skrevet: Int, _ synes: Bool) {}
    #endif
}

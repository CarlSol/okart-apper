import Foundation

/// Tiden siden telefonen ble slått på, i ms. Den går også når telefonen sover, så et opphold synes alltid.
func klokka() -> Int64 { Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000) }

/// Alt måleappen skriver ned, i appens egen mappe. Stedet skrives aldri ned. Linjene står forklart i Tall.swift.
final class Logg {
    private let mappe: URL
    private var ut: FileHandle?

    init() {
        mappe = URL.applicationSupportDirectory.appendingPathComponent("maaling", isDirectory: true)
        // Filene må kunne skrives mens telefonen er låst
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
    }

    private var logg: URL { mappe.appendingPathComponent("logg.txt") }
    private var svar: URL { mappe.appendingPathComponent("svar.txt") }

    func nyMaaling() {
        slett()
        FileManager.default.createFile(atPath: logg.path, contents: nil, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        ut = try? FileHandle(forWritingTo: logg)
    }

    func slett() {
        lukk()
        for f in [logg, svar] { try? FileManager.default.removeItem(at: f) }
    }

    func lukk() {
        try? ut?.close()
        ut = nil
    }

    func skriv(_ hva: String, _ felt: any CustomStringConvertible...) { skriv(klokka(), hva, felt) }
    func skriv(_ ms: Int64, _ hva: String, _ felt: any CustomStringConvertible...) { skriv(ms, hva, felt) }

    /// Linjen er lagret med det samme, så den overlever at appen blir stoppet.
    private func skriv(_ ms: Int64, _ hva: String, _ felt: [any CustomStringConvertible]) {
        let linje = ([String(ms), hva] + felt.map(\.description)).joined(separator: " ") + "\n"
        try? ut?.write(contentsOf: Data(linje.utf8))
    }

    func les() -> [Hendelse] { lesLogg((try? String(contentsOf: logg, encoding: .utf8)) ?? "") }

    var folk: (Lyd, Rist)? {
        get {
            let d = ((try? String(contentsOf: svar, encoding: .utf8)) ?? "").components(separatedBy: "\n")
            guard d.count == 2, let l = Lyd(rawValue: d[0]), let r = Rist(rawValue: d[1]) else { return nil }
            return (l, r)
        }
        set { if let (l, r) = newValue { try? "\(l.rawValue)\n\(r.rawValue)".write(to: svar, atomically: true, encoding: .utf8) } }
    }

    /// Prøvene i simulatoren leser denne.
    func lagre(rapport: String) { try? rapport.write(to: mappe.appendingPathComponent("rapport.txt"), atomically: true, encoding: .utf8) }
}

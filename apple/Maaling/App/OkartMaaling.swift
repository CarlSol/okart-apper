import SwiftUI

@main
struct OkartMaaling: App {
    @StateObject private var maaling = Maaling()

    var body: some Scene {
        WindowGroup { Skjerm(maaling: maaling) }
    }
}

/// Valg som bare prøvene bruker. De finnes ikke i utgaven som går til TestFlight.
enum Prove {
    #if DEBUG
    private static let ord = ProcessInfo.processInfo.arguments
    static func har(_ navn: String) -> Bool { ord.contains("-" + navn) }
    static func verdi(_ navn: String) -> String? {
        guard let i = ord.firstIndex(of: "-" + navn), i + 1 < ord.count else { return nil }
        return ord[i + 1]
    }
    #else
    static func har(_ navn: String) -> Bool { false }
    static func verdi(_ navn: String) -> String? { nil }
    #endif

    static var minutter: Double { verdi("minutter").flatMap(Double.init) ?? 60 }
    static var hvert: Double { verdi("hvert").flatMap(Double.init) ?? 300 }
}

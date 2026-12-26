import KlokkeKjerne
import SwiftUI
import WatchKit

/// O-kart på Apple Watch. Virker alene: uten iPhone-appen, og uten telefon i nærheten når løypa er hentet.
@main
struct OkartKlokke: App {
    @WKApplicationDelegateAdaptor(Oppstart.self) private var oppstart
    @StateObject private var motor = Motor()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            Rot(motor: motor)
                .onChange(of: fase) { _, ny in
                    if ny == .active { motor.synes() } else { motor.bort() }
                }
        }
    }
}

final class Oppstart: NSObject, WKApplicationDelegate {
    /// Klokka starter appen igjen når den har krasjet midt i et løp. Klokke leser da løpet fra lageret og tar økten tilbake selv.
    func handleActiveWorkoutRecovery() {}
}

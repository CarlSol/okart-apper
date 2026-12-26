import AVFoundation
import KlokkeKjerne
import UserNotifications
import WatchKit

/// Risting og pip. Lydene er de samme som på telefonen (felles/lyd). Klokka har bare noen faste måter å riste på, så hvert varsel har sin.
@MainActor
final class Signal {
    private let ko = DispatchQueue(label: "lyd")

    private func rist(_ v: Varsel) -> [WKHapticType] {
        switch v {
        case .start: return [.start]
        case .post: return [.success, .success]
        case .maal: return [.notification, .notification, .success]
        case .feil: return [.failure, .failure]
        }
    }

    func gi(_ v: Varsel) {
        let alle = rist(v)
        Task {
            for (i, r) in alle.enumerated() {
                if i > 0 { try? await Task.sleep(for: .milliseconds(700)) }
                WKInterfaceDevice.current().play(r)
            }
        }
        guard let fil = Bundle.main.url(forResource: v.rawValue, withExtension: "wav") else { return }
        ko.async { Signal.spill(fil) }
    }

    /// Kjøres i sin egen kø, så lyden aldri holder igjen GPS-en.
    private nonisolated static func spill(_ fil: URL) {
        let lyd = AVAudioSession.sharedInstance()
        try? lyd.setCategory(.playback, options: [.duckOthers]) // høres også når klokka står på lydløs, og musikk dempes bare litt
        try? lyd.setActive(true)
        if let s = try? AVAudioPlayer(contentsOf: fil), s.play() {
            Thread.sleep(forTimeInterval: s.duration + 0.05)
        }
        try? lyd.setActive(false, options: .notifyOthersOnDeactivation)
    }

    // ---------- når løperen har sagt nei til Helse ----------
    func spoer() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func melding(_ v: Varsel) {
        let m = UNMutableNotificationContent()
        m.title = "O-kart"
        m.body = ["start": "Løpet er i gang.", "post": "Posten er tatt.", "maal": "Du er i mål!"][v.rawValue] ?? "Se på klokka."
        m.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lop", content: m, trigger: nil))
    }
}

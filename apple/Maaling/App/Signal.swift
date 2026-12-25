import AudioToolbox
import AVFoundation
import UserNotifications

/// Pip og rist. Lyden går i sin egen kø, så et signal aldri holder igjen et GPS-punkt.
final class Signal: @unchecked Sendable {
    /// En iPhone har to måter å riste på når skjermen er låst. Apple lover ikke at noen av dem virker, så vi prøver begge.
    enum Maate: Int, CustomStringConvertible {
        case ingen = 0, app = 1, varsel = 2
        var description: String { String(rawValue) }
    }

    /// spilt: hele lyden gikk ut. lov: telefonen ga appen lyden. Om noen hørte den, må løperen svare på.
    struct Utfall { let spilt: Bool, lov: Bool, volum: Int }

    static let stilleFil = "stille.wav"
    private let ko = DispatchQueue(label: "lyd")

    /// Varselet trenger en lydfil i denne mappen. Den lages her, så den ikke må ligge i appen.
    func lagStilleFil() {
        let mappe = URL.libraryDirectory.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        try? Toner.stille.wav.write(to: mappe.appendingPathComponent(Self.stilleFil), options: .noFileProtection)
    }

    func spill(_ toner: Toner, _ maate: Maate, varsel: String = "", ferdig: @escaping @Sendable (Utfall) -> Void = { _ in }) {
        switch maate {
        case .app: rist()
        case .varsel: vis(varsel, rister: true)
        case .ingen: break
        }
        ko.async {
            let okt = AVAudioSession.sharedInstance()
            var lov = true
            do {
                // Avspilling høres også når bryteren på siden står på lydløs. Musikken til løperen dempes mens det piper, men stopper ikke
                try okt.setCategory(.playback, options: [.duckOthers])
                try okt.setActive(true)
            } catch { lov = false }
            let volum = Int((okt.outputVolume * 100).rounded())
            let spilt = Self.spillHele(toner)
            try? okt.setActive(false, options: .notifyOthersOnDeactivation)
            DispatchQueue.main.async { ferdig(Utfall(spilt: spilt, lov: lov, volum: volum)) }
        }
    }

    /// Venter til lyden er ferdig, og ser etter at den kom til slutten.
    private static func spillHele(_ toner: Toner) -> Bool {
        guard let spiller = try? AVAudioPlayer(data: toner.wav), spiller.play() else { return false }
        let frist = Date().addingTimeInterval(toner.sek + 2)
        var kommet = 0.0
        while spiller.isPlaying && Date() < frist {
            Thread.sleep(forTimeInterval: 0.02)
            kommet = max(kommet, spiller.currentTime)
        }
        return kommet >= toner.sek * 0.85
    }

    /// To korte rist. Bevegelsene i Core Haptics stopper når appen ikke synes, så her brukes telefonens egen.
    private func rist() {
        AudioServicesPlaySystemSoundWithCompletion(kSystemSoundID_Vibrate) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        }
    }

    /// Hvert varsel erstatter det forrige, så det bare ligger ett på låseskjermen.
    func vis(_ tekst: String, rister: Bool) {
        let v = UNMutableNotificationContent()
        v.title = "O-kart måling"
        v.body = tekst
        if rister { v.sound = UNNotificationSound(named: UNNotificationSoundName(Self.stilleFil)) }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "maaling", content: v, trigger: nil))
    }
}

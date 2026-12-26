import AudioToolbox
import AVFoundation

/// Pip og rist, slik måleappen gjør det. Går i sin egen kø.
final class Signal {
    private static let FIL = ["start": "start", "post": "post", "mål": "maal", "feil": "feil"]
    /// Så mange ganger telefonen rister. iPhone bestemmer selv hvor lenge hver av dem varer når appen ikke synes, så bare antallet er det samme som i felles/bro/bro.json.
    private static let RIST = ["start": 1, "post": 2, "mål": 4, "feil": 1, "borte": 2]

    private let ko = DispatchQueue(label: "lyd", qos: .userInitiated)
    private let okt = AVAudioSession.sharedInstance()

    private var volumet: Int { Int((okt.outputVolume * 100).rounded()) }

    /// ferdig får vite om hele lyden gikk ut av appen med lyden skrudd på.
    func spill(_ navn: String, _ ferdig: @escaping (Bool) -> Void = { _ in }) {
        ko.async { [self] in
            // Avspilling høres også når bryteren på siden står på lydløs. Musikken til løperen dempes mens det piper, men stopper ikke
            try? okt.setCategory(.playback, options: [.duckOthers])
            let lov = (try? okt.setActive(true)) != nil
            rist(Signal.RIST[navn] ?? 1)
            let spilt = Signal.FIL[navn].map(spillHele) ?? false
            if Signal.FIL[navn] == nil { Thread.sleep(forTimeInterval: 1) }
            let volum = volumet
            try? okt.setActive(false, options: .notifyOthersOnDeactivation)
            Krok.logg("signal \(navn) spilt=\(spilt ? 1 : 0) lov=\(lov ? 1 : 0) volum=\(volum)")
            DispatchQueue.main.async { ferdig(spilt && volum > 0) }
        }
    }

    /// Kjøres når alle lydene er spilt.
    func etterpaa(_ f: @escaping () -> Void) { ko.async { DispatchQueue.main.async(execute: f) } }

    /// Lyden for medier, 0 til 100. Med lyden åpen er tallet riktig, og knappene på siden skrur på den og ikke på ringelyden.
    func volum(_ svar: @escaping (Int) -> Void) {
        ko.async { [self] in
            try? okt.setCategory(.ambient)
            try? okt.setActive(true)
            let v = volumet
            DispatchQueue.main.async { svar(v) }
        }
    }

    /// Venter til lyden er ferdig, og ser etter at den kom til slutten.
    private func spillHele(_ fil: String) -> Bool {
        guard let url = Bundle.main.url(forResource: fil, withExtension: "wav"), let spiller = try? AVAudioPlayer(contentsOf: url), spiller.play() else { return false }
        let frist = Date().addingTimeInterval(spiller.duration + 2)
        var kommet = 0.0
        while spiller.isPlaying && Date() < frist {
            Thread.sleep(forTimeInterval: 0.02)
            kommet = max(kommet, spiller.currentTime)
        }
        return kommet >= spiller.duration * 0.85
    }

    private func rist(_ ganger: Int) {
        guard ganger > 0 else { return }
        AudioServicesPlaySystemSoundWithCompletion(kSystemSoundID_Vibrate) { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self?.rist(ganger - 1) }
        }
    }
}

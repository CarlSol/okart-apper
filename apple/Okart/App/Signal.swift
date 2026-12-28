import AudioToolbox
import AVFoundation
import CoreHaptics

/// Pip og rist. Kalles fra hovedtråden. Lyden går i sin egen kø, så et varsel aldri holder igjen en måling.
/// Et varsel gjentas til tiden er ute, til noen kaller stopp, eller til det neste begynner.
final class Signal {
    private final class Gang {
        let navn: String, v: Varsling, lov: Bool, spiller: AVAudioPlayer?, igjen: Bool, fra = Date(), trinn = Signal.lydstyrke
        init(_ navn: String, _ v: Varsling, lov: Bool, spiller: AVAudioPlayer?, igjen: Bool) { (self.navn, self.v, self.lov, self.spiller, self.igjen) = (navn, v, lov, spiller, igjen) }
    }

    private let ko = DispatchQueue(label: "lyd", qos: .userInitiated)
    private let okt = AVAudioSession.sharedInstance()
    private let haptikk = Haptikk()
    // Bare i køen
    private var gaar: Gang?
    private var venter: [() -> Void] = []
    private var filer: [String: Data] = [:]
    // Bare på hovedtråden
    /// Et nytt tall for hvert varsel. Er det endret, er varselet slutt.
    private(set) var nummer = 0

    /// Løperen velger i «Varsler ved postene», eller i innstillingene til O-kart på telefonen.
    static let LYDSTYRKE = "lydstyrke", RISTING = "risting"
    private static let ROLIGE = "rolige_varsler" // valget fra før trinnene kom
    static var lydstyrke: Lydstyrke { UserDefaults.standard.string(forKey: LYDSTYRKE).flatMap(Lydstyrke.init(rawValue:)) ?? .hoyest }
    static var risting: Risting { UserDefaults.standard.string(forKey: RISTING).flatMap(Risting.init(rawValue:)) ?? .kraftig }

    enum Bare { case lyd, risting }

    init() {
        let valg = UserDefaults.standard
        if valg.bool(forKey: Signal.ROLIGE) {
            valg.set(Lydstyrke.lav.rawValue, forKey: Signal.LYDSTYRKE)
            valg.set(Risting.rolig.rawValue, forKey: Signal.RISTING)
        }
        valg.removeObject(forKey: Signal.ROLIGE)
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { [weak self] _ in
            self?.ko.async { [weak self] in self?.settVolum() } // hodetelefoner ble satt i eller tatt ut midt i
        }
    }

    private var iOret: Bool { okt.currentRoute.outputs.contains { [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP].contains($0.portType) } }

    /// Hjelpeknappen følger ikke trinnet, men er heller aldri for høy i øret.
    private func settVolum() {
        guard let g = gaar, let s = g.spiller else { return }
        let ore = iOret, trinn = Varsling.HJELP[g.navn] == nil ? g.trinn.faktor(iOret: ore) : 1
        s.volume = Float(trinn * (ore ? min(1, Varsling.I_ORET / g.v.styrke) : 1))
    }

    private var volumet: Int { Int((okt.outputVolume * 100).rounded()) }

    /// synes: appen er på skjermen. Da kan den riste så lenge den vil. Ellers må den bruke telefonens egen risting.
    /// svar får vite om lyden går, og er skrudd på. igjen: det kommer for andre gang.
    func spill(_ navn: String, enRunde: Bool = false, bare: Bare? = nil, igjen: Bool = false, synes: Bool, _ svar: ((Bool) -> Void)? = nil) {
        guard var v = Varsling.valgt(navn, Signal.risting) else { svar?(false); return }
        if enRunde { v = v.enRunde }
        if bare == .lyd || igjen && !Signal.risting.gjenta { v = v.utenRisting } else if bare == .risting { v = v.utenLyd }
        nummer += 1
        let nr = nummer
        if !synes || !haptikk.spill(v) { rist(v, nr) }
        ko.async { [self] in
            slutt("nytt")
            // Avspilling høres også når bryteren på siden står på lydløs. Musikken til løperen dempes så lenge. En app som ikke synes, får ikke stoppe den helt
            try? okt.setCategory(.playback, options: [.duckOthers])
            let lov = (try? okt.setActive(true)) != nil
            let spiller = (v.toner.isEmpty ? nil : fil(navn, v)).flatMap { try? AVAudioPlayer(data: $0) }
            spiller?.numberOfLoops = v.runder - 1
            let g = Gang(navn, v, lov: lov, spiller: spiller, igjen: igjen)
            gaar = g
            settVolum()
            spiller?.play()
            ko.asyncAfter(deadline: .now() + .milliseconds(v.ms + 100)) { [self] in if gaar === g { slutt("tid") } }
            if let svar {
                ko.asyncAfter(deadline: .now() + 0.3) { [self] in
                    let ja = (spiller?.currentTime ?? 0) > 0 && volumet > 0
                    DispatchQueue.main.async { svar(ja) }
                }
            }
        }
    }

    /// Løperen har kommet videre, eller har tatt fram telefonen.
    func stopp(_ hvorfor: String) {
        nummer += 1
        haptikk.stopp()
        ko.async { [self] in slutt(hvorfor) }
    }

    /// Kjøres når det er stille.
    func etterpaa(_ f: @escaping () -> Void) {
        ko.async { [self] in if gaar == nil { DispatchQueue.main.async(execute: f) } else { venter.append(f) } }
    }

    private func slutt(_ hvorfor: String) {
        guard let g = gaar else { return }
        gaar = nil
        let spilt = g.spiller.map { $0.isPlaying || $0.currentTime > 0 || hvorfor == "tid" } ?? false, volum = volumet, sek = -g.fra.timeIntervalSinceNow
        g.spiller?.stop()
        try? okt.setActive(false, options: .notifyOthersOnDeactivation)
        Krok.logg("\(g.igjen ? "igjen" : "signal") \(g.navn) spilt=\(spilt && g.lov ? 1 : 0) volum=\(volum) varer=\(String(format: "%.1f", (g.spiller?.duration ?? 99) * Double(g.v.runder))) sek=\(String(format: "%.1f", sek)) slutt=\(hvorfor) lyd=\(g.trinn.rawValue) risting=\(Signal.risting.rawValue)")
        if hvorfor == "nytt" { return } // et nytt varsel tar over med en gang
        let alle = venter
        venter = []
        for f in alle { DispatchQueue.main.async(execute: f) }
    }

    private func fil(_ navn: String, _ v: Varsling) -> Data? {
        let nokkel = "\(navn) \(v.styrke)"
        if filer[nokkel] == nil { filer[nokkel] = v.wav }
        return filer[nokkel]
    }

    /// Lydene lages før løperen trenger dem, så det første pipet ikke kommer for sent.
    func gjorKlar(_ navnene: [String] = ["post", "feil", "mål"]) {
        ko.async { [self] in for navn in navnene { if let v = Varsling.valgt(navn, .av) { _ = fil(navn, v) } } }
    }

    /// Lyden for medier, 0 til 100. Med lyden åpen er tallet riktig, og knappene på siden skrur på den og ikke på ringelyden.
    func volum(_ svar: @escaping (Int) -> Void) {
        ko.async { [self] in
            if gaar == nil {
                try? okt.setCategory(.ambient)
                try? okt.setActive(true)
            }
            let v = volumet
            DispatchQueue.main.async { svar(v) }
        }
    }

    #if PROVE
    /// Så mange pip, til Ristprove.
    func pip(_ antall: Int) {
        ko.async { [self] in
            guard let lyd = Varsling.av("start", .rolig)?.wav, let s = try? AVAudioPlayer(data: lyd) else { return }
            try? okt.setCategory(.playback, options: [.duckOthers])
            try? okt.setActive(true)
            s.numberOfLoops = antall - 1
            s.play()
            Thread.sleep(forTimeInterval: Double(antall) * 0.6)
        }
    }

    func systemstot(_ antall: Int) { for i in 0..<antall { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.45) { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) } } }
    #endif

    /// Telefonens egen risting, støt etter støt. Hvert av dem varer omtrent 0,4 sekunder, og styrken kan ikke endres. Apple sier ikke om det virker med telefonen låst, så varslene rister i tillegg (se Motor).
    private func rist(_ v: Varsling, _ nr: Int) {
        for s in v.stot {
            for bit in 0..<max(1, Int((Double(s.ms) / 450).rounded())) {
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(s.fra + bit * 450)) { [weak self] in
                    if self?.nummer == nr { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
                }
            }
        }
    }
}

/// Core Haptics: full styrke i lange støt. Virker bare når appen er på skjermen.
final class Haptikk {
    private var motor: CHHapticEngine?
    private var spiller: CHHapticPatternPlayer?

    /// Usann når telefonen ikke kan.
    func spill(_ v: Varsling) -> Bool {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return false }
        stopp()
        if v.rist.isEmpty { return true }
        do {
            if motor == nil {
                let m = try CHHapticEngine()
                m.playsHapticsOnly = true
                m.isAutoShutdownEnabled = true
                m.stoppedHandler = { [weak self] _ in DispatchQueue.main.async { self?.motor = nil } }
                m.resetHandler = { [weak self] in DispatchQueue.main.async { self?.motor = nil } }
                motor = m
            }
            let fullt = [CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(v.kraft)), CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.6)]
            let stot = v.stot.flatMap { s -> [CHHapticEvent] in
                let fra = Double(s.fra) / 1000
                return [CHHapticEvent(eventType: .hapticTransient, parameters: fullt, relativeTime: fra), CHHapticEvent(eventType: .hapticContinuous, parameters: fullt, relativeTime: fra, duration: Double(s.ms) / 1000)]
            }
            try motor?.start()
            spiller = try motor?.makePlayer(with: CHHapticPattern(events: stot, parameters: []))
            try spiller?.start(atTime: CHHapticTimeImmediate)
            return spiller != nil
        } catch {
            motor = nil
            return false
        }
    }

    func stopp() {
        try? spiller?.stop(atTime: CHHapticTimeImmediate)
        spiller = nil
    }
}

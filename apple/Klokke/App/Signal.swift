import AVFoundation
import KlokkeKjerne
import SwiftUI
import UserNotifications
import WatchKit

/// Risting og pip. watchOS lar ingen app stille styrken på ristingen, og har ikke Core Haptics. Derfor brukes de kraftigste av Apples ferdige rist, så tett klokka tar imot dem.
@MainActor
final class Signal {
    private let ko = DispatchQueue(label: "lyd")
    private let lyd = Lyd()
    private var gang: Task<Void, Never>?

    func gi(_ q: Varselplan, fortsett: @escaping @MainActor () -> Bool) {
        gang?.cancel()
        let start = ContinuousClock.now
        gang = Task {
            for n in 0..<q.runder {
                if n > 0 {
                    try? await Task.sleep(until: start + .milliseconds(n * q.ms - 40), clock: .continuous) // før neste runde begynner, også i lyden
                    if Task.isCancelled { return }
                    if !fortsett() { return stille() }
                }
                for r in q.rist {
                    try? await Task.sleep(until: start + .milliseconds(n * q.ms + r.ms), clock: .continuous)
                    if Task.isCancelled { return }
                    WKInterfaceDevice.current().play(Signal.type(r.rist))
                }
            }
        }
        ko.async { [lyd] in lyd.spill(q) }
    }

    func stille() {
        gang?.cancel()
        gang = nil
        ko.async { [lyd] in lyd.stopp() }
    }

    private static func type(_ r: Rist) -> WKHapticType {
        switch r {
        case .lett: return .retry
        case .opp: return .success
        case .dunk: return .notification
        case .lang: return .failure
        }
    }

    // ---------- når løperen har sagt nei til Helse ----------
    func spoer() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func melding(_ v: Varsel) {
        let m = UNMutableNotificationContent()
        m.title = "O-kart"
        switch v {
        case .start: m.body = "Løpet er i gang."
        case .post: m.body = "Posten er tatt."
        case .maal: m.body = "Du er i mål!"
        case .feil: m.body = "Feil post."
        case .borte: m.body = "GPS-en er borte. Bruk kartet."
        case .feilVei: m.body = "Feil vei. Snu!"
        case .framme: m.body = "Du er framme."
        }
        m.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lop", content: m, trigger: nil))
    }
}

/// Lyden. Brukes bare fra sin egen kø, så den aldri holder igjen GPS-en.
private final class Lyd: @unchecked Sendable {
    private var spiller: AVAudioPlayer?

    func spill(_ q: Varselplan) {
        let okt = AVAudioSession.sharedInstance()
        try? okt.setCategory(.playback, options: [.duckOthers]) // høres også når klokka står på lydløs. Musikk dempes bare litt
        try? okt.setActive(true)
        spiller?.stop()
        spiller = try? AVAudioPlayer(data: q.wav())
        spiller?.volume = 1
        spiller?.numberOfLoops = min(q.runder, q.pip) - 1
        spiller?.play()
    }

    func stopp() {
        guard spiller != nil else { return }
        spiller?.stop()
        spiller = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Apples egen knapp for lydstyrken. En app kan ikke skru opp selv, så løperen gjør det her med hjulet.
struct Volum: WKInterfaceObjectRepresentable {
    static var naa: Double { return Double(AVAudioSession.sharedInstance().outputVolume) }

    func makeWKInterfaceObject(context: Context) -> WKInterfaceVolumeControl { return WKInterfaceVolumeControl(origin: .local) }
    func updateWKInterfaceObject(_ o: WKInterfaceVolumeControl, context: Context) { o.focus() }
}

/// Kraftig eller rolig, prøve hvordan det kjennes, og hvordan klokka stilles så det blir sterkest.
struct Varslingen: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side(kryss: { k.lukk() }, tittel: "Lyd og risting") {
            HStack(spacing: 6) {
                velg("Kraftig", !k.rolig) { k.rolig = false }
                velg("Rolig", k.rolig) { k.rolig = true }
            }
            Knapp(tekst: k.varsler ? "Stopp" : "Prøv", ikon: k.varsler ? "stop.fill" : "bell.and.waves.left.and.right.fill", farge: .groenn, svart: true) { k.proevVarsel() }
            Text("Høyere lyd").font(.system(.headline, design: .rounded))
            Text("Trykk på høyttaleren, og vri hjulet.")
            Volum().frame(width: 60, height: 60)
            Text("Sterkere risting").font(.system(.headline, design: .rounded))
            Text("Åpne Innstillinger på klokka. Trykk «Lyd og følbar respons», og velg «Tydelig».")
        }
    }

    private func velg(_ t: String, _ paa: Bool, _ gjor: @escaping () -> Void) -> some View {
        Button(action: gjor) {
            VStack(spacing: 2) {
                Image(systemName: paa ? "checkmark.circle.fill" : "circle")
                Text(t).font(.system(.headline, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(paa ? Color.knapp : Color(white: 0.22), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(paa ? .isSelected : [])
    }
}

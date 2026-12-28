import Foundation
import UserNotifications

/// Varslene på låst skjerm. De er også det som får telefonen til å riste når den er låst.
final class Varsler {
    /// Så lenge må appen være stille før telefonen sier at den er stoppet, i sekunder.
    static let STILLE = 90.0
    private static let LOP = "lop", STOPPET = "stoppet", TRYGG = "trygg", TRYGGSTOPPET = "trygg-stoppet", TRYGGSLUTT = "trygg-slutt", TUR = "tur", TURSTOPPET = "tur-stoppet", STILLEFIL = "stille.wav"
    private let sentral = UNUserNotificationCenter.current()
    private let ord: Ord

    init(_ ord: Ord) {
        self.ord = ord
        lagStilleFil()
        sentral.setNotificationCategories([UNNotificationCategory(identifier: Varsler.TUR, actions: [UNNotificationAction(identifier: Varsler.STOPP, title: ord.gi("tur_stopp"))], intentIdentifiers: [])])
    }

    /// Knappen i varselet til «Samle inn». Løperen holder på varselet for å se den.
    static let STOPP = "stopp"

    /// Ordene i felles/bro/bro.json. En iPhone spør bare én gang.
    func lov(_ svar: @escaping (String) -> Void) {
        sentral.getNotificationSettings { s in
            let ord: String
            switch s.authorizationStatus {
            case .notDetermined: ord = "ikke-spurt"
            case .denied: ord = "aldri"
            default: ord = s.soundSetting == .disabled ? "aldri" : "ja" // er lyden på varslene slått av, rister ikke telefonen
            }
            DispatchQueue.main.async { svar(ord) }
        }
    }

    func be(_ svar: @escaping (String) -> Void) {
        sentral.requestAuthorization(options: [.alert, .sound]) { _, _ in self.lov(svar) }
    }

    /// Hvert varsel tar plassen til det forrige, så det bare ligger ett på låst skjerm. Lyden i det høres ikke, for pipet kommer fra appen. Uten en lyd rister ikke telefonen.
    func vis(_ tittel: String, _ tekst: String, rister: Bool = true) { send(Varsler.LOP, tittel, tekst, rister ? UNNotificationSound(named: UNNotificationSoundName(Varsler.STILLEFIL)) : nil, nil) }

    /// Telefonen viser dette om så mange sekunder, også når appen er borte.
    func siStoppet(om sekunder: Double) {
        send(Varsler.STOPPET, ord.gi("stoppet_tittel"), ord.gi("stoppet_tekst"), .default, UNTimeIntervalNotificationTrigger(timeInterval: sekunder, repeats: false))
    }

    func ikkeStoppet() {
        sentral.removePendingNotificationRequests(withIdentifiers: [Varsler.STOPPET])
        sentral.removeDeliveredNotifications(withIdentifiers: [Varsler.STOPPET])
    }

    /// Løperen har åpnet appen, så det som ligger på låst skjerm, er lest.
    func rydd() { sentral.removeDeliveredNotifications(withIdentifiers: [Varsler.LOP, Varsler.STOPPET]) }

    // ---------- Trygg trening ----------
    /// Kan appen vise et varsel som noen ser?
    func kanVises(_ svar: @escaping (Bool) -> Void) {
        sentral.getNotificationSettings { s in
            let ja = [.authorized, .provisional, .ephemeral].contains(s.authorizationStatus) && (s.lockScreenSetting == .enabled || s.notificationCenterSetting == .enabled)
            DispatchQueue.main.async { svar(ja) }
        }
    }

    /// Hvordan det står, på låst skjerm så lenge telefonen er med. Det tar plassen til det forrige uten å lyse eller lage lyd, unntatt når barnet venter på hjelp.
    func trygg(_ tittel: String, _ tekst: String, kjennes: Bool) {
        send(Varsler.TRYGG, tittel, tekst, kjennes ? UNNotificationSound(named: UNNotificationSoundName(Varsler.STILLEFIL)) : nil, nil, kjennes ? .timeSensitive : .passive)
    }

    /// Det samme, men bare når det ikke ligger der fra før.
    func tryggHvisBorte(_ tittel: String, _ tekst: String) {
        sentral.getDeliveredNotifications { alle in
            if !alle.contains(where: { $0.request.identifier == Varsler.TRYGG }) { DispatchQueue.main.async { self.trygg(tittel, tekst, kjennes: false) } }
        }
    }

    func tryggSlutt(_ tittel: String, _ tekst: String) { send(Varsler.TRYGGSLUTT, tittel, tekst, .default, nil) }

    func tryggStoppet(om sekunder: Double) {
        send(Varsler.TRYGGSTOPPET, ord.gi("stoppet_tittel"), ord.gi("trygg_stoppet_tekst"), .default, UNTimeIntervalNotificationTrigger(timeInterval: sekunder, repeats: false))
    }

    func ryddTrygg() {
        sentral.removePendingNotificationRequests(withIdentifiers: [Varsler.TRYGGSTOPPET])
        sentral.removeDeliveredNotifications(withIdentifiers: [Varsler.TRYGG, Varsler.TRYGGSTOPPET, Varsler.TRYGGSLUTT])
    }

    // ---------- «Samle inn» ----------
    /// Så lenge turen går. Tar plassen til det forrige uten å lyse eller lage lyd, unntatt når posisjonen er borte.
    func tur(_ tittel: String, _ tekst: String, kjennes: Bool) {
        send(Varsler.TUR, tittel, tekst, kjennes ? UNNotificationSound(named: UNNotificationSoundName(Varsler.STILLEFIL)) : nil, nil, kjennes ? .timeSensitive : .passive)
    }

    func turStoppet(om sekunder: Double) {
        send(Varsler.TURSTOPPET, ord.gi("stoppet_tittel"), ord.gi("tur_stoppet_tekst"), .default, UNTimeIntervalNotificationTrigger(timeInterval: sekunder, repeats: false))
    }

    func ryddTur() {
        sentral.removePendingNotificationRequests(withIdentifiers: [Varsler.TURSTOPPET])
        sentral.removeDeliveredNotifications(withIdentifiers: [Varsler.TUR, Varsler.TURSTOPPET])
    }

    static func gjelderTur(_ id: String) -> Bool { id.hasPrefix(Varsler.TUR) }
    static func gjelderTrygg(_ id: String) -> Bool { id.hasPrefix(Varsler.TRYGG) }

    private func send(_ id: String, _ tittel: String, _ tekst: String, _ lyd: UNNotificationSound?, _ naar: UNNotificationTrigger?, _ slag: UNNotificationInterruptionLevel = .timeSensitive) {
        let v = UNMutableNotificationContent()
        v.title = tittel
        v.body = tekst
        v.sound = lyd
        v.interruptionLevel = slag // .timeSensitive vises også når løperen har på «Trening» eller «Ikke forstyrr»
        v.threadIdentifier = Varsler.gjelderTrygg(id) ? Varsler.TRYGG : Varsler.gjelderTur(id) ? Varsler.TUR : Varsler.LOP
        if id == Varsler.TUR { v.categoryIdentifier = Varsler.TUR }
        sentral.add(UNNotificationRequest(identifier: id, content: v, trigger: naar))
        Krok.antall.varsler += 1
    }

    /// Ett sekund stillhet. Lages her, så den ikke må ligge i appen.
    private func lagStilleFil() {
        let mappe = URL.libraryDirectory.appendingPathComponent("Sounds", isDirectory: true), rate: UInt32 = 8000, byte = rate * 2
        var d = Data()
        func tall<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); tall(36 + byte); d.append(contentsOf: Array("WAVEfmt ".utf8))
        tall(UInt32(16)); tall(UInt16(1)); tall(UInt16(1)); tall(rate); tall(rate * 2); tall(UInt16(2)); tall(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); tall(byte); d.append(Data(count: Int(byte)))
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        try? d.write(to: mappe.appendingPathComponent(Varsler.STILLEFIL), options: .noFileProtection) // telefonen leser den mens den er låst
    }
}

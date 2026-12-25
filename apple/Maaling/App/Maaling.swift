import AVFoundation
import CoreLocation
import UIKit
import UserNotifications

/// Selve målingen, slik løpet i den ekte appen skal gå: GPS-en startes mens appen synes, så «Når appen er i bruk» holder. iPhone viser et blått merke øverst så lenge den går.
/// Alt den ser, skrives i loggen med det samme.
@MainActor
final class Maaling: NSObject, ObservableObject {
    enum Fase: Equatable { case start, leter, gaar(Int), spor, svar }

    @Published private(set) var fase = Fase.start
    @Published private(set) var tall = Tall()
    @Published private(set) var stopp: Stopp?
    @Published private(set) var folk: (Lyd, Rist)?
    /// Telefonen har spurt, og svaret var nei, eller bare omtrentlig sted.
    @Published private(set) var manglerLov = false

    let signal = Signal()
    private let logg = Logg()
    private let steder = CLLocationManager()
    private var okt: Any? // CLBackgroundActivitySession, fra iOS 17
    private var klokke: Timer?
    private var bedtOm = false

    private var gaar = false
    private var startet: Int64 = 0
    private var fra: Int64 = 0
    private var planlagt: Int64 = 0
    private var hvert: Int64 = 0
    private var signaler = 0
    private var slag = 0
    private var harKode = true
    private var harVarsel = false
    private var anker: CLLocation?

    private static let leteTid: Int64 = 10 * 60_000

    override init() {
        super.init()
        steder.delegate = self
        UNUserNotificationCenter.current().delegate = self
        signal.lagStilleFil()
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(lukkes), name: UIApplication.willTerminateNotification, object: nil)
        n.addObserver(self, selector: #selector(litePlass), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        n.addObserver(self, selector: #selector(avbrutt), name: AVAudioSession.interruptionNotification, object: nil)
        if Prove.har("nullstill") { logg.slett() }
        oppdaterLov()
        if let vis = Prove.verdi("vis") { visEksempel(vis) } else { sePaaForrige() }
        if Prove.har("start") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.start() } }
    }

    // ---------- før start ----------
    var harLov: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(steder.authorizationStatus) && steder.accuracyAuthorization == .fullAccuracy }
    var harSpurt: Bool { steder.authorizationStatus != .notDetermined }

    private func oppdaterLov() { manglerLov = harSpurt && !harLov }

    /// Spør om det som mangler, og begynner når alt er svart på.
    func start() {
        guard !gaar else { return }
        if !harSpurt {
            bedtOm = true
            steder.requestWhenInUseAuthorization()
            return
        }
        oppdaterLov()
        guard harLov else { return }
        Task {
            // Nei til varsler er greit. Da rister telefonen på den ene måten hele tiden
            harVarsel = Prove.har("start") ? false : (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            begynn()
        }
    }

    // ---------- målingen ----------
    private func begynn() {
        guard !gaar else { return }
        gaar = true
        startet = klokka()
        fra = 0
        signaler = 0
        slag = 0
        anker = nil
        folk = nil
        stopp = nil
        planlagt = Int64(Prove.minutter * 60_000)
        hvert = Int64(Prove.hvert * 1000)
        harKode = Telefon.harKode
        logg.nyMaaling()
        logg.skriv(startet, "start", Int64(Date().timeIntervalSince1970 * 1000), planlagt, hvert)

        steder.desiredAccuracy = kCLLocationAccuracyBest
        steder.distanceFilter = kCLDistanceFilterNone
        steder.activityType = .fitness
        steder.pausesLocationUpdatesAutomatically = false
        if !Prove.har("utenBakgrunn") { // prøven viser at det er dette som holder appen i gang
            steder.allowsBackgroundLocationUpdates = true
            steder.showsBackgroundLocationIndicator = true
            if #available(iOS 17, *) { okt = CLBackgroundActivitySession() }
        }
        steder.startUpdatingLocation()

        fase = .leter
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.puls() } }
        RunLoop.main.add(t, forMode: .common)
        klokke = t
        puls()
    }

    private func puls() {
        guard gaar else { return }
        let naa = klokka()
        if slag % 30 == 0 {
            logg.skriv("batteri", Telefon.batteri)
            logg.skriv("sparer", ProcessInfo.processInfo.isLowPowerModeEnabled ? 1 : 0)
        }
        slag += 1
        logg.skriv(naa, "puls", Telefon.skjerm(harKode: harKode), Telefon.lader ? 1 : 0)
        guard fra > 0 else {
            if naa - startet > Self.leteTid { avslutt(.fantIkke) }
            return
        }
        let minutter = Int(min(naa - fra, planlagt) / 60_000)
        if fase != .gaar(minutter) { fase = .gaar(minutter) }
        let neste = fra + Int64(signaler + 1) * hvert
        if naa >= neste && neste <= fra + planlagt {
            signaler += 1
            gi(signaler, neste)
        }
        if naa >= fra + planlagt + 5_000 { avslutt(.ferdig) } // litt etter det siste signalet, så det kommer med
    }

    private func gi(_ nr: Int, _ neste: Int64) {
        let antall = Int(planlagt / hvert)
        let maate: Signal.Maate = harVarsel && nr > antall / 2 ? .varsel : .app
        let naa = klokka()
        signal.spill(.post, maate, varsel: "Signal \(nr) av \(antall)") { [weak self] u in
            MainActor.assumeIsolated { self?.logg.skriv(naa, "signal", nr, neste, u.spilt ? 1 : 0, u.lov ? 1 : 0, maate, u.volum) }
        }
    }

    func avbryt() { avslutt(.bruker) }

    private func avslutt(_ hvorfor: Slutt) {
        guard gaar else { return }
        gaar = false
        klokke?.invalidate()
        klokke = nil
        logg.skriv("batteri", Telefon.batteri)
        logg.skriv("slutt", hvorfor.rawValue)
        logg.lukk()
        sePaaForrige()
        if hvorfor != .bruker && harVarsel { signal.vis(hvorfor == .ferdig ? "Timen er over. Åpne appen for å se svaret." : "Telefonen fant ikke ut hvor du er. Åpne appen.", rister: false) }
        guard hvorfor == .ferdig else { stoppGps(); return }
        // GPS-en går til lyden er ferdig. Ellers kan telefonen sette appen på vent midt i den
        signal.spill(.slutt, .app) { [weak self] _ in MainActor.assumeIsolated { self?.stoppGps() } }
    }

    private func stoppGps() {
        guard !gaar else { return }
        steder.stopUpdatingLocation()
        steder.allowsBackgroundLocationUpdates = false
        if #available(iOS 17, *) { (okt as? CLBackgroundActivitySession)?.invalidate() }
        okt = nil
    }

    // ---------- svaret ----------
    /// Regner ut svaret fra loggen. Mangler slutten, ble appen borte mens den målte.
    private func sePaaForrige() {
        let l = logg.les()
        guard let start = l.first(where: { $0.slag == "start" }) else { fase = .start; return }
        tall = regn(l)
        folk = logg.folk
        if tall.ferdig == nil {
            // Er tiden siden telefonen ble slått på en annen enn klokka tilsier, har den vært av
            let slattPaa = Date().timeIntervalSince1970 * 1000 - Double(klokka())
            stopp = tall.sveipet ? .sveipet : abs(slattPaa - (start.tall(0) - Double(start.ms))) > 60_000 ? .slattAv : .ukjent
        }
        fase = folk == nil && trengerSvar(tall, stopp) ? .spor : .svar
    }

    func svar(_ lyd: Lyd, _ rist: Rist) {
        logg.folk = (lyd, rist)
        folk = (lyd, rist)
        fase = .svar
    }

    var dommen: Dom { dom(tall, stopp, folk?.0 ?? .vetIkke, folk?.1 ?? .vetIkke) }

    var rapporten: String {
        let r = rapport(dommen, tall, folk?.0, folk?.1, Telefon.rader)
        logg.lagre(rapport: r)
        return r
    }

    func paaNytt() {
        logg.slett()
        folk = nil
        stopp = nil
        fase = .start
    }

    // ---------- det telefonen sier fra om ----------
    @objc private func lukkes() { if gaar { logg.skriv("sveip") } }
    @objc private func litePlass() { if gaar { logg.skriv("minne") } }
    @objc nonisolated private func avbrutt(_ n: Notification) {
        guard n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue else { return }
        DispatchQueue.main.async { if self.gaar { self.logg.skriv("avbrutt") } }
    }

    // ---------- til bildene av skjermene ----------
    private func visEksempel(_ hva: String) {
        var e = Eksempel()
        folk = (.alle, .sist)
        fase = .svar
        switch hva {
        case "leter": fase = .leter
        case "gaar": fase = .gaar(23); planlagt = 3_600_000
        case "spor": folk = nil; fase = .spor
        case "nei": e.puls = { !(1000...1339).contains($0) }; e.gps = e.puls
        case "vetikke": e.lader = 1
        case "start": folk = nil; fase = .start
        case "ulov": folk = nil; fase = .start; manglerLov = true
        default: break
        }
        tall = regn(e.logg)
    }

    var minutterTotalt: Int { Int(planlagt / 60_000) }
}

extension Maaling: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { locations.forEach(ta) }
    }

    private func ta(_ l: CLLocation) {
        guard gaar else { return }
        let naa = klokka()
        let alder = Int(-l.timestamp.timeIntervalSinceNow * 1000)
        logg.skriv(naa, "gps", alder, tallmedpunktum(l.horizontalAccuracy))
        guard l.horizontalAccuracy >= 0, alder <= 5_000 else { return }
        if fra == 0 && l.horizontalAccuracy <= 30 {
            fra = naa
            logg.skriv(naa, "funnet")
            signal.spill(.start, .app)
        }
        // Hvor langt, men aldri hvor. Stedet huskes bare her, og skrives ikke ned
        guard let a = anker else { anker = l; return }
        if l.horizontalAccuracy <= 25 && a.distance(from: l) > 25 {
            logg.skriv(naa, "flytt")
            anker = l
        }
    }

    private func tallmedpunktum(_ v: Double) -> String { String(format: "%.1f", v) }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let kode = (error as? CLError)?.code
        MainActor.assumeIsolated { if gaar { logg.skriv(kode == .denied ? "posisjonAv" : "ukjent") } }
    }

    nonisolated func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { if gaar { logg.skriv("pause") } }
    }

    nonisolated func locationManagerDidResumeLocationUpdates(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { if gaar { logg.skriv("fortsett") } }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            guard Prove.verdi("vis") == nil else { return }
            oppdaterLov()
            if gaar && !harLov { logg.skriv("posisjonAv") }
            if bedtOm && harSpurt {
                bedtOm = false
                start()
            }
        }
    }
}

extension Maaling: UNUserNotificationCenterDelegate {
    /// Uten dette er varselet stumt når appen synes.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.sound] }
}

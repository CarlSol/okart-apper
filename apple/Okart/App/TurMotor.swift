import AudioToolbox
import CoreLocation
import UIKit

/// Sporet mens noen synfarer, også med skjermen av og siden lukket. Hva som huskes, står i Kjerne/Turer.swift. Går i en egen kø, så verken løpet eller Trygg trening merker den. Den sender aldri sporet noe sted.
final class TurMotor: Turverden {
    private let ko = DispatchQueue(label: "tur", qos: .userInitiated)
    // Bare på hovedtråden
    private let steder: Steder, varsler: Varsler, ord: Ord
    /// Sender en beskjed til siden, når den synes.
    var tilSiden: ((String, Json) -> Void)?
    private var viser = false
    // Bare i køen
    private var turer: Turer!
    private var forskjell: Int64 = 0
    private var puls: DispatchSourceTimer?
    private var lov: String
    private var synes = false
    private var slag = 0
    private var ristet = -60_000 as Int64 // da telefonen sist sa fra om posisjonen

    init(_ steder: Steder, _ varsler: Varsler, _ ord: Ord) {
        (self.steder, self.varsler, self.ord) = (steder, varsler, ord)
        lov = steder.lov
        ko.async { [self] in
            forskjell = vegg() - sidenPaa()
            turer = Turer(egenMappe("tur"), self, nyMappe: utenKopi)
        }
    }

    private func vegg() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    private func sidenPaa() -> Int64 { Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000) }

    // ---------- fra skjermen ----------
    /// Kallene i «logg». Svaret kommer på hovedtråden.
    func kall(_ hva: String, _ d: Json, _ svar: @escaping (Result<Json, Nei>) -> Void) {
        ko.async { [self] in
            let r: Result<Json, Nei>
            do { r = .success(try turer.kall(hva, d)) } catch { r = .failure((error as? Nei) ?? Nei(feil: "ukjent")) }
            DispatchQueue.main.async { svar(r) }
        }
    }

    /// Siden til turen som går, eller som telefonen stoppet.
    func sti(_ svar: @escaping (String?) -> Void) {
        ko.async { [self] in
            let s = turer.sti
            DispatchQueue.main.async { svar(s) }
        }
    }

    func nyLov(_ ny: String) { ko.async { self.lov = ny } }

    func synes(_ ja: Bool) {
        viser = ja
        if ja { varsler.ryddTur() }
        ko.async { [self] in
            synes = ja
            if ja { turer.rydd() }
            guard turer.aktiv != nil, !ja else { return }
            vis()
            siStoppet()
        }
    }

    /// Telefonen startet appen selv midt i turen. Da går den videre når vi får lov, og ellers må løperen åpne appen.
    func oppstart() {
        ko.asyncAfter(deadline: .now() + 2) { [self] in
            guard !synes, let t = turer.avbrutt() else { return }
            let gikk = turer.fortsett(t)
            Krok.logg("tur etter stopp \(gikk ? 1 : 0)")
            if !gikk { DispatchQueue.main.async { self.varsler.turStoppet(om: 1) } }
        }
    }

    /// Appen lukkes mens den går, for eksempel fordi noen sveiper den bort.
    func lukkes() {
        let gikk = ko.sync { () -> Bool in
            turer.legg()
            return turer.aktiv != nil
        }
        if gikk { varsler.turStoppet(om: 3) }
    }

    /// «Stopp» i varselet.
    func stopp() { ko.async { self.turer.stopp() } }

    /// En måling fra GPS-en. Kalles på hovedtråden, og kommer tilbake med en gang.
    func sted(_ l: CLLocation) {
        ko.async { [self] in
            let alder = Int64(max(0, -l.timestamp.timeIntervalSinceNow) * 1000)
            turer.sted(lon: l.coordinate.longitude, lat: l.coordinate.latitude, feil: l.horizontalAccuracy, tid: naa() - alder)
        }
    }

    // ---------- det turen trenger ----------
    func naa() -> Int64 {
        if turer?.aktiv == nil { forskjell = vegg() - sidenPaa() } // stilles klokka underveis, skal ikke tiden hoppe
        return sidenPaa() + forskjell
    }

    func stengt() -> String? { lov == "ja" ? nil : lov == "av" ? "posisjon-av" : "posisjon-nei" }

    func folg(_ tur: Tur) -> Bool {
        puls?.cancel()
        slag = 0
        let t = DispatchSource.makeTimerSource(queue: ko)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in self?.slaa() }
        t.resume()
        puls = t
        Krok.logg("tur 1")
        DispatchQueue.main.async { [self] in
            varsler.ryddTur()
            steder.turen = true
            if let l = steder.siste, -l.timestamp.timeIntervalSinceNow < 10 { sted(l) } // så turen vet hvor løperen er med en gang, også når hen står stille
        }
        siStoppet()
        return true
    }

    func slipp() {
        puls?.cancel()
        puls = nil
        Krok.logg("tur 0")
        DispatchQueue.main.async { [self] in
            varsler.ryddTur()
            steder.turen = false
        }
    }

    func send(_ hva: String, _ data: Json) { DispatchQueue.main.async { self.tilSiden?(hva, data) } }

    /// Under trær kommer og går posisjonen, så telefonen sier fra høyst én gang i minuttet.
    func gpsEndret(_ borte: Bool) {
        let naa = sidenPaa(), kjennes = borte && naa - ristet >= 60_000
        if kjennes { ristet = naa }
        if !synes { vis(kjennes) } else if kjennes { DispatchQueue.main.async { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) } }
    }

    // ---------- det som går ----------
    private func slaa() {
        turer.tikk()
        guard turer.aktiv != nil else { return }
        slag += 1
        if slag % 20 == 0 { siStoppet() }
        if slag % 60 == 0, !synes { vis() }
    }

    /// Varselet på låst skjerm.
    private func vis(_ kjennes: Bool = false) {
        guard let t = turer.aktiv else { return }
        let min = max(0, (naa() - t.start) / 60_000), tid = min < 60 ? "\(min) min" : "\(min / 60) t \(min % 60) min", tekst = ord.gi(turer.borte ? "tur_borte" : "tur_tekst", ["tid": tid])
        DispatchQueue.main.async { if !self.viser { self.varsler.tur(self.ord.gi("tur_tittel"), tekst, kjennes: kjennes) } }
    }

    /// Stopper telefonen appen, kommer dette varselet av seg selv. Så lenge appen går, blir det skjøvet på.
    private func siStoppet() { DispatchQueue.main.async { self.varsler.turStoppet(om: Varsler.STILLE) } }
}

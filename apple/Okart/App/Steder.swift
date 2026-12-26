import CoreLocation

/// Posisjonen, til løpet og til siden. GPS-en startes mens appen synes, så «Når appen er i bruk» holder, også etter at telefonen er låst. iPhone viser et blått merke så lenge løpet går. Vi ber aldri om «Alltid».
final class Steder: NSObject, CLLocationManagerDelegate {
    private let gps = CLLocationManager()
    private var okt: Any? // CLBackgroundActivitySession, fra iOS 17
    private var paa = true // er posisjon slått på for hele telefonen?
    private var gaar = false
    private var folger = false
    private var sidenVil = false
    private var venter: [(String) -> Void] = [] // de som har spurt om lov og venter på svaret
    private(set) var siste: CLLocation?
    private var sendt = false
    private var klokke: Timer?

    var lopet: ((CLLocation) -> Void)?
    var siden: ((CLLocation) -> Void)?
    var synes = false {
        didSet {
            if synes { sePaaTelefonen() }
            oppdater()
        }
    }

    override init() {
        super.init()
        gps.delegate = self
        gps.distanceFilter = kCLDistanceFilterNone
        gps.activityType = .fitness
        gps.desiredAccuracy = kCLLocationAccuracyBest
        gps.pausesLocationUpdatesAutomatically = false
        sePaaTelefonen()
    }

    // ---------- lov ----------
    /// Ordene i felles/bro/bro.json. En iPhone spør bare én gang, så etter et nei er svaret «aldri».
    var lov: String {
        if !paa { return "av" }
        switch gps.authorizationStatus {
        case .notDetermined: return "ikke-spurt"
        case .authorizedWhenInUse, .authorizedAlways: return gps.accuracyAuthorization == .fullAccuracy ? "ja" : "omtrentlig"
        default: return "aldri"
        }
    }

    /// Å spørre om dette kan ta litt tid, så det gjøres ved siden av.
    private func sePaaTelefonen() {
        DispatchQueue.global(qos: .userInitiated).async {
            let ja = CLLocationManager.locationServicesEnabled()
            DispatchQueue.main.async { self.paa = ja }
        }
    }

    func be(_ svar: @escaping (String) -> Void) {
        switch lov {
        case "ikke-spurt":
            venter.append(svar)
            if venter.count == 1 { gps.requestWhenInUseAuthorization() }
        case "omtrentlig":
            gps.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "lop") { [weak self] _ in
                DispatchQueue.main.async { svar(self?.lov ?? "nei") }
            }
        default: svar(lov)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        sePaaTelefonen()
        guard gps.authorizationStatus != .notDetermined else { return }
        let alle = venter
        venter = []
        for svar in alle { svar(lov) }
        oppdater()
    }

    // ---------- å følge med ----------
    func folgLopet(_ ja: Bool) {
        folger = ja
        oppdater()
    }

    func folgSiden(_ ja: Bool) {
        sidenVil = ja
        oppdater()
        if ja, synes, let l = siste ?? gps.location, -l.timestamp.timeIntervalSinceNow < 10 { siden?(l) } // så siden slipper å vente på den neste
    }

    /// Hvor hardt GPS-en skal jobbe. Målingene kommer like ofte uansett.
    var innsats = Innsats.full {
        didSet {
            if innsats == oldValue { return }
            gps.desiredAccuracy = innsats == .full ? kCLLocationAccuracyBest : innsats == .rolig ? kCLLocationAccuracyNearestTenMeters : kCLLocationAccuracyKilometer
            Krok.logg("innsats \(innsats.rawValue)")
        }
    }

    private func oppdater() {
        let tilSiden = sidenVil && synes, skal = folger || tilSiden
        if folger != gps.allowsBackgroundLocationUpdates {
            gps.allowsBackgroundLocationUpdates = folger
            gps.showsBackgroundLocationIndicator = folger
            if #available(iOS 17, *) {
                (okt as? CLBackgroundActivitySession)?.invalidate()
                okt = folger ? CLBackgroundActivitySession() : nil
            }
        }
        if !folger { innsats = .full }
        if skal != gaar {
            gaar = skal
            if skal { gps.startUpdatingLocation() } else { gps.stopUpdatingLocation() }
        }
        if !tilSiden {
            klokke?.invalidate()
            klokke = nil
        } else if klokke == nil {
            // Står løperen stille, kan det gå mer enn et sekund mellom målingene. Da får siden den forrige en gang til
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sendIgjen() }
            RunLoop.main.add(t, forMode: .common)
            klokke = t
        }
    }

    private func sendIgjen() {
        if !sendt, let l = siste, -l.timestamp.timeIntervalSinceNow < 10 { siden?(l) }
        sendt = false
    }

    /// Kjøres hvert sekund i et løp. Har telefonen en nyere måling enn den siste vi fikk, tar vi den.
    func sjekk() {
        if let l = gps.location, l.timestamp > (siste?.timestamp ?? .distantPast), -l.timestamp.timeIntervalSinceNow < 5 { ta(l) }
    }

    private func ta(_ l: CLLocation) {
        siste = l
        if folger { lopet?(l) }
        if sidenVil && synes {
            sendt = true
            siden?(l)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for l in locations where l.timestamp > (siste?.timestamp ?? .distantPast) { ta(l) }
    }

    /// Uten GPS-mottak sier telefonen at stedet er ukjent, og fortsetter å lete. Reglene merker selv at det er stille.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { Krok.antall.ukjent += 1 }
}

import CoreLocation

/// Posisjonen, til løpet og til siden. GPS-en startes mens appen synes, så «Når appen er i bruk» holder, også etter at telefonen er låst. iPhone viser et blått merke så lenge løpet går. Vi ber aldri om «Alltid».
final class Steder: NSObject, CLLocationManagerDelegate {
    private let gps = CLLocationManager() // spør aldri om gps.location: i simulatoren sto appen stille i over ti sekunder mens den ventet på svaret
    private var okt: Any? // CLBackgroundActivitySession, fra iOS 17
    private var paa = true // er posisjon slått på for hele telefonen?
    private var gaar = false
    private var folger = false
    private var sidenVil = false
    private var venter: [(String) -> Void] = [] // de som har spurt om lov og venter på svaret
    private(set) var siste: CLLocation?
    private var sendt = false
    private var klokke: Timer?
    private var startetUsett = false // begynte å følge med mens appen ikke var på skjermen

    /// Hva Trygg trening trenger. nil når ingen trening går. av: barnet er inne, og målingene brukes ikke. iPhone setter appen på vent uten posisjon, så da ber vi bare om den aller groveste, og GPS-en hviler.
    var trygg: Leting? {
        didSet {
            if trygg == oldValue { return }
            Krok.logg("trygg leting \(trygg?.rawValue ?? "slutt")")
            oppdater()
        }
    }

    /// En tur med «Samle inn» går.
    var turen = false { didSet { if turen != oldValue { oppdater() } } }

    /// Får det nye ordet når løperen endrer hva appen får lov til.
    var lovEndret: ((String) -> Void)?

    var lopet: ((CLLocation) -> Void)?
    var siden: ((CLLocation) -> Void)?
    var synes = false {
        didSet {
            if synes {
                sePaaTelefonen()
                if startetUsett { slutt() } // iPhone gir ikke alltid posisjonen til en app den startet selv. Nå kan vi begynne på nytt
            }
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
            DispatchQueue.main.async {
                self.paa = ja
                self.lovEndret?(self.lov)
            }
        }
    }

    func be(_ svar: @escaping (String) -> Void) {
        switch lov {
        case "ikke-spurt":
            venter.append(svar)
            if venter.count == 1 {
                Krok.logg("spør om posisjon")
                gps.requestWhenInUseAuthorization()
            }
        case "omtrentlig":
            gps.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "lop") { [weak self] _ in
                DispatchQueue.main.async {
                    svar(self?.lov ?? "nei")
                    if let self { self.lovEndret?(self.lov) }
                }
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
        lovEndret?(lov)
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
        if ja, synes, let l = siste, -l.timestamp.timeIntervalSinceNow < 10 { siden?(l) } // så siden slipper å vente på den neste
    }

    /// Hvor hardt GPS-en skal jobbe. Målingene kommer like ofte uansett.
    var innsats = Innsats.full {
        didSet {
            if innsats == oldValue { return }
            Krok.logg("innsats \(innsats.rawValue)")
            settNoyaktighet()
        }
    }

    /// Den som trenger mest, bestemmer.
    private func settNoyaktighet() {
        let ny: CLLocationAccuracy
        if folger && innsats == .full || trygg == .full || turen || !folger && (trygg == nil || sidenVil && synes) { ny = kCLLocationAccuracyBest } else if folger && innsats == .rolig || trygg == .spar { ny = kCLLocationAccuracyNearestTenMeters } else { ny = folger ? kCLLocationAccuracyKilometer : kCLLocationAccuracyThreeKilometers }
        if gps.desiredAccuracy != ny { gps.desiredAccuracy = ny }
    }

    private func slutt() {
        startetUsett = false
        gaar = false
        gps.stopUpdatingLocation()
        gps.allowsBackgroundLocationUpdates = false
    }

    private func oppdater() {
        let tilSiden = sidenVil && synes, bak = folger || trygg != nil || turen, skal = bak || tilSiden
        if bak != gps.allowsBackgroundLocationUpdates {
            startetUsett = bak && !synes
            gps.allowsBackgroundLocationUpdates = bak
            gps.showsBackgroundLocationIndicator = bak
            if #available(iOS 17, *) {
                (okt as? CLBackgroundActivitySession)?.invalidate()
                okt = bak ? CLBackgroundActivitySession() : nil
            }
        }
        if !folger { innsats = .full }
        settNoyaktighet()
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

    private func ta(_ l: CLLocation) {
        siste = l
        if folger || turen || (trygg ?? .av) != .av { lopet?(l) }
        if sidenVil && synes {
            sendt = true
            siden?(l)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Stiller noen klokka på telefonen bakover, er den forrige målingen plutselig fra framtiden. Da teller den ikke
        for l in locations where l.timestamp > (siste?.timestamp ?? .distantPast) || (siste?.timestamp.timeIntervalSinceNow ?? 0) > 2 { ta(l) }
    }

    /// Uten GPS-mottak sier telefonen at stedet er ukjent, og fortsetter å lete. Reglene merker selv at det er stille.
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { Krok.antall.ukjent += 1 }
}

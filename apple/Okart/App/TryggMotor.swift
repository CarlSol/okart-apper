import AudioToolbox
import CoreLocation
import Network
import UIKit

/// Trygg trening på telefonen til et barn. Hva som sendes og når, står i Kjerne/Trygg.swift. Her er det iPhone trenger.
/// Alt går i en egen kø, så løpet aldri venter på nettet eller på en fil. Bare GPS-en og varslene er på hovedtråden.
/// Uten en kode tjeneren har godtatt, gjør den ingenting: ingen klokke, ingen posisjon, ingen fil og ingen varsler.
final class TryggMotor: TryggVerden {
    private let ko = DispatchQueue(label: "trygg", qos: .userInitiated)
    // Bare på hovedtråden
    private let steder: Steder, varsler: Varsler, ord: Ord
    /// Sender et vink til siden, når den synes.
    var tilSiden: (() -> Void)?
    /// Spiller lyden til et rop om hjelp: «sendt» eller «ikke».
    var lyd: ((String) -> Void)?
    private var viser = false // appen er på skjermen
    // Bare i køen
    private let nett = Nett(Krok.verdi("tryggtjener") ?? VAAR)
    private let klokke = Tryggklokke(vegg: { Int64(Date().timeIntervalSince1970 * 1000) }, gaatt: { Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000) }, oppstart: TryggMotor.oppstart)
    private var trygg: Trygg!
    private var puls: DispatchSourceTimer?
    private var veier: NWPathMonitor?
    private var harNett = true
    private var lov: String
    private var faarVarsle = false
    private var batteriet: Int?
    private var synes = false
    private var slag = 0
    private var skalKjennes = false

    init(_ steder: Steder, _ varsler: Varsler, _ ord: Ord) {
        (self.steder, self.varsler, self.ord) = (steder, varsler, ord)
        lov = steder.lov
        steder.lovEndret = { [weak self] ny in self?.ko.async { self?.nyLov(ny) } }
        ko.async { [self] in
            let lager = Trygglager(URL.applicationSupportDirectory.appendingPathComponent("trygg", isDirectory: true))
            lager.nyMappe = { // skal bli på telefonen, og ikke til iCloud
                var m = $0, ikkeKopi = URLResourceValues()
                ikkeKopi.isExcludedFromBackup = true
                try? m.setResourceValues(ikkeKopi)
            }
            trygg = Trygg(lager, klokke, self)
            trygg.tikk() // rydder bort det som er for gammelt
            guard trygg.gaar else { return }
            Krok.logg("trygg går videre")
            begynn() // appen har vært stoppet
        }
    }

    /// En tekst som er ny hver gang telefonen slås på.
    private static func oppstart() -> String {
        var n = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &n, nil, 0) == 0, n > 0 else { return "" }
        var b = [UInt8](repeating: 0, count: n)
        return sysctlbyname("kern.bootsessionuuid", &b, &n, nil, 0) == 0 ? String(decoding: b.prefix { $0 != 0 }, as: UTF8.self) : ""
    }

    // ---------- fra skjermen ----------
    /// Kallene i felles/trygg/bro.json. Svaret kommer på hovedtråden.
    func kall(_ hva: String, _ kode: String, _ svar: @escaping (Result<Json, Nei>) -> Void) {
        let ferdig = { (r: Result<Json, Nei>) in DispatchQueue.main.async { svar(r) } }
        guard hva == "trygg.bli" else {
            return ko.async { [self] in
                do {
                    if hva == "trygg.hjelp" { try trygg.hjelp() } else if hva == "trygg.lukk" { trygg.lukk() } else if !trygg.iGang { trygg.tikk() } // det gamle svaret skal bort etter ti minutter
                    ferdig(.success(trygg.tilstand()))
                } catch { ferdig(.failure((error as? Nei) ?? Nei(feil: "ukjent"))) }
            }
        }
        seBatteriet()
        varsler.kanVises { [self] ja in
            ko.async { [self] in
                faarVarsle = ja
                trygg.bli(kode) { [self] feil in ferdig(feil.map { .failure(Nei(feil: $0)) } ?? .success(trygg.tilstand())) }
                if trygg.iGang { begynn() }
            }
        }
    }

    /// Hvordan det står, eller nil når telefonen ikke er med på noe.
    func tilstand(_ svar: @escaping (Json?) -> Void) {
        kall("trygg.tilstand", "") { r in
            if case .success(let t) = r, t.ordet("hva") != "kode" { svar(t) } else { svar(nil) }
        }
    }

    /// Appen kommer på skjermen, eller går bort fra den.
    func synes(_ ja: Bool) {
        viser = ja
        if ja { varsler.ryddTrygg() }
        ko.async { [self] in
            synes = ja
            guard trygg.gaar else { return }
            if ja {
                trygg.vekket()
                if ["ikke-spurt", "omtrentlig"].contains(lov) { DispatchQueue.main.async { self.steder.be { _ in } } } // «Tillat én gang» gjelder bare til appen er stoppet
            } else {
                visStand(false)
                siStoppet()
            }
        }
    }

    /// Appen lukkes mens den går, for eksempel fordi noen sveiper den bort.
    func lukkes() {
        if ko.sync(execute: { trygg.gaar }) { varsler.tryggStoppet(om: 3) }
    }

    /// En måling fra GPS-en. Kalles på hovedtråden, og kommer tilbake med en gang.
    func sted(_ l: CLLocation) {
        ko.async { [self] in
            let alder = Int64(-l.timestamp.timeIntervalSinceNow * 1000)
            guard l.horizontalAccuracy >= 0, alder < Trygg.BORTE else { return } // iPhone kan sende et gammelt sted først
            trygg.sted(Tryggsted(tid: klokke.naa() - max(0, alder), lat: l.coordinate.latitude, lon: l.coordinate.longitude, feil: Int(min(9999, l.horizontalAccuracy.rounded()))))
        }
    }

    // ---------- det Trygg trenger ----------
    /// Uten lov til varsler ville telefonen sendt uten at noen så det. Da blir den ikke med.
    func stengt() -> String? {
        switch lov {
        case "ja": return faarVarsle ? nil : "varsler-nei"
        case "av": return "posisjon-av"
        default: return "posisjon-nei"
        }
    }

    func batteri() -> Int? { batteriet }

    /// iPhone gir bare posisjonen til en app som synes når den begynner. Siden kan den gå med telefonen låst.
    func folg() -> Bool {
        guard lov == "ja", synes else { return false }
        begynn()
        DispatchQueue.main.async { self.varsler.ryddTrygg() }
        return true
    }

    func slipp(_ grunn: String) {
        Krok.logg("trygg slutt \(grunn)")
        stans()
        skalKjennes = false
        let v = ord.trygg(trygg.tilstand())
        ko.asyncAfter(deadline: .now() + .milliseconds(Int(Trygg.SLUTT_SYNES) + 1000)) { [weak self] in self?.trygg.tikk() } // tar bort grunnen og nummeret
        DispatchQueue.main.async { [self] in
            // Når GPS-en slippes, setter telefonen appen på vent. Varselet må fram først
            var jobb = UIBackgroundTaskIdentifier.invalid
            let ferdig = {
                if jobb != .invalid { UIApplication.shared.endBackgroundTask(jobb) }
                jobb = .invalid
            }
            jobb = UIApplication.shared.beginBackgroundTask(expirationHandler: ferdig)
            varsler.ryddTrygg()
            if !viser { varsler.tryggSlutt(v.tittel, v.tekst) }
            steder.trygg = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: ferdig)
        }
    }

    func leting(_ hva: Leting) -> Bool {
        guard hva == .av || lov == "ja" else { return false }
        DispatchQueue.main.async { self.steder.trygg = hva }
        return true
    }

    func send(_ nr: Int64, _ sti: String, _ billett: String?, _ tekst: String) {
        nett.send(sti, billett, tekst, ko) { [weak self] status, svar in self?.trygg.svar(nr, status, svar) }
    }

    func siFra(_ navn: String) {
        Krok.logg("trygg \(navn)")
        skalKjennes = true // med telefonen låst rister varselet i tillegg
        if navn != "kommer" { return DispatchQueue.main.async { self.lyd?(navn) } }
        guard synes else { return }
        for i in 0..<2 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.6) { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) } }
    }

    func endret() {
        let kjennes = skalKjennes
        skalKjennes = false
        if trygg != nil, trygg.gaar, !synes { visStand(kjennes) }
        DispatchQueue.main.async { self.tilSiden?() }
    }

    // ---------- det som går ----------
    /// Tikker så lenge en trening går.
    private func begynn() {
        guard puls == nil else { return }
        slag = 0
        let t = DispatchSource.makeTimerSource(queue: ko)
        t.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in self?.slaa() }
        t.resume()
        puls = t
        let v = NWPathMonitor()
        v.pathUpdateHandler = { [weak self] vei in
            guard let self else { return }
            let har = vei.status == .satisfied
            if har, !self.harNett, self.trygg.gaar { self.trygg.nettet() }
            self.harNett = har
        }
        v.start(queue: ko)
        veier = v
    }

    private func stans() {
        puls?.cancel()
        puls = nil
        veier?.cancel()
        veier = nil
        harNett = true
    }

    private func slaa() {
        if slag % 20 == 0 {
            DispatchQueue.main.async { self.seBatteriet() }
            if trygg.gaar { siStoppet() }
        }
        slag += 1
        trygg.tikk()
        guard trygg.iGang else { return stans() }
        if slag % 60 == 0, !synes, trygg.gaar { // har barnet sveipet bort varselet, kommer det igjen
            let v = ord.trygg(trygg.tilstand())
            DispatchQueue.main.async { if !self.viser { self.varsler.tryggHvisBorte(v.tittel, v.tekst) } }
        }
    }

    private func nyLov(_ ny: String) {
        if ny == lov { return }
        lov = ny
        guard trygg.gaar else { return }
        trygg.nektet = ny != "ja"
        trygg.vekket()
    }

    /// Varselet på låst skjerm. Ingen navn, for alle kan lese det.
    private func visStand(_ kjennes: Bool) {
        let v = ord.trygg(trygg.tilstand())
        DispatchQueue.main.async { if !self.viser { self.varsler.trygg(v.tittel, v.tekst, kjennes: kjennes) } }
    }

    /// Stopper telefonen appen, kommer dette varselet av seg selv. Så lenge appen går, blir det skjøvet på.
    private func siStoppet() { DispatchQueue.main.async { self.varsler.tryggStoppet(om: Varsler.STILLE) } }

    private func seBatteriet() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let b = UIDevice.current.batteryLevel // under 0 når telefonen ikke vet det
        ko.async { self.batteriet = b < 0 ? nil : Int((b * 100).rounded()) }
    }
}

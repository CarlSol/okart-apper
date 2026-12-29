import CoreLocation
import UIKit

/// Løpet på telefonen: tar imot GPS-en, piper, rister og lagrer, også når telefonen er låst. Nettsiden går i en annen prosess, så krasjer den, merkes det ikke her.
/// Alt skjer på hovedtråden. Bare lyden går for seg selv, så et pip aldri holder igjen en måling.
final class Motor: NSObject, Verden {
    static let den = Motor()

    let steder = Steder()
    let signal = Signal()
    let varsler: Varsler
    let ord: Ord
    private(set) var lopene: Lopene!
    private(set) var tur: TurMotor!
    private let lager: Lager
    private var puls: Timer?
    private var slag = 0
    private var sparing: Sparing?
    private var videre = Videre()
    private var gjelder: (navn: String, tittel: String, tekst: String)? // varselet om en post, til løperen er videre eller har trykket
    private var forbi: DispatchWorkItem?, enTil: DispatchWorkItem?
    private var forskjell: Int64 = 0 // fra tiden siden telefonen ble slått på, til klokka

    /// De som får hver måling, i bakgrunnen også: stedet, og tiden i ms på klokka til løpet. Turen i «Samle inn» har sin egen kø, og holder aldri igjen løpet. Uten nett går løpet akkurat som før.
    private var mottakere: [(CLLocation, Int64) -> Void] = []

    /// Tar imot vinkene til siden. De sendes bare når siden synes.
    var tilSiden: ((String) -> Void)?

    /// Kjøres når appen begynner å følge et løp.
    var begynt: (() -> Void)?

    /// Synes appen på skjermen?
    var synes = false {
        didSet {
            steder.synes = synes
            tur.synes(synes)
            if synes {
                tie("åpnet")
                varsler.rydd()
            }
            Krok.logg("skjerm \(synes ? 1 : 0)")
        }
    }

    private override init() {
        ord = Ord(Bundle.main.url(forResource: "nb", withExtension: "json").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
        varsler = Varsler(ord)
        let mappe = egenMappe("lop")
        lager = Lager(mappe)
        utenKopi(mappe)
        super.init()
        lopene = Lopene(lager, self)
        mottakere = [
            { [weak self] l, tid in
                let meter = 111_320.0, bredde = l.coordinate.latitude * .pi / 180
                self?.sparing?.maaling(x: l.coordinate.longitude * meter * cos(bredde), y: l.coordinate.latitude * meter, feil: l.horizontalAccuracy, tid: tid)
            },
            { [weak self] l, tid in self?.lopene.sted(lon: l.coordinate.longitude, lat: l.coordinate.latitude, feil: l.horizontalAccuracy, tid: tid) },
            { [weak self] l, _ in self?.tur.sted(l) },
        ]
        steder.lopet = { [weak self] in self?.sted($0) }
        steder.siden = { [weak self] in self?.stedTilSiden($0) }
        tur = TurMotor(steder, varsler, ord)
        tur.tilSiden = { [weak self] in self?.send($0, $1) }
        steder.lovEndret = { [weak self] in self?.tur.nyLov($0) }
    }

    /// Kjøres når appen starter. Er det telefonen selv som starter den uten at noen ser det, var den stoppet midt i et løp. Da går løpet videre når vi får lov.
    /// Åpner løperen appen, er det siden som ber om det (se felles/bro/bro.md).
    func oppstart() {
        tur.oppstart()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
            guard !synes, UIApplication.shared.applicationState == .background, let l = lopene.avbrutt() else { return }
            let gikk = lopene.fortsett(l)
            Krok.logg("etter stopp \(gikk ? 1 : 0)")
            if !gikk { varsler.siStoppet(om: 1) }
        }
    }

    /// Appen lukkes mens den går, for eksempel fordi løperen sveiper den bort.
    func lukkes() {
        tur.lukkes()
        guard lopene.aktiv != nil else { return }
        lopene.stoppet()
        varsler.siStoppet(om: 3)
    }

    // ---------- det løpet trenger ----------
    /// Denne klokka går også når telefonen sover, og bryr seg ikke om at noen stiller den andre.
    private func sidenPaa() -> Int64 { Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000) }

    func naa() -> Int64 {
        if lopene.aktiv == nil { forskjell = Int64(Date().timeIntervalSince1970 * 1000) - sidenPaa() }
        return sidenPaa() + forskjell
    }

    func stengt() -> String? {
        switch steder.lov {
        case "ja": return nil
        case "av": return "posisjon-av"
        default: return "posisjon-nei"
        }
    }

    func folg(_ lop: Lop) -> Bool {
        guard stengt() == nil else { return false }
        sparing = Sparing(fra: naa(), grov: lop.loype.regler.grov)
        steder.innsats = .full
        steder.folgLopet(true)
        if let l = steder.siste, -l.timestamp.timeIntervalSinceNow < 10 { sted(l) } // så løpet vet hvor løperen er med en gang
        glemPosten()
        slag = 0
        puls?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.slaa() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        puls = t
        varsler.rydd()
        varsler.siStoppet(om: Varsler.STILLE)
        signal.gjorKlar()
        begynt?()
        Krok.logg("følger 1")
        return true
    }

    func slipp(_ lop: Lop, ferdig: Bool) {
        puls?.invalidate()
        puls = nil
        varsler.ikkeStoppet()
        Krok.logg("følger 0")
        // GPS-en går til lyden er ferdig. Ellers kan telefonen sette appen på vent midt i den
        signal.etterpaa { [self] in if lopene.aktiv == nil { steder.folgLopet(false) } }
    }

    func signal(_ navn: String, _ lop: Lop, _ i: Int?) {
        glemPosten()
        let v = ord.varsel(navn, lop, i), lyd = Varsling.valgt(navn, Signal.risting)
        signal.spill(navn, synes: synes)
        if !synes, let v { vis(v.tittel, v.tekst, lyd?.ms ?? 0, signal.nummer) }
        guard navn == "post" || navn == "feil" else { return }
        videre.begynn()
        gjelder = (navn, v?.tittel ?? "", v?.tekst ?? "")
        passPaa()
        guard let om = lyd?.igjen else { return }
        let t = DispatchWorkItem { [weak self] in self?.enGangTil() }
        enTil = t
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(om), execute: t)
    }

    /// Med telefonen låst er det varselet som får den til å riste. Så lenge lyden gjentas, kommer varselet igjen hvert tredje sekund. Det tar plassen til det forrige.
    private func vis(_ tittel: String, _ tekst: String, _ igjen: Int, _ nr: Int) {
        varsler.vis(tittel, tekst, rister: Signal.risting != .av)
        guard Signal.risting.gjenta, igjen > 3000 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if let self, self.signal.nummer == nr, !self.synes { self.vis(tittel, tekst, igjen - 3000, nr) }
        }
    }

    /// Varselet slutter når løperen er på vei videre. Posisjonen kommer én gang i sekundet, så vi regner ut når det er.
    private func passPaa() {
        forbi?.cancel()
        guard gjelder != nil, let om = videre.igjen(sidenPaa()) else { return }
        let t = DispatchWorkItem { [weak self] in self?.tie("videre") }
        forbi = t
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(om)), execute: t)
    }

    /// Én gang til, og aldri mer. Riktig post bare når løperen står der, og feil post når hen fortsatt er i nærheten.
    private func enGangTil() {
        guard let g = gjelder else { return }
        guard g.navn == "post" ? videre.staar : (videre.igjen(sidenPaa()) ?? 0) > 1000 else { return glemPosten() }
        signal.spill(g.navn, igjen: true, synes: synes)
        if !synes, !g.tittel.isEmpty { varsler.vis(g.tittel, g.tekst, rister: Signal.risting.gjenta) }
    }

    private func glemPosten() {
        gjelder = nil
        forbi?.cancel()
        enTil?.cancel()
    }

    /// Løperen har kommet videre, eller har tatt fram telefonen.
    func tie(_ hvorfor: String) {
        glemPosten()
        signal.stopp(hvorfor)
    }

    func send(_ hva: String, _ data: Json) {
        guard synes else { return }
        Krok.antall.vink += 1
        tilSiden?(Json.objekt([.init(navn: "v", verdi: .nr(1)), .init(navn: "hva", verdi: .tekst(hva)), .init(navn: "data", verdi: data)]).utskrift)
    }

    private func slaa() {
        lopene.tikk()
        guard lopene.aktiv != nil else { return }
        slag += 1
        steder.innsats = sparing?.innsats(naa()) ?? .full
        // Stopper telefonen appen, kommer dette varselet av seg selv. Så lenge appen går, blir det skjøvet på
        if slag % 20 == 0 { varsler.siStoppet(om: Varsler.STILLE) }
        Krok.puls(steder.innsats, lager.skrevet, synes)
    }

    // ---------- stedene ----------
    private func sted(_ l: CLLocation) {
        Krok.antall.steder += 1
        let alder = Int64(max(0, -l.timestamp.timeIntervalSinceNow) * 1000), tid = naa() - alder
        if l.horizontalAccuracy >= 0 {
            videre.sted(lon: l.coordinate.longitude, lat: l.coordinate.latitude, ms: sidenPaa() - alder)
            if gjelder != nil { passPaa() }
        }
        for ta in mottakere { ta(l, tid) }
    }

    private func stedTilSiden(_ l: CLLocation) {
        guard l.horizontalAccuracy >= 0 else { return }
        send("posisjon.ny", .objekt([
            .init(navn: "lon", verdi: .nr(l.coordinate.longitude)), .init(navn: "lat", verdi: .nr(l.coordinate.latitude)),
            .init(navn: "feil", verdi: .nr((l.horizontalAccuracy * 10).rounded() / 10)), .init(navn: "tid", verdi: .nr(Int64(l.timestamp.timeIntervalSince1970 * 1000))),
        ]))
    }
}

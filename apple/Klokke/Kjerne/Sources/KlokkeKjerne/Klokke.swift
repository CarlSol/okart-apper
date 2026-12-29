#if canImport(CoreGraphics)
import CoreGraphics // CGRect. På Linux ligger den i Foundation
#endif
import Foundation
import OkartRegler

/// Skjermene. Rekkefølgen og ordene er de samme som på Garmin.
public enum Skjerm: String, Sendable {
    case meny, omAppen, varsling, sider
    case venter, tall, stopp, faatt, henter, sedeg, lov, klar
    case lop, valg, hvilken, bekreft, tatt, feilpost, her, kart
    case hvorTil, tilbake, framme
    case videre // appen har vært stoppet midt i et løp
    case resultat, lagre, lagrer, lagret, ikkeLagret
}

/// Sidene løperen kan se på under løpet. Hjulet bytter mellom dem. Tallene lagres, så en ny side får et nytt tall.
public enum Bildevalg: Int, CaseIterable, Codable, Sendable {
    case strekket = 0, posten = 1, hele = 2, tall = 3
    case tider = 4, snitt = 5, imaal = 6, siste = 7, lengde = 8
}

/// Valgene under løpet.
public enum Valg: Hashable, Sendable {
    case seKart, tilbake, ved, her, hopp, avslutt
}

/// Hvor sporet kan føre løperen tilbake.
public enum Maal: Equatable, Sendable {
    case post(Int), loypa, start
}

public struct Tilbakevalg: Equatable, Sendable {
    public let maal: Maal
    public let plass: Int // i sporet
    public let meter: Double
}

public struct Sporsmaal: Equatable, Sendable {
    enum Ja: Equatable { case knapp(Int), her, hopp(Int), slutt, slett }
    public let tittel: String
    public let tekst: String
    let ja: Ja
    let sperre: Int64
}

/// En linje i resultatet.
public struct Rad: Equatable, Sendable {
    public let i: Int
    public let navn: String
    public let tid: String
    public let tatt: Bool
}

/// Hva knappen gjør når noe har gått galt.
public enum Igjen: Sendable { case tall, meny }

/// Hele appen uten skjermen: hvor løperen er i appen, hva knappene gjør, hentingen og løpet.
@MainActor
public final class Klokke {
    public private(set) var skjerm: Skjerm = .meny
    public var endret: () -> Void = {}
    private let verden: Verden
    private let lager: Lager
    private var fra: Int64 = 0 // da skjermen kom fram
    private var til: Int64 = 0 // da den går bort av seg selv. 0 er aldri

    /// Skjermen i ekte skjermpunkter.
    public let bredde: Double
    public let hoyde: Double

    // henting
    public private(set) var tall = ""
    public private(set) var tallUt: Int64 = 0
    public private(set) var borte = false // får ikke kontakt akkurat nå
    public private(set) var tekst = ""
    public private(set) var igjen: Igjen = .tall
    public private(set) var kartStopp = "" // hvorfor kartet ikke blir hentet
    public private(set) var kartBorte = false // løypa ligger ikke hos O-kart lenger, så det hjelper ikke å prøve igjen
    public private(set) var henterKart = false
    private var lapp = ""
    private var spurt: Int64 = 0
    private var venterSvar = false // venter på svar
    private var runde = 0 // øker når det vi venter på, ikke gjelder lenger

    // løypa
    public private(set) var pakke: Pakke?
    public private(set) var kartfil: Kartfil?
    private var json = Data()
    private var billett = ""
    public private(set) var oppstart = true // «Se deg for» kommer før start. Fra menyen er den bare til å lese

    // løpet
    public private(set) var lop: Postlop?
    public private(set) var sted: Maaling?
    public private(set) var spor: [Gaatt] = []
    private var ulagret = 0 // så mange av stedene er lagret
    private var raa: [(tid: Int64, lat: Double, lon: Double)] = []
    public private(set) var gpsBorte = false
    private var borteTid: Int64 = 0
    public private(set) var visning: Bildevalg = .strekket
    public private(set) var post = 0 // den det gjelder på «Post tatt» og «Feil post»
    public private(set) var strekktid: Int64 = 0
    public private(set) var sporsmaal: Sporsmaal?
    private var sist: Int64 = 0
    private var lagretTid: Int64 = 0
    private var lagres = false // løperen har sagt ja til Trening
    private var iTrening = false // og turen ligger der
    private var skriver: String? // turen Helse ikke har svart om ennå
    private var forsoek = 0
    private var ganger = 0 // så mange ganger er den samme turen prøvd lagret
    public private(set) var ikkeLov = false // Helse sa nei
    private var gpsFra: Int64 = 0
    private var gpsPaa = false

    // når løperen lurer på hvor hun er
    public private(set) var fri: Utsnitt? // kartet slik løperen har zoomet og flyttet det
    public private(set) var herErHele = false
    public private(set) var herUte = false
    public private(set) var vei: Veien?
    public private(set) var veiTil: Maal = .start
    public private(set) var heleVeien = false // hele veien tilbake på én gang, ikke bare det nærmeste
    public private(set) var tilbakevalg: [Tilbakevalg] = []
    private var saFeilVei = false
    private var fikkVei = false // står i resultatet
    public var kompass: Double? // dit løperen ser, i radianer fra magnetisk nord med klokka. nil når klokka ikke vet det

    static let spoerHvert: Int64 = 4000 // ms mellom hver gang klokka spør om løypa er kommet
    static let liste: Int64 = 30_000 // så lenge en liste står åpen under løpet, så ingen løper videre uten kart
    static let lagrefrist: Int64 = 25_000 // så lenge venter løperen på Helse før klokka sier at turen ikke er lagret ennå
    static let sperre: Int64 = 700 // så lenge «Avslutt» og «Slett» er sperret, så et dobbelt trykk ikke avgjør noe

    public init(_ verden: Verden, _ lager: Lager, bredde: Double, hoyde: Double) {
        self.verden = verden
        self.lager = lager
        self.bredde = bredde
        self.hoyde = hoyde
        if !fortsett() { gaa(.meny) }
    }

    private func gaa(_ s: Skjerm, _ ms: Int64 = 0) {
        skjerm = s
        fra = verden.naa
        til = ms == 0 ? 0 : fra + ms
        if s != .kart && s != .her { fri = nil }
        stillGps()
        endret()
    }

    private func stillGps() {
        let paa = [.faatt, .henter, .sedeg, .klar].contains(skjerm) && oppstart || (skjerm == .varsling || skjerm == .sider) && fraKlar || iGang || vei != nil
        if paa == gpsPaa { return }
        gpsPaa = paa
        if !paa { sted = nil }
        verden.gps(paa)
    }

    private func stopp(_ t: String, _ i: Igjen) {
        tekst = t
        igjen = i
        gaa(.stopp)
    }

    public var loyper: [Lagret] { return lager.loyper }

    public func meny() {
        stille()
        runde += 1
        venterSvar = false
        lop = nil
        lagres = false
        iTrening = false
        vei = nil
        gaa(.meny)
    }

    public func omAppen() { gaa(.omAppen) }

    // ---------- lyd og risting ----------
    /// Kraftig er det vanlige. Rolig er for den som ikke liker det.
    public var rolig: Bool {
        get { return lager.rolig }
        set { lager.rolig = newValue; stille(); endret() }
    }
    private var fraKlar = false

    public func varsling() {
        fraKlar = skjerm == .klar
        gaa(.varsling)
    }

    public func proevVarsel() { if varsler { stille(); endret() } else { varsle(.post) } }

    private var varselTil: Int64 = 0
    private var varselSted: Maaling?

    private var varselFra: Int64 = 0
    private var varselIgjen: Varsel? // kommer én gang til hvis løperen blir stående
    private var nylig: [Maaling] = [] // de siste gode målingene, til farten

    static let ferdigInnen = 15.0 // meter fra der varselet begynte
    static let postIgjen: Int64 = 4500
    static let feilIgjen: Int64 = 3600

    private func varsle(_ v: Varsel, igjen: Bool = false) {
        let q = Varselplan.av(v, kraftig: !rolig)
        varselFra = verden.naa
        varselTil = varselFra + q.varer
        varselSted = fersk
        varselIgjen = !igjen && !rolig && iGang && (v == .post || v == .feil) ? v : nil
        let nr = varselFra
        verden.varsle(v, kraftig: !rolig, igjen: igjen) { [weak self] in
            guard let self, self.varselFra == nr, self.varselTil != 0 else { return false }
            return v != .post || !self.iGang || self.kommet(om: Int64(q.ms)) <= Klokke.ferdigInnen
        }
        endret()
    }

    /// Meter i sekundet mellom de siste målingene. Vet ikke klokka det, regner den med at løperen løper.
    private var farten: Double {
        guard let n = nylig.last, let e = nylig.last(where: { n.tid - $0.tid >= 1900 }), n.tid - e.tid < 10_000 else { return 3 }
        return meter(e, n) / Double(n.tid - e.tid) * 1000
    }

    /// Så langt fra der varselet begynte er løperen om så mange ms.
    private func kommet(om ms: Int64) -> Double {
        guard let a = varselSted, let s = nylig.last else { return farten * Double(verden.naa - varselFra + ms) / 1000 }
        return meter(a, s) + farten * Double(max(0, verden.naa - s.tid) + ms) / 1000
    }

    /// Det samme varselet én gang til, bare når løperen fortsatt står der.
    private func kanskjeIgjen() {
        guard let v = varselIgjen, verden.naa - varselFra >= (v == .post ? Klokke.postIgjen : Klokke.feilIgjen) else { return }
        varselIgjen = nil
        guard let a = varselSted, let s = fersk else { return }
        if v == .post ? meter(a, s) <= 8 && farten < 1.5 : meter(a, s) <= Klokke.ferdigInnen { varsle(v, igjen: true) }
    }

    /// Rister og piper klokka nå?
    public var varsler: Bool { return verden.naa < varselTil }

    /// Løperen har merket varselet. Et trykk hvor som helst på skjermen holder.
    public func stille() {
        guard varselTil != 0 else { return }
        varselTil = 0
        varselSted = nil
        varselIgjen = nil
        verden.stille()
    }

    // ---------- hente løypa ----------
    public func hentTall() {
        meny()
        gaa(.venter)
        let nr = runde
        Task {
            let svar = await verden.hent("/k/ny", Data(#"{"slag":"apple","knekk":1}"#.utf8))
            guard nr == runde, skjerm == .venter else { return }
            struct Ny: Decodable { let kode: String; let lapp: String; let sek: Int64? }
            guard let s = svar, s.status == 200, let ny = try? JSONDecoder().decode(Ny.self, from: s.data) else {
                return stopp(Klokke.hvorfor(svar, "Fikk ikke et tall. Prøv igjen."), .tall)
            }
            tall = ny.kode
            lapp = ny.lapp
            tallUt = verden.naa + (ny.sek ?? 600) * 1000
            spurt = verden.naa
            borte = false
            gaa(.tall)
        }
    }

    private func seEtter() {
        spurt = verden.naa
        venterSvar = true
        let nr = runde
        Task {
            let svar = await verden.hent("/k/v/" + lapp, nil)
            guard nr == runde, skjerm == .tall else { return }
            venterSvar = false
            guard let s = svar, s.status < 500 else { borte = true; return endret() } // prøver igjen om fire sekunder
            borte = false
            guard s.status == 200 else { return stopp(Klokke.hvorfor(s, "Tallet på klokka gjelder ikke lenger. Hent et nytt."), .tall) }
            struct Venter: Decodable { let venter: Int?; let bill: String? }
            let v = try? JSONDecoder().decode(Venter.self, from: s.data)
            if v?.venter != nil { return endret() }
            do {
                guard let bill = v?.bill else { throw PakkeFeil.ikkeHel }
                bruk(try Pakke(json: s.data), s.data, bill)
                oppstart = true
                gaa(.faatt)
            } catch PakkeFeil.nyere {
                stopp("O-kart på klokka er for gammel. Oppdater appen.", .meny)
            } catch {
                stopp("Løypa kom ikke helt fram. Send den på nytt.", .tall)
            }
        }
    }

    /// Det løperen skal gjøre når nettet svarer noe annet enn det vi ba om. O-kart sier det selv når den kan.
    static func hvorfor(_ svar: Nettsvar?, _ ellers: String) -> String {
        struct Nei: Decodable { let feil: String }
        guard let s = svar else { return "Klokka er uten nett. Ha telefonen i nærheten, eller gå dit du har dekning." }
        if let n = try? JSONDecoder().decode(Nei.self, from: s.data) { return n.feil }
        switch s.status {
        case 429: return "For mange har spurt herfra. Vent ti minutter."
        case 503: return "Mange henter løyper akkurat nå. Vent litt, og prøv igjen."
        case 400: return "O-kart på klokka er for gammel. Oppdater appen."
        case 500...: return "Noe gikk galt hos O-kart. Prøv igjen om litt."
        default: return ellers
        }
    }

    /// Gjør løypa klar. Alt som hørte til den forrige, slippes.
    private func bruk(_ p: Pakke, _ data: Data, _ bill: String) {
        runde += 1
        pakke = p
        json = data
        billett = bill
        kartfil = lager.kart(p.id).flatMap { Kartfil($0, p) }
        henterKart = false
        kartStopp = ""
        kartBorte = false
        sted = nil
        raa = []
    }

    public var manglerKart: Bool { return pakke.map { !$0.bilder.isEmpty && kartfil == nil } ?? false }

    /// «Hent kartet»
    public func taImot() {
        guard let p = pakke else { return }
        kartfil = nil // den samme løypa sendt på nytt kan ha et nytt kart
        guard lager.legg(json, p, billett) else { return stopp("Klokka er full. Slett noen apper eller bilder på den.", .meny) }
        if manglerKart {
            gaa(.henter)
            hentKart()
        } else {
            gaa(.sedeg)
        }
    }

    /// Henter kartet, eller prøver igjen.
    public func hentKart() {
        guard let p = pakke, manglerKart, !henterKart else { return }
        henterKart = true
        kartStopp = ""
        kartBorte = false
        let nr = runde
        Task {
            var svar: Nettsvar?
            for n in 0..<5 {
                if n > 0 { await verden.vent(Int64(n) * 2000) }
                guard nr == runde else { return }
                svar = await verden.hent("/k/b/" + billett + "/alt", nil)
                guard nr == runde else { return }
                if let s = svar, s.status == 200, let k = Kartfil(s.data, p) {
                    henterKart = false
                    guard lager.leggKart(p.id, s.data) else { kartStopp = "Klokka er full. Slett noen apper eller bilder på den."; return endret() }
                    kartfil = k
                    if skjerm == .henter { gaa(.sedeg) } else { endret() }
                    return
                }
                if let s = svar, (400..<500).contains(s.status) { break } // da hjelper det ikke å prøve igjen
            }
            henterKart = false
            kartBorte = svar?.status == 404
            kartStopp = kartBorte ? "Kartet er ikke her lenger. Hent løypa på nytt." : Klokke.hvorfor(svar.flatMap { $0.status == 200 ? nil : $0 }, "Kartet kom ikke fram. Prøv igjen.")
            endret()
        }
        endret()
    }

    /// En løype som ligger på klokka fra før. Mangler den kart, prøver vi å hente det.
    public func apne(_ id: String) {
        guard let l = loyper.first(where: { $0.id == id }), let d = lager.loype(id), let p = try? Pakke(json: d) else {
            lager.slett(id)
            return stopp("Løypa er borte. Hent den på nytt.", .tall)
        }
        bruk(p, d, l.billett)
        oppstart = true
        hentKart()
        gaa(.sedeg)
    }

    public func slettLoype(_ id: String) {
        lager.slett(id)
        if pakke?.id == id { pakke = nil; kartfil = nil }
        endret()
    }

    public func omKartet() {
        oppstart = false
        gaa(.sedeg)
    }

    /// «Jeg har lest det»
    public func lest() {
        if !oppstart { return meny() }
        gaa(verden.maaSpoerre ? .lov : .klar)
    }

    /// Klokka spør om posisjon og Helse, og løperen svarer.
    public func spoer() {
        Task {
            await verden.spoer()
            if skjerm == .lov { gaa(.klar) }
        }
    }

    public var hinder: Hinder? { return verden.hinder }

    // ---------- posisjonen og tiden ----------
    /// feil er meter, slik klokka melder den. Under 0 betyr at den ikke vet hvor den er. tid er tiden målingen ble tatt, ikke da den kom.
    public func maaling(lon: Double, lat: Double, feil: Double, tid: Int64) {
        guard let p = pakke, gpsPaa else { return }
        if let s = sted, tid - s.tid < 500 { return } // reglene tar høyst én måling i sekundet
        let m = p.plass.maaling(lon: lon, lat: lat, feil: feil, tid: tid)
        sted = m
        if feil >= 0, feil <= p.loype.regler.grov {
            nylig.append(m)
            if nylig.count > 8 { nylig.removeFirst() }
        }
        if let s = varselSted, feil >= 0, meter(s, m) > Klokke.ferdigInnen { stille() } // løperen er på vei videre
        if iGang, let start = lop?.tilstand.start, tid >= start {
            if feil >= 0 && feil <= p.loype.regler.grov { sist = tid }
            raa.append((tid, lat, lon))
            if raa.count > 120 { raa.removeFirst(60) }
            let hendt = lop?.maaling(m) ?? []
            for n in lop?.nye ?? [] {
                guard let r = raa.last(where: { $0.tid == n.tid }) else { continue }
                gikk(n, r.lat, r.lon)
            }
            for h in hendt { skjedde(h) }
        } else if vei != nil, feil >= 0, feil <= p.loype.regler.grov { // løpet er slutt, men løperen skal hjem
            gikk(m, lat, lon)
        }
        endret()
    }

    private func gikk(_ m: Maaling, _ lat: Double, _ lon: Double) {
        let hull = spor.last.map { m.tid - $0.punkt.tid > Int64((pakke?.loype.regler.hull ?? 12) * 1000) } ?? false
        let q = Sporpunkt(x: m.x, y: m.y, tid: m.tid, hull: hull)
        spor.append(Gaatt(punkt: q, lat: lat, lon: lon, feil: m.feil))
        if iGang { lengde.legg(q) }
        guard vei != nil else { return }
        vei?.gikk(q, feil: m.feil)
        guard let v = vei else { return }
        if v.erFramme {
            vei = nil
            varsle(.framme)
            gaa(.framme, 10_000)
        } else if v.feilVei != saFeilVei {
            saFeilVei = v.feilVei
            if saFeilVei { varsle(.feilVei) }
        }
    }

    /// Posisjonen når den er ny nok og god nok til at en post kan tas.
    public var fersk: Maaling? {
        guard let s = sted, let r = pakke?.loype.regler, s.feil >= 0, s.feil <= r.grov, verden.naa - s.tid <= Int64(r.hull * 1000) else { return nil }
        return s
    }

    /// Kalles hvert sekund, og når løperen ser på klokka igjen.
    public func tikk() {
        let t = verden.naa
        if skjerm == .tall {
            if t >= tallUt { return stopp("Tallet gjelder ikke lenger.", .tall) }
            if t - spurt >= Klokke.spoerHvert && (!venterSvar || t - spurt > 30_000) { seEtter() }
        }
        if til != 0 && t >= til { videre() }
        if iGang {
            if [.valg, .bekreft, .hvilken, .hvorTil].contains(skjerm) && t - fra > Klokke.liste { videre() }
            let uten = fersk == nil && t - gpsFra > 15_000 // rett etter start og omstart må GPS-en få litt tid
            if uten && !gpsBorte && t - borteTid > 60_000 { borteTid = t; varsle(.borte) } // under trær kommer og går den
            if !uten && gpsBorte { stille() }
            kanskjeIgjen()
            gpsBorte = uten
            if t - lagretTid > 10_000 { lagreLopet() }
        } else if [.resultat, .lagre, .ikkeLagret].contains(skjerm) && t - fra > 15 * 60_000 {
            verden.stoppOkt() // glemt på armen
        }
        endret()
    }

    // ---------- løpet ----------
    public var iGang: Bool { return lop?.iGang ?? false }
    public var naa: Int64 { return verden.naa }
    public var tid: Int64 { return max(0, (lop?.tilstand.slutt ?? verden.naa) - (lop?.tilstand.start ?? verden.naa)) }
    public var plukk: Bool { return !(pakke?.rekke ?? true) }

    public func begynn() {
        guard let p = pakke, fersk != nil else { return }
        var l = Postlop(p.loype)
        l.begynn(verden.naa)
        lop = l
        spor = []
        lengde = Lengde()
        ulagret = 0
        vei = nil
        fikkVei = false
        gpsBorte = false
        borteTid = 0
        nylig = []
        gpsFra = verden.naa
        sist = verden.naa
        lagres = false
        iTrening = false
        lager.lop = nil // sletter også det gamle sporet
        verden.startOkt(turId, l.tilstand.start ?? verden.naa, videre: false)
        lagreLopet()
        varsle(.start)
        visning = visninger[0]
        gaa(.lop)
    }

    /// Sidene hjulet kan bytte mellom. Den første er alltid kartet.
    public var visninger: [Bildevalg] {
        let av = Set(lager.avslaatt)
        return Bildevalg.allCases.filter { v in
            switch v {
            case .strekket: return !plukk
            case .posten: return !plukk && !(pakke?.bilder.isEmpty ?? true) && !av.contains(v)
            case .hele: return plukk || !av.contains(v)
            default: return !av.contains(v)
            }
        }
    }

    // ---------- hvilke sider som er med ----------
    public func sider() {
        fraKlar = skjerm == .klar
        gaa(.sider)
    }

    public func erMed(_ v: Bildevalg) -> Bool { return !lager.avslaatt.contains(v) }

    public func setMed(_ v: Bildevalg, _ med: Bool) {
        lager.avslaatt = lager.avslaatt.filter { $0 != v } + (med ? [] : [v])
        endret()
    }

    /// Vis pulsen på siden «Lengde». Klokka spør om lov første gang.
    public var puls: Bool {
        get { return lager.puls }
        set {
            lager.puls = newValue
            if newValue { Task { await verden.spoerPuls() } }
            endret()
        }
    }

    public var pulsNaa: Int? { return puls && iGang ? verden.puls : nil }

    // ---------- tidene ----------
    private var lengde = Lengde()

    public var tider: Tider? {
        guard let p = pakke, let l = lop else { return nil }
        return Tider(p, l, lengde, rader, l.tilstand.slutt ?? verden.naa)
    }

    public func bla(til v: Bildevalg) {
        guard skjerm == .lop, visninger.contains(v), v != visning else { return }
        visning = v
        endret()
    }

    public func aapneValg() {
        guard skjerm == .lop else { return }
        stille()
        gaa(.valg)
    }

    /// Tilbake til kartet, eller til veien tilbake når løperen følger den.
    public func videre() {
        if til == 0 || verden.naa < til { stille() } // løperen trykket. Går skjermen bort av seg selv, fortsetter varselet
        if vei != nil { return gaa(.tilbake) }
        gaa(lop == nil ? .meny : (iGang ? .lop : .resultat))
    }

    private func skjedde(_ h: Hendelse) {
        guard h.hva != .hull, let l = lop else { return }
        post = h.i
        if h.hva == .annen {
            varsle(.feil)
            return gaa(.feilpost, 8000)
        }
        let foer = l.tilstand.tatt.filter { $0.key != h.i && $0.value.hvordan != .hoppet }.map { $0.value.tid }.max() ?? 0
        strekktid = h.tid - max(foer, l.tilstand.start ?? 0)
        if h.hva == .maal { return ferdig() }
        if veiTil != .start { vei = nil } // løperen har funnet fram igjen
        lengde.post()
        lagreLopet()
        varsle(.post)
        visning = visninger[0]
        gaa(.tatt, 5000)
    }

    /// I mål, eller avsluttet. Økten går til løperen har valgt om turen skal lagres, så klokka kan vise veien tilbake også nå.
    private func ferdig() {
        vei = nil
        lagreLopet()
        varsle(.maal)
        gaa(.resultat)
    }

    // ---------- valgene under løpet ----------
    public var valgene: [Valg] {
        var ut: [Valg] = []
        if pakke?.kanSeKart ?? false { ut.append(.seKart) }
        ut += [.tilbake, .ved]
        if pakke?.kanSeSeg ?? false { ut.append(.her) }
        if let n = lop?.neste, pakke?.steder[n].slag == .post { ut.append(.hopp) }
        return ut + [.avslutt]
    }

    /// Det løperen må få vite når den som laget løypa, har slått av hjelpen.
    public var slaattAv: String? {
        guard let p = pakke, !p.kanSeKart || !p.kanSeSeg else { return nil }
        return (p.kanSeKart ? "«Her er jeg»" : (p.kanSeSeg ? "«Se på kartet»" : "«Se på kartet» og «Her er jeg»")) + " er slått av i denne løypa. «Vis veien tilbake» virker alltid."
    }

    public func navn(_ v: Valg) -> String {
        switch v {
        case .seKart: return "Se på kartet"
        case .tilbake: return "Vis veien tilbake"
        case .ved: return lop?.neste.map { pakke?.steder[$0].slag == .maal ? "Jeg er i mål" : "Jeg er ved posten" } ?? "Jeg er ved en post"
        case .her: return "Her er jeg"
        case .hopp: return "Hopp over posten"
        case .avslutt: return "Avslutt"
        }
    }

    public func velg(_ v: Valg) {
        guard skjerm == .valg, let l = lop, let p = pakke else { return }
        switch v {
        case .seKart: seKart()
        case .tilbake: tilbake()
        case .ved: vedPost(l, p)
        case .her: if p.kanSeSeg { spoerOm("Vise hvor du er?", "Resultatet viser at du så det.", .her) }
        case .hopp: if let n = l.neste { spoerOm("Hoppe over \(postnavn(n))?", "Resultatet viser at du mangler posten.", .hopp(n)) }
        case .avslutt: spoerOm("Avslutte løpet?", "Du har tatt \(tatte) av \(Klokke.poster(p.antallPoster)).", .slutt, Klokke.sperre)
        }
    }

    private func spoerOm(_ tittel: String, _ tekst: String, _ ja: Sporsmaal.Ja, _ sperre: Int64 = 0) {
        sporsmaal = Sporsmaal(tittel: tittel, tekst: tekst, ja: ja, sperre: sperre)
        gaa(.bekreft)
    }

    /// I postplukk vet ikke klokka hvilken post løperen mener. Står det bare én i nærheten, er det den.
    private func vedPost(_ l: Postlop, _ p: Pakke) {
        if let n = l.neste { return vedPost(n) }
        if let s = fersk {
            let naer = l.igjen.sorted { meter(s, p.steder[$0]) < meter(s, p.steder[$1]) }
            if let a = naer.first, l.tviler(a, s) == .nei, naer.count == 1 || meter(s, p.steder[naer[1]]) > meter(s, p.steder[a]) + 1.6 * s.feil { return vedPost(a) }
        }
        gaa(.hvilken)
    }

    /// Postene som er igjen, sortert etter tallet på dem.
    public var hvilke: [Int] { return (lop?.igjen ?? []).sorted { (pakke?.steder[$0].kode ?? 0) < (pakke?.steder[$1].kode ?? 0) } }

    public func vedPost(_ i: Int) {
        guard let l = lop, let p = pakke else { return }
        let tvil = l.tviler(i, fersk)
        spoerOm(p.steder[i].slag == .maal ? "Er du i mål?" : "Er du ved \(postnavn(i))?",
                (tvil == .uten ? "Klokka vet ikke hvor du er nå. " : (tvil == .langt ? "Klokka tror du er et annet sted. " : "")) + "Resultatet viser at du brukte knappen.", .knapp(i))
    }

    public func ja() {
        guard skjerm == .bekreft, let q = sporsmaal, verden.naa - fra >= q.sperre else { return }
        sporsmaal = nil
        switch q.ja {
        case .knapp(let i):
            if let h = lop?.knapp(i, verden.naa, fersk) { skjedde(h) } else { videre() } // GPS-en kan ha tatt den like før
        case .her:
            lop?.hjelp(verden.naa)
            lagreLopet()
            visMeg()
        case .hopp(let i):
            lop?.hoppOver(i, verden.naa)
            lagreLopet()
            visning = visninger[0]
            videre()
        case .slutt:
            lop?.avslutt(verden.naa)
            ferdig()
        case .slett:
            verden.kastOkt()
            lager.lop = nil
            meny()
        }
    }

    public func nei() {
        sporsmaal = nil
        if iGang { videre() } else { gaa(lagreskjerm) }
    }

    // ---------- når løperen lurer på hvor hun er ----------
    private func seKart() {
        guard let p = pakke, p.kanSeKart else { return }
        var v = utsnitt ?? Visning.strekkEllerHele(p, nesteEllerSist, bredde, hoyde)
        v = Visning.zoom(p, v, v.skala)
        gaa(.kart)
        fri = v
        endret()
    }

    /// Kan løperen zoome og flytte på det som vises nå?
    public var kanFlytte: Bool { return (skjerm == .kart || skjerm == .her && utsnitt != nil) && (pakke?.kanSeKart ?? false) }

    public func zoom(til skala: Double) {
        guard kanFlytte, let p = pakke, let v = utsnitt else { return }
        fri = Visning.zoom(p, v, skala)
        if til != 0 { til = verden.naa + 15_000 }
        endret()
    }

    /// Fingeren har flyttet kartet, i ekte skjermpunkter.
    public func flytt(_ dx: Double, _ dy: Double) {
        guard kanFlytte, let p = pakke, let v = utsnitt else { return }
        fri = Visning.flytt(p, v, dx, dy)
        if til != 0 { til = verden.naa + 15_000 }
        endret()
    }

    /// Kartet med løperen på. Nær løypa ser hun det fine kartet rundt seg. Ellers, og i postplukk, ser hun hele løypa med seg selv på.
    private func visMeg() {
        gaa(.her, 15_000)
        guard let p = pakke, let s = fersk else { return }
        let bort = p.bort(s)
        herErHele = plukk || bort > 75
        let v = herErHele ? Visning.hele(p, bredde, hoyde) : Visning.rundt(p, Visning.strekk(p, nesteEllerSist, bredde, hoyde), s.x, s.y)
        let q = v.punkt(s)
        herUte = q.x < 0 || q.y < 0 || q.x > bredde || q.y > hoyde
        fri = v
        endret()
    }

    /// Det løperen kan følge sporet sitt tilbake til, det korteste først.
    private func finnTilbakevalg() -> [Tilbakevalg] {
        guard let l = lop, let p = pakke, spor.count > 1 else { return [] }
        let punkter = spor.map { $0.punkt }
        var fraStart = [0.0]
        for i in 1..<punkter.count { fraStart.append(fraStart[i - 1] + meter(punkter[i - 1], punkter[i])) }
        var ut: [Tilbakevalg] = []
        func legg(_ m: Maal, _ i: Int) {
            let langt = fraStart[punkter.count - 1] - fraStart[i]
            if langt > 2 * Veien.framme { ut.append(Tilbakevalg(maal: m, plass: i, meter: langt)) }
        }
        let tatt = l.tilstand.tatt.filter { $0.value.hvordan != .hoppet && p.steder[$0.key].slag == .post }.max { $0.value.tid < $1.value.tid }
        if let t = tatt, let i = punkter.lastIndex(where: { $0.tid <= t.value.tid }), t.value.tid - punkter[i].tid <= 15_000 { legg(.post(t.key), i) }
        if p.rekke, iGang { // der løperen sist var i nærheten av strekene på kartet
            var i = punkter.count - 1, bort = p.bort(punkter[i])
            if bort > 60 {
                while i >= 0 && bort > 40 { // er hun 500 meter unna, kan ikke de siste 460 meterne av sporet være i nærheten
                    let forbi = fraStart[i] - (bort - 40)
                    repeat { i -= 1 } while i >= 0 && fraStart[i] > forbi
                    if i >= 0 { bort = p.bort(punkter[i]) }
                }
                if i >= 0 { legg(.loypa, i) }
            }
        }
        legg(.start, 0)
        return ut.sorted { $0.meter < $1.meter }
    }

    /// Kan aldri sperres. Trenger ikke nett.
    public func tilbake() {
        tilbakevalg = finnTilbakevalg()
        gaa(.hvorTil)
    }

    public func folgTilbake(_ v: Tilbakevalg) {
        guard let q = Veien(spor.map { $0.punkt }, til: v.plass) else { return }
        vei = q
        veiTil = v.maal
        heleVeien = false
        saFeilVei = false
        if iGang { fikkVei = true }
        lagreLopet()
        gaa(.tilbake)
    }

    /// «Ferdig» på veien tilbake, og krysset på de andre skjermene.
    public func lukk() {
        stille()
        if skjerm == .tilbake { vei = nil }
        switch skjerm {
        case .varsling where fraKlar, .sider where fraKlar: gaa(.klar)
        case .varsling, .sider: meny()
        case .omAppen, .venter, .tall, .stopp, .faatt, .henter, .sedeg, .lov, .klar: meny()
        case .hvorTil where !iGang, .lagre: gaa(.resultat)
        case .bekreft: nei()
        case .resultat, .lagrer, .lagret, .ikkeLagret, .meny, .lop: break
        default: videre()
        }
    }

    /// Veien i skjermpunkter er alltid sett fra løperen, med det løperen ser mot opp. Vet ikke klokka hvor hun ser, brukes veien hun har gått de siste meterne.
    private func veiutsnitt(_ p: Pakke, _ v: Veien) -> Utsnitt {
        var opp = kompass
        if opp == nil, let s = spor.last(where: { meter($0.punkt, v.her) > 8 }), v.her.tid - s.punkt.tid < 15_000 { opp = atan2(v.her.x - s.punkt.x, -(v.her.y - s.punkt.y)) }
        let skala = Visning.rundtMeg(bredde, hoyde)
        return Utsnitt(x: v.her.x, y: v.her.y, vinkel: opp ?? 0, skala: skala, bilde: Visning.bilde(p, skala, Visning.grovtStrekk), b: bredde, h: hoyde)
    }

    /// Hjulet på «Vis veien tilbake»: nær løperen, eller hele veien med nord opp.
    public func visHeleVeien(_ paa: Bool) {
        guard skjerm == .tilbake, heleVeien != paa else { return }
        heleVeien = paa
        endret()
    }

    /// Der løperen har gått, med minst ti meter mellom stedene. Mer synes ikke på en klokke.
    public var gaatt: [Sporpunkt] {
        return glissent(spor.map { $0.punkt }, max(10, fint))
    }

    /// Veien tilbake slik den tegnes, fra løperen til målet.
    public var veilinje: [Sporpunkt] { return glissent(vei?.linje ?? [], max(5, fint)) }

    /// Meter som er fire skjermpunkter på kartet som vises. Tettere enn det synes ikke.
    private var fint: Double { return 4 / (utsnitt?.skala ?? 1) }

    /// «300 meter», «1,3 km». Rundet opp, for heller litt for langt enn for kort.
    public nonisolated static func rundt(_ m: Double) -> String {
        if m >= 1000 {
            let t = Int((m / 100).rounded(.up))
            return "\(t / 10),\(t % 10)\u{A0}km"
        }
        return m < 100 ? "\(Int((m / 10).rounded(.up)) * 10)\u{A0}meter" : "\(Int((m / 50).rounded(.up)) * 50)\u{A0}meter"
    }

    /// Dit pila peker, i radianer fra rett opp på skjermen med klokka. nil når klokka ikke vet veien, eller ikke vet hvor løperen er.
    public var pil: Double? {
        guard !heleVeien, let v = vei, let u = utsnitt, !v.hullForan, fersk != nil else { return nil }
        let m = v.mot()
        guard meter(v.her, m) > 1 else { return nil }
        return atan2(m.x - v.her.x, -(m.y - v.her.y)) - u.vinkel
    }

    // ---------- det skjermen viser ----------
    /// Det skjermen skal vise av kartet nå, eller nil når den viser noe annet.
    public var utsnitt: Utsnitt? {
        guard let p = pakke, lop != nil else { return nil }
        switch skjerm {
        case .kart, .her: return fri
        case .tilbake: return vei.map { heleVeien ? Visning.heleVeien(p, $0.linje, bredde, hoyde) : veiutsnitt(p, $0) }
        case .lop, .tatt, .feilpost, .videre, .valg:
            switch visning {
            case .hele: return Visning.hele(p, bredde, hoyde)
            case .strekket: return Visning.strekk(p, nesteEllerSist, bredde, hoyde)
            case .posten: return Visning.posten(p, nesteEllerSist, bredde, hoyde)
            default: return nil // sidene med tall
            }
        default: return nil
        }
    }

    /// Ser løperen hele løypa, eller bare strekket hun er på?
    public var serHele: Bool { return plukk || skjerm == .kart || skjerm == .tilbake || (skjerm == .her ? herErHele || kanFlytte : visning == .hele) }

    public var nesteEllerSist: Int { return lop?.neste ?? ((pakke?.steder.count ?? 1) - 1) }

    /// «3 (42)», eller bare koden i postplukk. Mellomrommet deles ikke.
    public func postnavn(_ i: Int) -> String {
        guard let p = pakke else { return "" }
        return p.steder[i].slag == .maal ? "mål" : (p.rekke ? "\(i)\u{A0}(\(p.steder[i].kode))" : "\(p.steder[i].kode)")
    }

    /// Nederst på kartet: den løperen skal til.
    public var nesteTekst: String {
        guard let p = pakke else { return "" }
        guard let n = lop?.neste else { return "\(tatte) av \(p.antallPoster)" }
        return p.steder[n].slag == .maal ? "Til mål" : (p.rekke ? "\(n) · kode \(p.steder[n].kode)" : "\(p.steder[n].kode)")
    }

    /// Er streken til neste post knekt? Det er det samme hele strekket. Ble det borte ved knekken, ville klokka røpe hvor løperen er.
    public var knekker: Bool { return pakke.map { p in lop?.neste.map { p.knekk[$0] != nil } ?? false } ?? false }

    /// Der «Streken knekker» står på kartet, i ekte skjermpunkter. Ikke på kartet løperen flytter selv, for der ser hun knekken.
    public var knekkplass: CGRect? {
        guard knekker, skjerm == .lop, let p = pakke, let u = utsnitt else { return nil }
        return Visning.knekkplass(p, nesteEllerSist, u, hele: serHele)
    }

    /// Beskrivelsen av et sted, med poengene først i postplukk.
    public func beskrivelse(_ i: Int) -> String {
        guard let p = pakke, p.tekst.indices.contains(i) else { return "" }
        guard p.poeng.indices.contains(i), p.poeng[i] > 0 else { return p.tekst[i] }
        return "\(p.poeng[i]) poeng" + (p.tekst[i].isEmpty ? "" : ". \(p.tekst[i])")
    }

    public var veinavn: String {
        switch veiTil {
        case .post(let i): return "post \(postnavn(i))"
        case .loypa: return "løypa"
        case .start: return "start"
        }
    }

    public var tatte: Int {
        guard let p = pakke, let l = lop else { return 0 }
        return l.tilstand.tatt.filter { p.steder[$0.key].slag == .post && $0.value.hvordan != .hoppet }.count
    }

    public nonisolated static func poster(_ n: Int) -> String { return "\(n)\u{A0}" + (n == 1 ? "post" : "poster") }

    /// «4:07», «1:02:33»
    public nonisolated static func klokke(_ ms: Int64) -> String {
        let s = max(0, ms / 1000), t = s / 3600, m = s / 60 % 60
        func to(_ v: Int64) -> String { return v < 10 ? "0\(v)" : "\(v)" }
        return t > 0 ? "\(t):\(to(m)):\(to(s % 60))" : "\(m):\(to(s % 60))"
    }

    /// Tiden siden forrige post, eller siden start.
    public var sidenSist: Int64 {
        guard let l = lop else { return 0 }
        let foer = l.tilstand.tatt.values.filter { $0.hvordan != .hoppet }.map { $0.tid }.max() ?? 0
        return verden.naa - max(foer, l.tilstand.start ?? 0)
    }

    public var rader: [Rad] {
        guard let l = lop, let p = pakke else { return [] }
        let tatt = l.tilstand.tatt
        var alle = p.steder.indices.filter { p.steder[$0].slag == .post || p.steder[$0].slag == .maal && tatt[$0] != nil }
        if plukk { alle.sort { (tatt[$0]?.tid ?? Int64.max, $0) < (tatt[$1]?.tid ?? Int64.max, $1) } }
        var foer = l.tilstand.start ?? 0
        return alle.map { i in
            let navn = p.steder[i].slag == .maal ? "Mål" : (p.rekke ? "\(i)" : "\(p.steder[i].kode)")
            guard let t = tatt[i], t.hvordan != .hoppet else { return Rad(i: i, navn: navn, tid: tatt[i] == nil ? "mangler" : "hoppet over", tatt: false) }
            let ms = t.tid - foer
            foer = t.tid
            return Rad(i: i, navn: navn, tid: Klokke.klokke(ms) + (t.hvordan == .knapp ? " *" : ""), tatt: true)
        }
    }

    public var iMaal: Bool { return pakke.map { p in lop?.tilstand.tatt.contains { p.steder[$0.key].slag == .maal } ?? false } ?? false }

    /// Det resultatet må si om hjelp løperen fikk.
    public var merknader: [String] {
        guard let l = lop else { return [] }
        return (l.tilstand.tatt.values.contains { $0.hvordan == .knapp } ? ["* med knappen"] : []) + (l.tilstand.hjelp.isEmpty ? [] : ["Du så hvor du var"]) + (fikkVei ? ["Du fikk vist veien"] : [])
    }

    // ---------- etterpå ----------
    public func ferdigLest() {
        stille()
        gaa(lagreskjerm)
    }

    /// Har løperen prøvd igjen to ganger uten hell, er det Helse på klokka som har stoppet. Da hjelper det bare å slå klokka av og på.
    public var slaaAvOgPaa: Bool { return !ikkeLov && ganger >= 3 }

    private var lagreskjerm: Skjerm { return iTrening ? .lagret : (lagres ? .ikkeLagret : .lagre) }

    /// Merket turen får i Helse. Det er på fra start, for klokka kan lagre en økt selv når den avsluttes.
    public var turId: String { return "\(pakke?.id ?? "")-\(lop?.tilstand.start ?? 0)" }

    private var tur: Tur? {
        guard let l = lop, let start = l.tilstand.start, let slutt = l.tilstand.slutt else { return nil }
        let tatt = l.tilstand.tatt.values.filter { $0.hvordan != .hoppet }.map { $0.tid }.sorted()
        return Tur(id: turId, start: start, slutt: max(slutt, start + 1000), poster: tatt, spor: spor.filter { $0.punkt.tid <= slutt })
    }

    /// Løperen sier ja til Trening, eller prøver igjen. Turen ligger på klokka til vi vet at den er i Trening, eller løperen hopper over.
    /// Helse kan svare sent eller aldri. Derfor skrives den aldri på nytt mens et svar kan komme, og før et nytt forsøk ser vi etter om den alt ligger der.
    public func lagreTuren() {
        guard let t = tur else { return }
        if iTrening { return gaa(.lagret) }
        let foer = lagres
        ganger = foer ? ganger + 1 : 1
        lagres = true
        ikkeLov = false
        lagreLopet()
        gaa(.lagrer)
        forsoek += 1
        let nr = forsoek
        Task {
            await verden.vent(Klokke.lagrefrist)
            if nr == forsoek, skjerm == .lagrer { gaa(.ikkeLagret) }
        }
        if skriver == t.id { return }
        skriver = t.id
        Task {
            var svar = await skriv(t, foer)
            if svar == .feil, tur?.id == t.id { // klokka prøver selv én gang til før den spør løperen
                await verden.vent(3000)
                if tur?.id == t.id { svar = await skriv(t, true) }
            }
            if skriver == t.id { skriver = nil }
            guard tur?.id == t.id, !iTrening else { return } // løperen har hoppet over den
            if svar == .lagret {
                iTrening = true
                lager.lop = nil
                sporsmaal = nil
                if [.lagrer, .ikkeLagret, .bekreft].contains(skjerm) { gaa(.lagret) }
            } else {
                ikkeLov = svar == .ikkeLov
                if skjerm == .lagrer { gaa(.ikkeLagret) } else { endret() }
            }
        }
    }

    private func skriv(_ t: Tur, _ proevdFoer: Bool) async -> Lagresvar {
        if proevdFoer {
            guard let fins = await verden.finnes(t.id) else { return .feil } // uten svar skriver vi ikke, for da kan det bli to
            if fins { return .lagret }
        }
        return await verden.skriv(t)
    }

    public func ikkeLagre() { spoerOm("Slette turen?", "Tidene kan ikke hentes tilbake.", .slett, Klokke.sperre) }

    public func proevIgjen() {
        switch igjen {
        case .tall: hentTall()
        case .meny: meny()
        }
    }

    #if DEBUG
    /// Bare i prøveutgaven: legger inn en løype uten å hente den.
    public func provLeggInn(_ json: Data, _ alt: Data, plukk: Bool, laast: Bool, verst: Bool = false) -> Bool {
        guard var d = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { return false }
        if plukk { d["rekke"] = 0; d["km"] = nil }
        if laast { d["se"] = 0 }
        if verst { d = Pakke.verst(d) }
        guard let ny = try? JSONSerialization.data(withJSONObject: d), let p = try? Pakke(json: ny), lager.legg(ny, p, ""), lager.leggKart(p.id, alt) else { return false }
        apne(p.id)
        return true
    }
    #endif

    // ---------- når appen stopper midt i ----------
    /// Kalles også når appen legges bort.
    public func lagreLopet() {
        guard let l = lop, let p = pakke, !iTrening else { return }
        lagretTid = verden.naa
        lager.leggSpor(Array(spor[ulagret...]))
        ulagret = spor.count
        lager.lop = LagretLop(id: p.id, sist: sist, tilstand: l.tilstand, visning: visning.rawValue, vei: fikkVei, lagres: lagres)
    }

    private func fortsett() -> Bool {
        guard let g = lager.lop else { return false }
        guard let d = lager.loype(g.id), let p = try? Pakke(json: d), let start = g.tilstand.start else {
            lager.lop = nil
            return false
        }
        bruk(p, d, loyper.first { $0.id == g.id }?.billett ?? "")
        var l = Postlop(p.loype, fra: g.tilstand)
        spor = lager.spor
        ulagret = spor.count
        lengde = Lengde()
        let sistePost = g.tilstand.tatt.values.filter { $0.hvordan != .hoppet }.map { $0.tid }.max() ?? 0
        for (i, q) in spor.enumerated() {
            lengde.legg(q.punkt)
            if q.punkt.tid <= sistePost && (i + 1 == spor.count || spor[i + 1].punkt.tid > sistePost) { lengde.post() }
        }
        sist = g.sist
        fikkVei = g.vei
        let naa = verden.naa
        if l.iGang && (naa < g.sist - 60_000 || naa - start > 6 * 3_600_000) { l.avslutt(g.sist) } // klokka er stilt, eller løpet er glemt
        lop = l
        visning = visninger.first { $0.rawValue == g.visning } ?? visninger[0]
        guard l.iGang else {
            lagres = g.lagres ?? false
            lagreLopet()
            if lagres { lagreTuren() } else { gaa(.resultat) } // appen stoppet før Helse svarte
            return true
        }
        gpsFra = naa
        verden.startOkt(turId, start, videre: true)
        hentKart()
        varsle(.start)
        gaa(.videre, 5000)
        return true
    }
}

extension Visning {
    static func strekkEllerHele(_ p: Pakke, _ i: Int, _ b: Double, _ h: Double) -> Utsnitt {
        return p.rekke ? strekk(p, i, b, h) : hele(p, b, h)
    }

    /// På veien tilbake ser løperen omtrent 90 meter til hver side.
    static func rundtMeg(_ b: Double, _ h: Double) -> Double {
        return b / 180
    }
}

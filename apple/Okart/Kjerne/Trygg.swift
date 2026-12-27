import Foundation

/// Hvor hardt GPS-en skal lete. spar er når barnet står stille.
enum Leting: String { case av, spar, full }

/// Det Trygg trening trenger fra telefonen.
protocol TryggVerden: AnyObject {
    /// nil når telefonen får vite hvor den er, ellers «posisjon-nei», «posisjon-av» eller «varsler-nei».
    func stengt() -> String?
    /// Batteriet i prosent.
    func batteri() -> Int?
    /// Begynner å følge med, også med telefonen låst. Usann når telefonen ikke gir lov.
    func folg() -> Bool
    /// Treningen er slutt, og alt er slettet.
    func slipp(_ grunn: String)
    /// Usann når telefonen ikke gir lov.
    func leting(_ hva: Leting) -> Bool
    /// Sender teksten til tjeneren uten å vente. Svaret skal til Trygg.svar med det samme nummeret.
    func send(_ nr: Int64, _ sti: String, _ billett: String?, _ tekst: String)
    /// Sier fra om et rop, én gang for hver: «sendt» når tjeneren har det, «ikke» når det ikke kom fram, og «kommer» når en trener er på vei.
    func siFra(_ navn: String)
    /// Noe barnet skal se, er endret.
    func endret()
}

/// Telefonen til et barn på Trygg trening: blir med på en kode, sender hvor den er, og tar vare på det som ikke kom fram.
/// Ingenting fra Apple. Alt må kalles fra samme kø, og tikk() hvert sekund. Avtalen står i felles/trygg/les-meg.md, og oppførselen er den samme som i Trygg.kt på Android.
///
/// Det viktigste: ingenting er sendt før tjeneren har svart.
final class Trygg {
    static let VENT_SVAR: Int64 = 8_000 // ms vi venter på et svar
    static let IGJEN: Int64 = 5_000 // ms til neste forsøk
    static let KONTAKT: Int64 = 60_000 // ms uten svar før skjermen sier fra
    static let NYTT: Int64 = 90_000 // så gammelt kan det siste stedet hos tjeneren være når det står at treneren ser barnet
    static let BORTE: Int64 = 30_000 // ms uten en måling
    static let GROV = 25 // meter
    static let STILLE: Int64 = 60_000
    static let RO = 15.0 // meter
    static let TETTEST: Int64 = 5_000 // ms mellom to steder
    static let FORT: Int64 = 10 // sekunder mellom meldingene når barnet trenger hjelp
    static let MANGE = 120 // steder i en melding
    static let LET_IGJEN: Int64 = 10_000
    static let KO_VARER: Int64 = 2 * 3_600_000
    static let HVIL_VARER: Int64 = 11 * 60_000 // tjeneren slutter etter ti minutter. Det siste er til å få svaret
    static let GLEMT: Int64 = 24 * 3_600_000 // uten et eneste svar. En trening varer aldri lenger, og da er billetten død
    static let SLUTT_SYNES: Int64 = 10 * 60_000
    static let GRUNNER = ["ferdig", "nei", "fjernet", "gammel"]

    /// Det som skal tåle at appen stoppes.
    private struct Okt {
        let billett: String
        var svar: Json
        var n: Int64 = 0
        var h: Int64 = 0 // når barnet holdt inne hjelpeknappen, eller 0
        var kvittert = false // tjeneren har svart med det samme tallet
        var sagtIkke = false // barnet har fått vite at ropet ikke kom fram
        var sistSvar: Int64 = 0
        var hvilFra: Int64 = 0
        var hva: String { svar.ordet("hva") ?? "" }
    }

    private struct Underveis { let nr: Int64, fra: Int64, m: Melding? }

    private let lager: Trygglager
    private let klokke: Tryggklokke
    private unowned let verden: TryggVerden

    private var okt: Okt?
    private var ko: [Int64: Melding] = [:]
    private var slutt: Json?
    private var sluttTelefon: String? // bare i minnet, og borte med resten etter ti minutter

    // Kallet som er på vei
    private var underveis: Underveis?
    private var nummer: Int64 = 0
    private var blir: ((String?) -> Void)?
    private var feilet = false
    private var sistForsok: Int64 = 0
    private var nyesteForst = true

    // Stedene
    private var punkter: [Tryggsted] = []
    private var siste: Tryggsted?
    private var anker: Tryggsted?
    private var sistLagt: Int64 = 0
    private var sistSted: Int64 = 0 // det nyeste stedet tjeneren har
    private var leter = Leting.av
    private var letForsok: Int64 = 0

    private var sistLaget: Int64 = 0
    private var haster = false
    private var vist = ""

    /// Posisjonen er slått av, eller appen får ikke bruke den.
    var nektet = false

    init(_ lager: Trygglager, _ klokke: Tryggklokke, _ verden: TryggVerden) {
        (self.lager, self.klokke, self.verden) = (lager, klokke, verden)
        if let o = lager.okt() {
            do {
                let billett = try o.hentTekst("billett"), svar = try o.hent("svar")
                guard Trygg.riktig(svar), svar.ordet("hva") != "slutt", case .bool(let kvittert) = try o.hent("kvittert") else { throw UgyldigJson() }
                try klokke.les(try o.hent("klokke"))
                okt = Okt(billett: billett, svar: svar, n: try o.hentHeltall("n"), h: try o.hentHeltall("h"), kvittert: kvittert, sagtIkke: o.erSann("sagtIkke"), sistSvar: try o.hentHeltall("sistSvar"), hvilFra: try o.hentHeltall("hvilFra"))
                ko = lager.koen()
            } catch {
                okt = nil
                lager.slettAlt(nil) // ødelagt. Da må koden skrives på nytt
            }
        }
        slutt = lager.slutt()
    }

    /// Går det en trening på telefonen?
    var gaar: Bool { okt != nil }

    /// Må tikk() kalles?
    var iGang: Bool { okt != nil || blir != nil }

    private var hva: String { okt?.hva ?? (slutt != nil ? "slutt" : "kode") }

    // ---------- det barnet gjør ----------
    /// Blir med på en trening. svar får nil når det gikk, ellers et av ordene i felles/trygg/bro.json.
    func bli(_ kode: String, _ svar: @escaping (String?) -> Void) {
        guard kode.utf8.count == 6, kode.utf8.allSatisfy({ (0x30...0x39).contains($0) }) else { return svar("ugyldig") }
        if iGang { return svar("i-gang") }
        if let nei = verden.stengt() { return svar(nei) }
        klokke.nullstill()
        blir = svar
        kall("ny", nil, Json.objekt([.init(navn: "kode", verdi: .tekst(kode))]).utskrift, nil)
    }

    private func blittMed(_ status: Int?, _ d: Json?) {
        guard let ferdig = blir else { return }
        blir = nil
        guard status == 200, let billett = d?.ordet("billett"), Trygg.erBillett(billett), let s = d?["svar"], Trygg.riktig(s) else {
            return ferdig(status.flatMap { [404: "kode", 429: "mange", 503: "stengt"][$0] } ?? "nett")
        }
        glemStedene()
        ko = [:]
        lager.slettAlt(nil)
        slutt = nil
        sluttTelefon = nil
        feilet = false
        sistLaget = klokke.naa()
        okt = Okt(billett: billett, svar: s)
        if !lagre() {
            okt = nil
            lager.slettAlt(nil)
            return ferdig("fullt")
        }
        if !verden.folg() {
            okt = nil
            lager.slettAlt(nil)
            return ferdig("posisjon-nei")
        }
        taSvar(s)
        ferdig(nil)
        meld()
    }

    /// Barnet har holdt inne hjelpeknappen.
    func hjelp() throws {
        guard let o = okt else { throw Nei(feil: "finnes-ikke") }
        guard o.hva == "send" else { throw Nei(feil: "ugyldig") }
        if o.h != 0 { return }
        okt?.h = klokke.naa()
        okt?.kvittert = false
        okt?.sagtIkke = false
        feilet = false
        haster = true
        lagre()
        if let m = underveis?.m, m.h == 0 { underveis = nil } // den som er på vei, blir liggende i køen. Hjelpen skal ikke vente på den
        tikk()
    }

    /// Barnet har sett at treningen er slutt.
    func lukk() {
        if okt != nil { return }
        slutt = nil
        sluttTelefon = nil
        lager.slettAlt(nil)
    }

    // ---------- hvor telefonen er ----------
    /// Et sted fra GPS-en, med tiden fra klokka her. Tas bare vare på mens treneren har koblet telefonen til barnet, og høyst hvert femte sekund.
    func sted(_ p: Tryggsted) {
        guard let o = okt else { return }
        siste = p
        nektet = false
        guard o.hva == "send" else { return }
        if (anker?.meter(p) ?? .infinity) > Trygg.RO { anker = p }
        if p.tid - sistLagt < Trygg.TETTEST { return }
        if sistLagt == 0 { haster = true } // det første stedet skal fram med en gang
        sistLagt = p.tid
        punkter.append(p)
    }

    private func glemStedene() {
        punkter = []
        siste = nil
        anker = nil
        sistLagt = 0
        sistSted = 0
    }

    private var stille: Bool {
        guard let s = siste, let a = anker else { return false }
        return s.tid - a.tid > Trygg.STILLE
    }

    private func gps(_ naa: Int64) -> String {
        if nektet { return "av" }
        guard let s = siste, naa - s.tid <= Trygg.BORTE else { return "borte" }
        return s.feil > Trygg.GROV ? "grov" : "god"
    }

    private func velgLeting(_ naa: Int64) {
        let skal: Leting
        if let o = okt, o.hva != "hvil" { skal = o.hva == "send" && o.h == 0 && stille && gps(naa) == "god" && sekunder(o, "om") > Trygg.FORT ? .spar : .full } else { skal = .av }
        let igjen = naa - letForsok >= Trygg.LET_IGJEN
        if skal == leter ? (!nektet || !igjen) : (nektet && skal != .av && !igjen) { return } // et nei fra telefonen prøves igjen, men ikke hvert sekund
        letForsok = naa
        if verden.leting(skal) { leter = skal } else { nektet = true }
    }

    // ---------- sendingen ----------
    func tikk() {
        let naa = klokke.naa()
        if let u = underveis, naa - u.fra >= Trygg.VENT_SVAR { svar(u.nr, nil, nil) }
        rydd()
        if let o = okt {
            let vanlig = sekunder(o, stille ? "stille" : "om"), hver = (o.h != 0 ? min(vanlig, Trygg.FORT) : vanlig) * 1000
            let ny = haster || naa - sistLaget >= hver
            if underveis == nil {
                if ny { nyMelding(naa) }
                if ny || !feilet || naa - sistForsok >= Trygg.IGJEN { tom() }
            }
        }
        velgLeting(naa)
        meld()
    }

    private func nyMelding(_ naa: Int64) {
        guard let o = okt else { return }
        haster = false
        sistLaget = naa
        nyesteForst = true
        if o.hva != "send" { fjern { _ in true } } // mens den venter, er det bare den siste som betyr noe
        var nye: [Melding] = []
        repeat {
            let p = Array(punkter.prefix(Trygg.MANGE))
            nye.append(Melding(n: nesteNummer(), laget: naa, p: p, b: verden.batteri(), g: gps(naa), h: o.h))
            punkter.removeFirst(p.count)
        } while !punkter.isEmpty
        lagre() // nummeret må være lagret før det brukes, så det aldri brukes to ganger
        nye.forEach(legg)
    }

    private func nesteNummer() -> Int64 {
        okt?.n += 1
        return okt?.n ?? 0
    }

    private func legg(_ m: Melding) {
        ko[m.n] = m
        try? lager.legg(m) // er telefonen full, ligger den fortsatt i minnet
    }

    private func fjern(_ hvilke: (Melding) -> Bool) {
        for m in ko.values where hvilke(m) {
            ko[m.n] = nil
            lager.fjern(m.n)
        }
    }

    /// Den nyeste først, så treneren med en gang ser hvor barnet er. Så resten fra den eldste, én i sekundet, så tjeneren aldri sier at det blir for mange.
    private func tom() {
        guard let o = okt, let n = nyesteForst ? ko.keys.max() : ko.keys.min(), let m = ko[n] else { return }
        nyesteForst = false
        sistForsok = klokke.naa()
        kall("send", o.billett, m.sendes(sistForsok, ko.count - 1), m)
    }

    private func kall(_ sti: String, _ billett: String?, _ tekst: String, _ m: Melding?) {
        nummer += 1
        underveis = Underveis(nr: nummer, fra: klokke.naa(), m: m)
        verden.send(nummer, sti, billett, tekst)
    }

    /// Svaret fra tjeneren. status er nil når det ikke kom noe. Et svar vi har sluttet å vente på, teller ikke.
    func svar(_ nr: Int64, _ status: Int?, _ tekst: String?) {
        guard let u = underveis, u.nr == nr else { return }
        underveis = nil
        let d = tekst.flatMap { Json($0) }
        if let m = u.m { sendt(m, status, d) } else { blittMed(status, d) }
        velgLeting(klokke.naa())
        meld()
    }

    private func sendt(_ m: Melding, _ status: Int?, _ d: Json?) {
        guard okt != nil else { return }
        if status == 200, let d, Trygg.riktig(d), d["fikk"]?.somHeltall == m.n {
            fjern { $0.n == m.n }
            feilet = false
            if d.ordet("hva") == "send", let p = m.p.last { sistSted = max(sistSted, p.tid) }
            taSvar(d)
        } else if status == 401 {
            avslutt("gammel")
        } else if status == 413, m.p.count > 1 {
            let halv = (m.p.count + 1) / 2
            let deler = [m.p.prefix(halv), m.p.dropFirst(halv)].map { Melding(n: nesteNummer(), laget: m.laget, p: Array($0), b: m.b, g: m.g, h: m.h) }
            lagre()
            deler.forEach(legg)
            fjern { $0.n == m.n }
            nyesteForst = true
        } else {
            if status == 400 || status == 413 { fjern { $0.n == m.n } } else { nyesteForst = true } // en som ikke kan leses, blir ikke bedre av å sendes igjen
            feilet = true // sistForsok er da vi begynte, så et kall som hang i åtte sekunder, prøves igjen med en gang
        }
    }

    /// Er det et svar fra tjeneren vår, og ikke fra et hotellnett?
    private static func riktig(_ d: Json) -> Bool {
        switch d.ordet("hva") {
        case "slutt": return true
        case "vent", "send", "hvil": return d["hjelp"] != nil && (d["om"]?.somHeltall ?? 0) > 0 && (d["stille"]?.somHeltall ?? 0) > 0
        default: return false
        }
    }

    private static func erBillett(_ b: String) -> Bool { b.range(of: "\\Ab[0-9a-z-]{20,120}\\z", options: .regularExpression) != nil }

    private func taSvar(_ d: Json) {
        guard var o = okt else { return }
        let naa = klokke.naa(), hva = d.ordet("hva") ?? ""
        if hva == "slutt" { return avslutt(d.ordet("grunn") ?? "") }
        if o.h != 0 {
            if let hjelp = d.valgfri("hjelp") {
                if hjelp["id"]?.somHeltall == o.h {
                    if !o.kvittert { verden.siFra("sendt") }
                    o.kvittert = true
                    if Trygg.sett(d), !Trygg.sett(o.svar) { verden.siFra("kommer") }
                }
            } else if o.kvittert { // treneren er ferdig med hjelpen
                o.h = 0
                o.kvittert = false
            }
        }
        if hva != "send" {
            glemStedene()
            fjern { !$0.p.isEmpty }
        }
        o.hvilFra = hva != "hvil" ? 0 : o.hvilFra != 0 ? o.hvilFra : naa
        o.svar = d.valgfri("telefon") == nil ? d.byttet("telefon", o.svar["telefon"] ?? .null) : d
        o.sistSvar = naa
        okt = o
        lagre()
    }

    private static func sett(_ d: Json) -> Bool { d.valgfri("hjelp")?.valgfri("sett") != nil }

    private func sekunder(_ o: Okt, _ navn: String) -> Int64 { min(120, max(1, o.svar[navn]?.somHeltall ?? 20)) }

    /// Telefonen har fått nett igjen.
    func nettet() {
        sistForsok = 0
        tikk()
    }

    /// Appen er åpnet, eller får bruke posisjonen igjen.
    func vekket() {
        letForsok = 0
        haster = true
        tikk()
    }

    // ---------- når det er slutt ----------
    /// Det som er for gammelt, skal ikke ligge på telefonen, heller ikke når den aldri får nett igjen.
    private func rydd() {
        let naa = klokke.naa()
        if let s = slutt, !(0...Trygg.SLUTT_SYNES).contains(naa - (s["tid"]?.somHeltall ?? 0)) { lukk() }
        guard let o = okt else { return }
        fjern { naa - $0.laget > Trygg.KO_VARER }
        if o.hvilFra != 0, naa - o.hvilFra > Trygg.HVIL_VARER { avslutt("ferdig") } else if o.h == 0, naa - o.sistSvar > Trygg.GLEMT { avslutt("gammel") }
    }

    private func avslutt(_ grunn: String) {
        guard let o = okt else { return }
        let g = Trygg.GRUNNER.contains(grunn) ? grunn : "gammel", s = Json.objekt([.init(navn: "grunn", verdi: .tekst(g)), .init(navn: "tid", verdi: .nr(klokke.naa()))])
        sluttTelefon = ["nei", "fjernet"].contains(g) ? o.svar.ordet("telefon") : nil // da må barnet kunne ringe. Ellers trengs det ikke lenger
        slutt = s
        okt = nil
        ko = [:]
        glemStedene()
        haster = false
        feilet = false
        lager.slettAlt(s)
        velgLeting(klokke.naa())
        verden.slipp(g)
    }

    // ---------- det barnet ser ----------
    /// nil, «sender», «ikke», «sendt» eller «kommer». Er barnet inne, er det ikke noe å hjelpe med, men ropet er ikke glemt hvis treneren trykket feil.
    private func ropet(_ naa: Int64) -> String? {
        guard let o = okt, o.h != 0, o.hva != "hvil" else { return nil }
        if o.kvittert { return Trygg.sett(o.svar) ? "kommer" : "sendt" }
        return feilet || naa - o.h > Trygg.VENT_SVAR ? "ikke" : "sender"
    }

    /// Slik siden og varselet får det. Feltene er forklart i felles/trygg/les-meg.md.
    func tilstand() -> Json { tilstand(medTall: true) }

    private func tilstand(medTall: Bool) -> Json {
        let naa = klokke.naa(), s = okt?.svar
        let ord = { (t: String?) in t.map { Json.tekst($0) } ?? Json.null }
        var kart = false
        if case .bool(let k)? = s?["kart"] { kart = k }
        var ut: [Json.Felt] = [
            .init(navn: "hva", verdi: .tekst(hva)),
            .init(navn: "grunn", verdi: okt == nil ? ord(slutt?.ordet("grunn")) : .null),
            .init(navn: "navn", verdi: ord(s?.ordet("navn"))),
            .init(navn: "barn", verdi: ord(s?.ordet("barn"))),
            .init(navn: "folger", verdi: .nr(s?["folger"]?.somHeltall ?? 0)),
            .init(navn: "ser", verdi: .liste(s?["ser"]?.somListe ?? [])),
            .init(navn: "hjelp", verdi: ord(ropet(naa))),
            .init(navn: "telefon", verdi: ord(s?.ordet("telefon") ?? sluttTelefon)),
            .init(navn: "kart", verdi: .bool(kart)),
            .init(navn: "kontakt", verdi: .bool(okt.map { naa - $0.sistSvar < Trygg.KONTAKT } ?? false)),
            .init(navn: "nytt", verdi: .bool(okt != nil && naa - sistSted < Trygg.NYTT)),
            .init(navn: "gps", verdi: okt == nil ? .null : .tekst(gps(naa))),
            .init(navn: "billett", verdi: ord(okt?.billett)),
        ]
        if medTall { ut += [.init(navn: "svarFor", verdi: okt.map { .nr(naa - $0.sistSvar) } ?? .null), .init(navn: "venter", verdi: .nr(ko.count))] }
        return .objekt(ut)
    }

    private func meld() {
        if let o = okt, !o.sagtIkke, ropet(klokke.naa()) == "ikke" {
            okt?.sagtIkke = true
            lagre()
            verden.siFra("ikke")
        }
        let t = tilstand(medTall: false).utskrift // tallene endrer seg hele tiden
        if t == vist { return }
        vist = t
        verden.endret()
    }

    @discardableResult
    private func lagre() -> Bool {
        guard let o = okt else { return true }
        return (try? lager.skrivOkt(.objekt([
            .init(navn: "billett", verdi: .tekst(o.billett)), .init(navn: "svar", verdi: o.svar), .init(navn: "n", verdi: .nr(o.n)), .init(navn: "h", verdi: .nr(o.h)), .init(navn: "kvittert", verdi: .bool(o.kvittert)), .init(navn: "sagtIkke", verdi: .bool(o.sagtIkke)),
            .init(navn: "sistSvar", verdi: .nr(o.sistSvar)), .init(navn: "hvilFra", verdi: .nr(o.hvilFra)), .init(navn: "klokke", verdi: klokke.lagres),
        ]))) != nil
    }
}

extension Json {
    /// Teksten i feltet, eller nil når det ikke er en tekst.
    func ordet(_ navn: String) -> String? { try? hentTekst(navn) }

    /// Det samme objektet med feltet byttet ut.
    func byttet(_ navn: String, _ verdi: Json) -> Json {
        guard case .objekt(let felt) = self else { return self }
        return .objekt(felt.filter { $0.navn != navn } + [.init(navn: navn, verdi: verdi)])
    }

    func erSann(_ navn: String) -> Bool { self[navn] == .bool(true) }
}

extension Ord {
    /// Tittel og tekst til varselet og skjermen. skjermen: med navnene på foresatte, som ikke skal stå på en låst telefon, og med det som hører til knappene.
    func trygg(_ t: Json, skjermen: Bool = false) -> (tittel: String, tekst: String) {
        let ser = (t["ser"]?.somListe ?? []).compactMap { v -> String? in if case .tekst(let s) = v { return s } else { return nil } }
        let hvem = ser.isEmpty ? nil : !skjermen ? gi("trygg_foresatte") : ser.count == 1 ? ser[0] : ser.dropLast().joined(separator: ", ") + " og " + ser[ser.count - 1]
        let hva = t.ordet("hva") ?? "", kontakt = t.erSann("kontakt"), av = t.ordet("gps") == "av"
        if hva == "slutt" {
            let g = t.ordet("grunn").map { ["nei", "fjernet"].contains($0) ? $0 : "ferdig" } ?? "ferdig"
            return (gi("trygg_\(g)"), gi("trygg_\(g)_tekst"))
        }
        if let hjelp = t.ordet("hjelp") { return (gi("trygg_hjelp_\(hjelp)"), gi(hjelp == "ikke" && skjermen && t.ordet("telefon") != nil ? "trygg_ikke_tekst" : "trygg_bli")) } // «Ring treneren» står bare der knappen er
        if hva == "hvil" { return (gi("trygg_inne"), gi("trygg_inne_tekst")) }
        if hva == "vent" { return (gi("trygg_navn", ["navn": t.ordet("navn") ?? ""]), gi(av ? "trygg_av" : kontakt ? "trygg_navn_tekst" : "trygg_vent_borte")) }
        if !kontakt { return (gi("trygg_borte"), gi("trygg_ser_ikke")) }
        if av { return (gi("trygg_av"), gi("trygg_av_tekst")) }
        if !t.erSann("nytt") { return (gi("trygg_leter"), gi("trygg_ser_ikke")) }
        if (t["folger"]?.somHeltall ?? 0) > 0 { return (gi("trygg_ser"), hvem.map { gi("trygg_ser_og", ["hvem": $0]) } ?? gi("trygg_ser_tekst")) }
        return (gi("trygg_sender"), hvem.map { gi("trygg_sender_og", ["hvem": $0]) } ?? gi("trygg_sender_tekst"))
    }
}

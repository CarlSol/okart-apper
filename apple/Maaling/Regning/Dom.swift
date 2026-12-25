import Foundation

// Svaret på målingen: lar telefonen en app følge GPS-en, pipe og riste i en hel time med skjermen av?
// Bare det telefonen selv er skyld i, gir «Nei». Er målingen for dårlig til å svare, står det «Vet ikke ennå», og hva som må gjøres annerledes.

enum Svar: String { case ja = "Ja", nesten = "Nesten", nei = "Nei", vetIkke = "Vet ikke ennå" }

/// Det løperen selv sier om pipene.
enum Lyd: String, CaseIterable { case alle = "Alle", noen = "Bare noen", ingen = "Ingen", vetIkke = "Vet ikke" }

/// Det løperen selv sier om ristingen. En iPhone har to måter å riste på, og vi prøver hver av dem i en halvtime.
enum Rist: String, CaseIterable {
    case alle = "Hele tiden", forst = "Bare i den første halvdelen", sist = "Bare i den siste halvdelen", noen = "Bare noen ganger", ingen = "Aldri", vetIkke = "Vet ikke"
}

/// Appen ble borte før målingen var ferdig.
enum Stopp { case sveipet, slattAv, ukjent }

struct Dom {
    let svar: Svar
    let hvorfor: String
    var videre = ""
}

func dom(_ t: Tall, _ stopp: Stopp?, _ lyd: Lyd, _ rist: Rist) -> Dom {
    func nei(_ a: String, _ b: String = "") -> Dom { Dom(svar: .nei, hvorfor: a, videre: b) }
    func vetIkke(_ a: String, _ b: String) -> Dom { Dom(svar: .vetIkke, hvorfor: a, videre: b) }
    let igjen = "Gjør målingen en gang til."
    let mistet = "I et løp ville du mistet postene du løp forbi da."

    // Det telefonen er skyld i. Dette gjelder selv om resten av målingen er dårlig
    if let h = t.hullApp.max(by: { $0.sek < $1.sek }), t.fantStedet { return nei("Telefonen satte appen på vent i \(tid(h.sek)).", mistet) }
    if let h = t.hullGps.filter({ $0.grunn == .gpsAv }).max(by: { $0.sek < $1.sek }), t.fantStedet { return nei("Telefonen sluttet å si hvor du var i \(tid(h.sek)).", mistet) }

    switch stopp {
    case .sveipet: return vetIkke("Appen ble lukket etter \(tid(t.varte)).", "Ikke sveip den bort mens målingen går. \(igjen)")
    case .slattAv: return vetIkke("Telefonen ble slått av etter \(tid(t.varte)).", igjen)
    case .ukjent: return vetIkke("Appen ble borte etter \(tid(t.varte)).", "Enten stoppet telefonen den, eller så sluttet den å virke. Send oss rapporten, så finner vi det ut.")
    case nil: break
    }
    if !t.fantStedet { return vetIkke("Telefonen fant ikke ut hvor du er.", "Gå ut, vent til du hører ett langt pip, og prøv igjen.") }
    if t.spilt < t.signalerPlanlagt {
        if t.avbrutt > 0 { return vetIkke("Telefonen spilte \(t.spilt) av \(t.signalerPlanlagt) signaler, men noe annet brukte lyden.", "Det kan ha vært en samtale eller en alarm. \(igjen)") }
        return nei("Telefonen spilte bare \(t.spilt) av \(t.signalerPlanlagt) signaler.")
    }
    if t.senest > HULL { return nei("Et signal kom \(tid(t.senest)) for sent.") }

    // Er målingen god nok til å svare?
    if t.ferdig != .ferdig { return vetIkke("Målingen ble stoppet etter \(tid(t.varte)).", "La den gå helt til du hører fire pip oppover.") }
    if t.lader > 60 { return vetIkke("Telefonen sto til lading i \(tid(t.lader)).", "Da sparer den ikke strøm, og svaret teller ikke. Ta ut laderen. \(igjen)") }
    if t.skjermAv < t.planlagt * 0.8 { return vetIkke("Skjermen var ikke låst i \(tid(t.varte - t.skjermAv)).", "Lås telefonen med en gang du hører det lange pipet, og la den være låst. \(igjen)") }
    if t.hullGps.contains(where: { $0.grunn == .brukeren }) { return vetIkke("Posisjon ble slått av underveis.", "Slå den på i innstillingene. \(igjen)") }
    let mottak = t.hullGps.filter { $0.grunn == .mottak }.reduce(0) { $0 + $1.sek }
    if mottak > t.planlagt * 0.1 { return vetIkke("GPS-en hadde for dårlig mottak i \(tid(mottak)).", "Det er ikke telefonen som stoppet den. Gå ute, og ikke sitt inne eller i bil. \(igjen)") }
    if Double(t.flytt * 25) < t.planlagt * 0.1 { return vetIkke("Telefonen lå nesten i ro hele tiden.", "Ha den i lomma og gå en tur. \(igjen)") } // under 360 meter på en time

    let fulgte = "Telefonen fulgte deg i \(tid(t.varte)) med skjermen av"
    let gjelder = "Svaret gjelder denne telefonen."
    if lyd == .alle || rist == .alle { return Dom(svar: .ja, hvorfor: "\(fulgte), og du merket alle signalene.", videre: gjelder) }
    if rist == .forst || rist == .sist { return Dom(svar: .ja, hvorfor: "\(fulgte), og én av de to måtene å riste på virket.", videre: "Da vet vi hvilken O-kart skal bruke. \(gjelder)") }
    if lyd == .vetIkke && rist == .vetIkke { return vetIkke("Telefonen fulgte deg hele tiden, men du vet ikke om du merket signalene.", "Tell dem neste gang. \(igjen)") }
    return Dom(svar: .nesten, hvorfor: "Telefonen fulgte deg hele tiden, men du merket ikke alle signalene.", videre: t.stille > 0 ? "Lyden var skrudd helt ned." : "Skru opp lyden, eller ha telefonen nærmere kroppen.")
}

/// Skal vi spørre om signalene? Bare når det er det eneste som mangler.
func trengerSvar(_ t: Tall, _ stopp: Stopp?) -> Bool { dom(t, stopp, .alle, .alle).svar == .ja }

/// «58 min 3 s», «45 s» eller «1,2 s».
func tid(_ sek: Double) -> String {
    let s = Int(sek.rounded())
    if sek < 9.95 { return "\(tall(sek)) s" }
    if s < 60 { return "\(s) s" }
    return s % 60 == 0 ? "\(s / 60) min" : "\(s / 60) min \(s % 60) s"
}

func tall(_ v: Double) -> String { String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }

struct Rad: Equatable {
    let hva: String, svar: String
}

/// Linjene i rapporten. Stedet er aldri med.
func rader(_ t: Tall) -> [Rad] {
    var gps = "\(t.punkter). Lengst mellom to: \(tid(t.lengsteGps))"
    if t.unoyaktige > 0 { gps += ". \(t.unoyaktige) til var for unøyaktige" }
    if t.gamle > 0 { gps += ". \(t.gamle) kom for sent" }
    var signaler = "\(t.spilt) av \(t.signalerPlanlagt) spilt. Mest forsinket: \(tid(t.senest))"
    if t.stille > 0 { signaler += ". Lyden var helt nede ved \(t.stille)" }
    if t.avbrutt > 0 { signaler += ". Noe annet brukte lyden \(t.avbrutt) ganger" }
    var batteri = "Ukjent"
    if let a = t.batteriFra, let b = t.batteriTil { batteri = "\(Int(a)) % til \(Int(b)) %" }
    var laast = "\(tid(t.skjermAv)), lengst \(tid(t.lengstAv)) i strekk"
    if t.ulaast > 0 { laast += ". Ulåst uten at appen var framme: \(tid(t.ulaast))" }
    if let p = t.batteriPerTime { batteri += ". \(tall(p)) % på en time" }
    if t.lader > 0 { batteri += ". Sto til lading i \(tid(t.lader))" }
    return [
        Rad(hva: "Målte i", svar: "\(tid(t.varte)) av \(tid(t.planlagt))"),
        Rad(hva: "Telefonen var låst", svar: laast),
        Rad(hva: "Appen sto stille", svar: "Lengst \(tid(t.lengsteApp))"),
        Rad(hva: "GPS-punkter", svar: gps),
        Rad(hva: "Hull i GPS-en", svar: t.hullGps.isEmpty ? "Ingen over \(Int(HULL)) sekunder" : t.hullGps.map { "\(tid($0.sek)): \(ord($0.grunn))" }.joined(separator: "\n")),
        Rad(hva: "Signaler", svar: signaler),
        Rad(hva: "Risting", svar: "\(t.ristetApp) fra appen, så \(t.ristetVarsel) med varsel"),
        Rad(hva: "Batteri", svar: batteri),
        Rad(hva: "Strømsparing", svar: t.sparte ? "På" : "Av"),
        Rad(hva: "Du flyttet deg", svar: "Minst \(t.flytt * 25) meter"),
    ]
}

private func ord(_ g: Grunn) -> String {
    switch g {
    case .appen: return "telefonen satte appen på vent"
    case .gpsAv: return "telefonen sluttet å si hvor du var"
    case .mottak: return "dårlig mottak"
    case .brukeren: return "posisjon var slått av"
    }
}

/// Hele rapporten som tekst, til å dele.
func rapport(_ d: Dom, _ t: Tall, _ lyd: Lyd?, _ rist: Rist?, _ telefon: [Rad]) -> String {
    var ut = ["O-kart måling", "Svar: \(d.svar.rawValue). \(d.hvorfor) \(d.videre)".trimmingCharacters(in: .whitespaces), ""]
    ut += rader(t).map { "\($0.hva): \($0.svar.replacingOccurrences(of: "\n", with: "; "))" }
    if let lyd, let rist { ut.append("Du hørte: \(lyd.rawValue.lowercased()). Du kjente: \(rist.rawValue.lowercased())") }
    ut.append("")
    ut += telefon.map { "\($0.hva): \($0.svar)" }
    ut.append("Stedet er ikke med i rapporten.")
    return ut.joined(separator: "\n")
}

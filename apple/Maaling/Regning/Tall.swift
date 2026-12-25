import Foundation

// Regner ut hva som skjedde, fra loggen. Ingenting her er knyttet til iPhone, så det kan prøves uten telefon.
// Det samme som Tall.kt i android/, men en iPhone sier mindre om hvorfor GPS-en ble stille.
//
// Hver linje i loggen er tiden i ms (den går også når telefonen sover), hva som skjedde, og tallene til:
//   start veggklokke planlagt hvert       målingen er bedt om
//   funnet                                det første gode punktet. Herfra går timen
//   puls skjerm lader                     hvert sekund. Mangler det noen, sto appen stille. skjerm: 0 låst, 1 appen synes, 2 en annen app eller Hjem-skjermen
//   gps alder feil                        et punkt: hvor gammelt i ms, og hvor nøyaktig i meter
//   ukjent                                telefonen leter, men finner ikke stedet
//   pause, fortsett                       telefonen satte GPS-en på pause
//   flytt                                 25 meter fra forrige gang. Aldri hvor
//   signal nr planlagt spilt lov maate volum   maate: 1 risting fra appen, 2 risting med varsel, 0 ingen
//   batteri prosent
//   sparer 0/1                            strømsparing
//   avbrutt, sveip, minne, posisjonAv     det telefonen sier fra om
//   slutt hvorfor

struct Hendelse {
    let ms: Int64
    let slag: String
    let felt: [String]
    func tall(_ i: Int) -> Double { i < felt.count ? Double(felt[i]) ?? 0 : 0 }
}

func lesLogg(_ tekst: String) -> [Hendelse] {
    tekst.split(whereSeparator: \.isNewline).compactMap { linje in
        let d = linje.split(separator: " ").map(String.init)
        guard d.count >= 2, let ms = Int64(d[0]) else { return nil }
        return Hendelse(ms: ms, slag: d[1], felt: Array(d.dropFirst(2)))
    }
}

/// Hvorfor målingen sluttet.
enum Slutt: String { case ferdig, bruker, fantIkke }

/// Hvorfor det ble stille.
enum Grunn {
    /// Hele appen sto stille.
    case appen
    /// Appen gikk, men telefonen sluttet å sende steder.
    case gpsAv
    /// Telefonen sendte, men stedet var for unøyaktig. Da er det trær, hus eller lomma det er noe med.
    case mottak
    /// Posisjon ble slått av i innstillingene.
    case brukeren
}

struct Hull {
    let fra: Int64, til: Int64, grunn: Grunn
    var sek: Double { Double(til - fra) / 1000 }
}

struct Tall {
    var planlagt = 0.0, varte = 0.0, ferdig: Slutt?, fantStedet = false
    var skjermAv = 0.0, lengstAv = 0.0, ulaast = 0.0
    var lengsteApp = 0.0, hullApp: [Hull] = []
    var punkter = 0, gamle = 0, unoyaktige = 0, lengsteGps = 0.0, hullGps: [Hull] = []
    var signalerPlanlagt = 0, spilt = 0, ristetApp = 0, ristetVarsel = 0, stille = 0, senest = 0.0
    var lader = 0.0, batteriFra: Double?, batteriTil: Double?, batteriPerTime: Double?
    var flytt = 0, sparte = false, avbrutt = 0, sveipet = false
}

/// Så lenge kan det være stille før reglene i O-kart regner det som et hull.
let HULL = 12.0
private let HULL_MS: Int64 = 12_000
private let FOR_GAMMELT = 5_000.0 // et punkt som kommer senere, er ikke til nytte for en som løper
private let GODT = 50.0 // meter. Uten GPS gjetter en iPhone ut fra mobilmaster og trådløse nett, og da er feilen større

private func avstander(_ t: [Int64]) -> [(Int64, Int64)] { Array(zip(t, t.dropFirst())) }
private func lengst(_ t: [Int64]) -> Int64 { avstander(t).map { $0.1 - $0.0 }.max() ?? 0 }

func regn(_ logg: [Hendelse]) -> Tall {
    var t = Tall()
    let start = logg.first { $0.slag == "start" }
    let planlagt = Int64(start?.tall(1) ?? 0), hvert = Int64(start?.tall(2) ?? 0)
    let slutt = logg.last { $0.slag == "slutt" }
    let fant = logg.first { $0.slag == "funnet" }
    let fra = fant?.ms ?? start?.ms ?? 0
    let til = max(fra, slutt?.ms ?? logg.last?.ms ?? 0)
    let inni = logg.filter { $0.ms >= fra && $0.ms <= til }
    t.planlagt = Double(planlagt) / 1000
    t.varte = Double(til - fra) / 1000
    t.ferdig = slutt?.felt.first.flatMap(Slutt.init)
    t.fantStedet = fant != nil

    // Appen selv: ett slag i sekundet
    let puls = inni.filter { $0.slag == "puls" }
    let slag = [fra] + puls.map(\.ms) + [til]
    t.lengsteApp = Double(lengst(slag)) / 1000
    t.hullApp = avstander(slag).filter { $0.1 - $0.0 > HULL_MS }.map { Hull(fra: $0.0, til: $0.1, grunn: .appen) }

    // Skjermen og laderen gjelder fra ett slag til det neste
    var strekk = 0.0
    for (i, p) in puls.enumerated() {
        let tid = Double((i + 1 < puls.count ? puls[i + 1].ms : til) - p.ms) / 1000
        if p.tall(0) == 0 { t.skjermAv += tid; strekk += tid } else { strekk = 0 }
        if p.tall(0) == 2 { t.ulaast += tid }
        t.lengstAv = max(t.lengstAv, strekk)
        if p.tall(1) != 0 { t.lader += tid }
    }

    // GPS. Var appen satt på vent, kommer de gamle stedene i en klump etterpå. De teller ikke
    let gps = inni.filter { $0.slag == "gps" }
    let ferske = gps.filter { $0.tall(0) <= FOR_GAMMELT }
    let gode = ferske.filter { $0.tall(1) >= 0 && $0.tall(1) <= GODT }
    t.punkter = gode.count
    t.gamle = gps.count - ferske.count
    t.unoyaktige = ferske.count - gode.count
    let tider = [fra] + gode.map(\.ms) + [til]
    t.lengsteGps = Double(lengst(tider)) / 1000
    let livstegn = (ferske + inni.filter { $0.slag == "ukjent" }).map(\.ms).sorted()
    t.hullGps = avstander(tider).filter { $0.1 - $0.0 > HULL_MS }.map { a, b in
        let gikk = [a] + puls.map(\.ms).filter { $0 >= a && $0 <= b } + [b]
        let hort = livstegn.filter { $0 > a && $0 < b }
        let grunn: Grunn
        if lengst(gikk) > HULL_MS { grunn = .appen }
        else if inni.contains(where: { $0.slag == "posisjonAv" && $0.ms >= a - 2_000 && $0.ms <= b }) { grunn = .brukeren }
        else if !hort.isEmpty && lengst([a] + hort + [b]) <= HULL_MS { grunn = .mottak }
        else { grunn = .gpsAv }
        return Hull(fra: a, til: b, grunn: grunn)
    }

    let signaler = inni.filter { $0.slag == "signal" }
    t.signalerPlanlagt = hvert == 0 ? 0 : Int(min(planlagt, til - fra) / hvert)
    t.spilt = signaler.filter { $0.tall(2) == 1 && $0.tall(3) == 1 }.count
    t.ristetApp = signaler.filter { $0.tall(4) == 1 }.count
    t.ristetVarsel = signaler.filter { $0.tall(4) == 2 }.count
    t.stille = signaler.filter { $0.tall(5) == 0 }.count
    t.senest = signaler.map { Double($0.ms) - $0.tall(1) }.max().map { $0 / 1000 } ?? 0

    let batteri = inni.filter { $0.slag == "batteri" && $0.tall(0) >= 0 }
    if let a = batteri.first, let b = batteri.last {
        t.batteriFra = a.tall(0)
        t.batteriTil = b.tall(0)
        let timer = Double(b.ms - a.ms) / 3_600_000
        if timer >= 0.5 { t.batteriPerTime = (a.tall(0) - b.tall(0)) / timer } // en iPhone sier bare hele prosent, så kortere målinger gir ikke noe tall
    }
    t.flytt = inni.filter { $0.slag == "flytt" }.count
    t.sparte = logg.contains { $0.slag == "sparer" && $0.tall(0) == 1 }
    t.avbrutt = inni.filter { $0.slag == "avbrutt" }.count
    t.sveipet = logg.contains { $0.slag == "sveip" }
    return t
}

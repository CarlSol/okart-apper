import Foundation
import OkartRegler

/// Et nei til siden. feil er et av ordene i bro.json.
struct Nei: Error, Equatable { let feil: String }

/// Det løpet trenger fra telefonen.
protocol Verden: AnyObject {
    /// Klokka på telefonen i ms. Den går aldri bakover mens et løp går.
    func naa() -> Int64
    /// nil når appen kan følge løperen, ellers «posisjon-nei» eller «posisjon-av».
    func stengt() -> String?
    /// Begynner å følge løperen. Usann når telefonen ikke gir lov.
    func folg(_ lop: Lop) -> Bool
    /// Slutter å følge løperen. ferdig er sann når løpet er slutt, og ikke bare avbrutt av et nytt.
    func slipp(_ lop: Lop, ferdig: Bool)
    /// Spiller en lyd og rister. navn er et av ordene for lyd i bro.json, eller «borte», som bare rister. i er posten det gjelder, når det er en.
    func signal(_ navn: String, _ lop: Lop, _ i: Int?)
    /// Et vink til siden.
    func send(_ hva: String, _ data: Json)
}

/// Løpene på telefonen, og det som følges nå. Svarer på alle kallene som begynner med «lop.», slik avtalen i felles/bro/bro.md sier. Alt må kalles fra samme tråd.
/// Det samme som Lopene.kt i android/. Endres den ene, må den andre endres også.
final class Lopene {
    static let SKRIV: Int64 = 900 // ms mellom hver gang løpet lagres. Klokka slår hvert sekund, og kan komme litt før
    static let SI_BORTE: Int64 = 120_000 // ms uten posisjon før telefonen rister
    static let GAMMELT: Int64 = 4 * 3_600_000 // så lenge etter fortsetter appen av seg selv
    static let LENGST: Int64 = 12 * 3_600_000 // et løp som har gått så lenge, er glemt
    private static let DOGN: Int64 = 12 * 3_600_000
    private static let TETTEST: Int64 = 500 // reglene er laget for én måling i sekundet

    private let lager: Lager
    private unowned let verden: Verden

    /// Løpet som følges nå.
    private(set) var aktiv: Lop?
    private var fulgtFra: Int64 = 0
    private var skrevet: Int64 = 0
    private var forrigeTid: Int64 = 0
    private var gps: Gps?
    private var spor: [Maaling] = [] // målinger som ikke er skrevet ennå
    /// Er posisjonen borte så lenge at løperen har fått vite det?
    private(set) var borte = false

    init(_ lager: Lager, _ verden: Verden) {
        self.lager = lager
        self.verden = verden
    }

    /// Svaret på et kall. null er også et svar.
    func kall(_ hva: String, _ d: Json) throws -> Json {
        do {
            switch hva {
            case "lop.start": return try start(d)
            case "lop.tilstand":
                if d.valgfri("id") == nil { return nyeste().map { svar($0, medSide: true) } ?? .null }
                return finn(try d.hentTekst("id")).map { svar($0) } ?? .null
            case "lop.videre": return try videre(maaFinne(d))
            case "lop.knapp":
                let i = try d.hentPlass("i")
                return endre(try maaFinne(d)) { $0.knapp(i, self.verden.naa()) }
            case "lop.hopp":
                let i = try d.hentPlass("i")
                return endre(try maaFinne(d)) { $0.hopp(i, self.verden.naa()); return nil }
            case "lop.hjelp": return endre(try maaFinne(d)) { $0.hjelp(self.verden.naa()); return nil }
            case "lop.avslutt": return avslutt(try maaFinne(d), try d.valgfrittHeltall("tid"))
            case "lop.spor":
                let l = try maaFinne(d)
                if l === aktiv { skriv(l) }
                return lager.spor(l.id, Int(clamping: try d.valgfrittHeltall("fra") ?? 0))
            case "lop.alle":
                let hvem = try d.valgfriTekst("hvem")
                return .liste(lager.alle().filter { $0.hvem == hvem }.map { svar(denSom($0), medSide: true, merk: false) })
            case "lop.slett":
                let id = try d.hentTekst("id")
                if let l = aktiv, l.id == id { slipp(l, ferdig: false) }
                lager.slett(id)
                return .null
            default: throw Nei(feil: "ukjent")
            }
        } catch is UgyldigJson {
            throw Nei(feil: "ugyldig")
        }
    }

    private func denSom(_ l: Lop) -> Lop { aktiv?.id == l.id ? aktiv! : l }
    private func finn(_ id: String) -> Lop? { aktiv?.id == id ? aktiv : lager.les(id) }
    private func nyeste() -> Lop? { lager.alle().first.map(denSom) }

    private func maaFinne(_ d: Json) throws -> Lop {
        guard let l = finn(try d.hentTekst("id")) else { throw Nei(feil: "finnes-ikke") }
        return l
    }

    /// merk: siden viser dette løpet nå, så et som er slutt, trenger ikke åpnes av seg selv neste gang.
    private func svar(_ l: Lop, medSide: Bool = false, merk: Bool = true) -> Json {
        if merk && !l.sett && l.tilstand.slutt != nil {
            l.sett = true
            lagre(l, trygt: false)
        }
        return l.svar(verden.naa(), gaar: l === aktiv, medSide: medSide)
    }

    private func start(_ d: Json) throws -> Json {
        guard let nytt = Lop.nytt(d) else { throw Nei(feil: "ugyldig") }
        if let l = finn(nytt.id) { return svar(l) } // det samme en gang til
        if let s = verden.stengt() { throw Nei(feil: s) }
        avsluttDetSomGaar()
        nytt.begynn(verden.naa())
        do { try lager.nytt(nytt) } catch { throw Nei(feil: "fullt") }
        if !folg(nytt) {
            lager.slett(nytt.id)
            throw Nei(feil: "posisjon-nei")
        }
        lager.rydd()
        return svar(nytt)
    }

    private func avsluttDetSomGaar() {
        guard let l = aktiv else { return }
        l.avslutt(verden.naa())
        slipp(l, ferdig: false)
    }

    private func folg(_ l: Lop) -> Bool {
        aktiv = l
        fulgtFra = verden.naa()
        skrevet = fulgtFra
        forrigeTid = 0
        gps = nil
        borte = false
        spor = []
        if !verden.folg(l) {
            aktiv = nil
            return false
        }
        verden.signal("start", l, nil)
        return true
    }

    private func videre(_ l: Lop) throws -> Json {
        if l === aktiv || !l.iGang { return svar(l) }
        if let s = verden.stengt() { throw Nei(feil: s) }
        avsluttDetSomGaar()
        let igjen = l.igjenFra(verden.naa())
        lager.rettSpor(l.id)
        if !folg(igjen) { throw Nei(feil: "posisjon-nei") }
        lagre(igjen, trygt: true)
        return svar(igjen)
    }

    /// Telefonen har startet appen igjen etter at den ble stoppet. Gir løpet som skal følges, eller nil når det ikke er noe.
    func avbrutt() -> Lop? {
        guard aktiv == nil, let l = lager.alle().first, l.iGang, verden.naa() - l.sist < Lopene.GAMMELT else { return nil }
        return l
    }

    func fortsett(_ l: Lop) -> Bool { (try? videre(l)) != nil }

    private func avslutt(_ l: Lop, _ tid: Int64?) -> Json {
        let naa = verden.naa()
        if l.iGang {
            l.avslutt(min(tid ?? naa, naa))
            if l === aktiv {
                verden.signal("mål", l, nil)
                slipp(l, ferdig: true)
            } else {
                lagre(l, trygt: true)
            }
        }
        return svar(l)
    }

    private func endre(_ l: Lop, _ f: (Lop) -> Hendelse?) -> Json {
        if let h = f(l) { hendte(l, [h]) }
        lagre(l, trygt: true)
        return svar(l)
    }

    /// En måling fra GPS-en. feil er under 0 når telefonen ikke vet hvor den er.
    func sted(lon: Double, lat: Double, feil: Double, tid: Int64) {
        guard let l = aktiv, tid >= fulgtFra - Lop.BORTE_ETTER else { return } // iPhone kan sende et gammelt sted først
        let tid = max(tid, fulgtFra) // et ferskt sted fra rett før start sier hvor løperen startet
        if tid - forrigeTid < Lopene.TETTEST { return }
        forrigeTid = tid
        borte = false
        let (hendt, nye) = l.maaling(lon: lon, lat: lat, feil: feil, tid: tid)
        spor += nye
        if !hendt.isEmpty { hendte(l, hendt) }
        if l === aktiv { gpsEndret(l) }
    }

    private func hendte(_ l: Lop, _ hendt: [Hendelse]) {
        for h in hendt {
            switch h.hva {
            case .post: verden.signal("post", l, h.i)
            case .maal: verden.signal("mål", l, h.i)
            case .annen: verden.signal("feil", l, h.i)
            case .hull: break
            }
            verden.send("lop.hendelse", .objekt([.init(navn: "id", verdi: .tekst(l.id))] + Hendt(h).felt))
        }
        guard l === aktiv else { return }
        if l.iGang { skriv(l, trygt: true) } else { slipp(l, ferdig: true) }
    }

    private func gpsEndret(_ l: Lop) {
        let naa = verden.naa(), ny = l.gps(naa)
        if ny == gps { return }
        gps = ny
        verden.send("lop.gps", .objekt([.init(navn: "id", verdi: .tekst(l.id)), .init(navn: "slag", verdi: .tekst(ny.rawValue)), .init(navn: "feil", verdi: l.feil(naa).map { Json.nr($0) } ?? .null)]))
    }

    /// Hvert sekund mens et løp går.
    func tikk() {
        guard let l = aktiv else { return }
        let naa = verden.naa()
        gpsEndret(l)
        if !borte && naa - (l.sisteTid ?? fulgtFra) >= Lopene.SI_BORTE {
            borte = true
            verden.signal("borte", l, nil)
        }
        if naa - (l.tilstand.start ?? naa) > Lopene.LENGST {
            _ = avslutt(l, nil) // glemt. Da skal ikke telefonen gå tom for strøm
        } else if naa - skrevet >= Lopene.SKRIV {
            skriv(l)
        }
    }

    /// Appen er i ferd med å bli lukket. Løpet er ikke slutt, og kan fortsettes.
    func stoppet() {
        if let l = aktiv { skriv(l, trygt: true) }
        aktiv = nil
    }

    private func slipp(_ l: Lop, ferdig: Bool) {
        skriv(l, trygt: true)
        aktiv = nil
        verden.slipp(l, ferdig: ferdig)
    }

    private func skriv(_ l: Lop, trygt: Bool = false) {
        skrevet = verden.naa()
        l.sist = l.tilstand.slutt ?? skrevet
        // Full telefon: målingene blir liggende i spor, og vi prøver igjen om et sekund
        if (try? lager.leggSpor(l.id, spor)) != nil { spor = [] }
        lagre(l, trygt: trygt)
    }

    /// Går det ikke, går løpet videre i minnet, og neste gang prøver vi igjen.
    private func lagre(_ l: Lop, trygt: Bool) { try? lager.skriv(l, trygt: trygt) }

    /// Siden appen skal åpne: et løp som går, ble avbrutt, eller er slutt uten at løperen har sett resultatet. nil er forsiden.
    func sti() -> String? {
        guard let l = aktiv ?? lager.alle().first else { return nil }
        let naa = verden.naa()
        if l.iGang { return l === aktiv || naa - l.sist < Lopene.DOGN ? l.adresse : nil }
        return !l.sett && naa - (l.tilstand.slutt ?? 0) < Lopene.DOGN ? l.adresse : nil
    }
}

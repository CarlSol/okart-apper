import Foundation
import OkartRegler

/// Hvor god posisjonen er nå. Ordene er de nettsiden bruker.
enum Gps: String { case god, grov, borte }

/// Det siste som skjedde i et løp, slik siden får det.
struct Hendt: Equatable {
    let hva: Hva
    let i: Int
    let tid: Int64

    init(_ h: Hendelse) {
        hva = h.hva
        i = h.i
        tid = h.tid
    }

    init(_ j: Json) throws {
        guard let h = Hva(rawValue: try j.hentTekst("hva")) else { throw UgyldigJson() }
        hva = h
        i = try j.hentPlass("i")
        tid = try j.hentHeltall("tid")
    }

    var felt: [Json.Felt] { [.init(navn: "hva", verdi: .tekst(hva.rawValue)), .init(navn: "i", verdi: .nr(i)), .init(navn: "tid", verdi: .nr(tid))] }
}

/// Ett løp: det siden sendte, og det som har skjedd. Ingenting her er knyttet til iPhone, så alt kan prøves uten en telefon.
/// fast er det siden sendte i «lop.start» og endres aldri. Resten lagres hele tiden mens løpet går.
final class Lop {
    let fast: Json
    let id: String
    let hvem: String?
    let adresse: String
    let loype: Loype
    private let plass: Plass
    private var regler: Postlop

    /// Når appen sist fulgte løperen.
    var sist: Int64
    /// Har siden fått vite at løpet er slutt?
    var sett = false
    private var hendt: Hendt?
    private var siste: Maaling?

    /// ms uten en ny måling før posisjonen er borte.
    static let BORTE_ETTER: Int64 = 10_000

    private init(_ fast: Json, _ fra: Tilstand) throws {
        let pakke = try fast.hent("pakke")
        guard try pakke.hentHeltall("v") == 1 else { throw UgyldigJson() }
        let steder = try les([Sted].self, pakke.hent("p")), r = try les(Regler.self, pakke.hent("r")), g = try les([Double].self, pakke.hent("g"))
        guard let loype = Loype(rekke: try pakke.hentHeltall("rekke") == 1, steder: steder, regler: r), let plass = Plass(g) else { throw UgyldigJson() }
        self.fast = fast
        id = try fast.hentTekst("id")
        hvem = try fast.valgfriTekst("hvem")
        adresse = try fast.hentTekst("sti")
        self.loype = loype
        self.plass = plass
        regler = Postlop(loype, fra: fra)
        sist = fra.start ?? 0
    }

    /// Et løp slik siden vil starte det. nil når noe i det er galt.
    static func nytt(_ data: Json) -> Lop? {
        let fast = Json.objekt(["id", "hvem", "pakke", "side", "sti"].compactMap { navn in data[navn].map { Json.Felt(navn: navn, verdi: $0) } })
        guard let l = try? Lop(fast, Tilstand()), erUuid(l.id), erSti(l.adresse), (l.hvem ?? "").count <= 64 else { return nil }
        return l
    }

    /// Et løp som er lagret. nil når filene er ødelagt.
    static func lagret(_ fast: Json, _ endret: Json) -> Lop? {
        guard let l = try? Lop(fast, les(Tilstand.self, endret.hent("tilstand"))), let sist = try? endret.hentHeltall("sist") else { return nil }
        l.sist = sist
        l.sett = endret["sett"] == .bool(true)
        l.hendt = endret.valgfri("hendt").flatMap { try? Hendt($0) }
        return l
    }

    var tilstand: Tilstand { regler.tilstand }
    var iGang: Bool { regler.iGang }
    var neste: Int? { regler.neste }
    var igjen: Int { regler.igjen.count }

    /// Når den siste målingen kom, eller nil når det ikke har kommet noen siden appen begynte å følge løperen.
    var sisteTid: Int64? { siste?.tid }

    func begynn(_ tid: Int64) {
        regler.begynn(tid)
        sist = tid
    }

    /// Hendelsene, og målingene som skal inn i sporet.
    func maaling(lon: Double, lat: Double, feil: Double, tid: Int64) -> (hendt: [Hendelse], nye: [Maaling]) {
        let m = plass.maaling(lon: lon, lat: lat, feil: feil, tid: tid)
        siste = m
        let ut = regler.maaling(m)
        if let h = ut.last { hendt = Hendt(h) }
        return (ut, regler.nye)
    }

    func knapp(_ i: Int, _ tid: Int64) -> Hendelse? {
        let h = regler.knapp(i, tid, fersk(tid))
        if let h { hendt = Hendt(h) }
        return h
    }

    func hopp(_ i: Int, _ tid: Int64) { regler.hoppOver(i, tid) }
    func hjelp(_ tid: Int64) { regler.hjelp(tid) }
    func avslutt(_ tid: Int64) { regler.avslutt(max(tid, tilstand.start ?? tid)) }

    private func fersk(_ naa: Int64) -> Maaling? { siste.flatMap { naa - $0.tid < Lop.BORTE_ETTER ? $0 : nil } }

    /// Meter feil i den siste målingen, eller nil når den er for gammel eller ikke sier det.
    func feil(_ naa: Int64) -> Int? { fersk(naa).flatMap { $0.feil.isFinite && $0.feil >= 0 && $0.feil < 1e6 ? Int($0.feil.rounded()) : nil } }

    func gps(_ naa: Int64) -> Gps {
        guard let m = fersk(naa) else { return .borte }
        return m.feil >= 0 && m.feil <= loype.regler.grov ? .god : .grov // under 0 er slik iPhone sier at den ikke vet
    }

    /// Nummeret på posten i løypa, der den første er 1.
    func nummer(_ i: Int) -> Int { loype.steder.prefix(i + 1).filter { $0.slag == .post }.count }

    /// Postene løperen har vært ved, uten dem hen hoppet over.
    var antallTatt: Int { tilstand.tatt.filter { loype.steder[$0.key].slag == .post && $0.value.hvordan != .hoppet }.count }

    func kode(_ i: Int) -> Int { loype.steder[i].kode }

    /// Løpet slik siden får det.
    func svar(_ naa: Int64, gaar: Bool, medSide: Bool = false) -> Json {
        var ut: [Json.Felt] = [
            .init(navn: "id", verdi: .tekst(id)),
            .init(navn: "hvem", verdi: hvem.map(Json.tekst) ?? .null),
            .init(navn: "gaar", verdi: .bool(gaar)),
            .init(navn: "tilstand", verdi: tilstand.json()),
            .init(navn: "sist", verdi: .nr(sist)),
            .init(navn: "hendt", verdi: hendt.map { .objekt($0.felt) } ?? .null),
            .init(navn: "gps", verdi: gaar ? .objekt([.init(navn: "slag", verdi: .tekst(gps(naa).rawValue)), .init(navn: "feil", verdi: feil(naa).map { Json.nr($0) } ?? .null)]) : .null),
        ]
        if medSide { ut.append(.init(navn: "side", verdi: fast["side"] ?? .null)) }
        return .objekt(ut)
    }

    /// Det som lagres mens løpet går.
    func lagres(nyttHull: [Int64]? = nil) -> Json {
        var ut: [Json.Felt] = [.init(navn: "tilstand", verdi: tilstand.json(nyttHull: nyttHull)), .init(navn: "sist", verdi: .nr(nyttHull?.last ?? sist)), .init(navn: "sett", verdi: .bool(sett))]
        if let hendt { ut.append(.init(navn: "hendt", verdi: .objekt(hendt.felt))) }
        return .objekt(ut)
    }

    /// Appen var stoppet, og følger løperen igjen. Tiden imellom har ingen fulgt med på.
    func igjenFra(_ naa: Int64) -> Lop { Lop.lagret(fast, lagres(nyttHull: [sist, max(naa, sist)])) ?? self }
}

/// Reglene leser løypa og tilstanden selv, rett fra JSON.
private func les<T: Decodable>(_ type: T.Type, _ j: Json) throws -> T { try JSONDecoder().decode(type, from: Data(j.utskrift.utf8)) }

extension Tilstand {
    func json(nyttHull: [Int64]? = nil) -> Json {
        let alle = tatt.sorted { $0.key < $1.key }.map { i, t -> Json.Felt in
            var o: [Json.Felt] = [.init(navn: "tid", verdi: .nr(t.tid)), .init(navn: "hvordan", verdi: .tekst(t.hvordan.rawValue))]
            if let m = t.m { o.append(.init(navn: "m", verdi: .nr(m))) }
            if let f = t.feil { o.append(.init(navn: "feil", verdi: .nr(f))) }
            return .init(navn: String(i), verdi: .objekt(o))
        }
        let hullene = hull + (nyttHull.map { [$0] } ?? [])
        return .objekt([
            .init(navn: "start", verdi: start.map { Json.nr($0) } ?? .null),
            .init(navn: "slutt", verdi: slutt.map { Json.nr($0) } ?? .null),
            .init(navn: "tatt", verdi: .objekt(alle)),
            .init(navn: "hull", verdi: .liste(hullene.map { h in Json.liste(h.map { Json.nr($0) }) })),
            .init(navn: "hjelp", verdi: .liste(hjelp.map { Json.nr($0) })),
        ])
    }
}

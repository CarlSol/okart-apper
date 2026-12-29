import Foundation
#if canImport(Glibc)
import Glibc
#endif

/// Det turene trenger fra telefonen.
protocol Turverden: AnyObject {
    /// Klokka, i ms.
    func naa() -> Int64
    /// Hvorfor posisjonen ikke kan brukes nå. nil når den kan.
    func stengt() -> String?
    /// Begynner å ta imot steder. Usann når telefonen sier nei.
    func folg(_ tur: Tur) -> Bool
    func slipp()
    /// En beskjed til siden.
    func send(_ hva: String, _ data: Json)
    /// Løperen ser ikke på skjermen, så telefonen rister når posisjonen blir borte.
    func gpsEndret(_ borte: Bool)
}

/// En tur med «Samle inn». side er det siden sendte, og leses aldri her.
final class Tur {
    let id: String, hvem: String?, sti: String, start: Int64
    var side: Json, slutt: Int64?, sist: Int64, antall = 0

    init(id: String, hvem: String?, sti: String, start: Int64, side: Json, slutt: Int64? = nil, sist: Int64? = nil) {
        (self.id, self.hvem, self.sti, self.start, self.side, self.slutt, self.sist) = (id, hvem, sti, start, side, slutt, sist ?? start)
    }

    fileprivate var fast: [Json.Felt] {
        [.init(navn: "id", verdi: .tekst(id)), .init(navn: "hvem", verdi: hvem.map { .tekst($0) } ?? .null), .init(navn: "start", verdi: .nr(start)), .init(navn: "slutt", verdi: slutt.map { .nr($0) } ?? .null), .init(navn: "sist", verdi: .nr(sist))]
    }
}

/// Sporet mens noen synfarer, slik felles/bro/bro.md sier. Ingenting fra Apple. Det samme som Turer.kt på Android.
/// Alle steder telefonen gir, blir med, også de grove: siden avgjør hva de brukes til, og henter dem når den våkner. Derfor blir det ingen hull når skjermen er av eller siden er lukket.
/// Hver tur er to filer: <id>.tur, som byttes i ett, og <id>.steder, med en linje for hver måling: tid lengde bredde feil.
final class Turer {
    static let HOYST = 2000 // steder om gangen til siden
    static let HVER: Int64 = 5000 // ms mellom hver gang stedene skrives
    static let BORTE: Int64 = 10_000 // ms uten sted før telefonen sier fra
    static let GROV = 25.0 // meter
    static let LENGST: Int64 = 14 * 3_600_000 // en tur som har gått så lenge, er glemt
    static let BEHOLD: Int64 = 30 * 86_400_000

    private let mappe: URL
    private unowned let verden: Turverden
    private(set) var aktiv: Tur?
    private var nye: [String] = [] // ikke skrevet ennå
    private var skrevet: Int64 = 0
    private var sisteSted: Int64 = 0
    private var feil: Double?
    /// Har ikke telefonen visst hvor den er på en stund?
    private(set) var borte = false

    /// Kjøres når mappen er laget. Appen sier der at den ikke skal til iCloud.
    private let nyMappe: (URL) -> Void

    init(_ mappe: URL, _ verden: Turverden, nyMappe: @escaping (URL) -> Void = { _ in }) {
        (self.mappe, self.verden, self.nyMappe) = (mappe, verden, nyMappe)
        if FileManager.default.fileExists(atPath: mappe.path) { nyMappe(mappe) } // laget av en eldre utgave
        rydd()
    }

    /// Et spor sier hvor noen har vært, så ingen skal ligge igjen her for alltid. Siden sletter turen selv når den er sendt. Kjøres når appen starter og hver gang den åpnes.
    func rydd() {
        for t in alle() where t.id != aktiv?.id && verden.naa() - max(t.sist, t.slutt ?? 0) > Turer.BEHOLD { slett(t.id) }
    }

    /// Svaret på et kall. null er også et svar.
    func kall(_ hva: String, _ d: Json) throws -> Json {
        do {
            switch hva {
            case "logg.start": return try start(d)
            case "logg.tilstand":
                if d.valgfri("id") == nil { return (aktiv ?? alle().first).map { svar($0, medSide: true) } ?? .null }
                return svar(try finn(d), medSide: false)
            case "logg.punkter":
                let t = try finn(d)
                if t === aktiv { skriv() }
                return punkter(t.id, Int(clamping: max(0, try d.valgfrittHeltall("fra") ?? 0)))
            case "logg.merk":
                let t = try finn(d), side = try d.hent("side")
                guard case .objekt = side else { throw UgyldigJson() }
                t.side = side
                try lagre(t)
                return .null
            case "logg.stopp":
                let t = try finn(d)
                if t === aktiv { stopp() }
                return svar(t, medSide: false)
            case "logg.slett":
                let t = try finn(d)
                if t === aktiv { stopp() }
                slett(t.id)
                return .null
            default: throw Nei(feil: "ukjent")
            }
        } catch is UgyldigJson {
            throw Nei(feil: "ugyldig")
        }
    }

    private func start(_ d: Json) throws -> Json {
        let id = try d.hentTekst("id"), sti = try d.hentTekst("sti")
        guard erUuid(id), erSti(sti) else { throw UgyldigJson() }
        if let t = aktiv, t.id == id { return svar(t, medSide: false) }
        if let t = les(id) { // en tur som ble avbrutt, går videre i det samme sporet
            if let nei = verden.stengt() { throw Nei(feil: nei) }
            if aktiv != nil { stopp() }
            guard fortsett(t) else { throw Nei(feil: "ukjent") }
            return svar(t, medSide: false)
        }
        if let nei = verden.stengt() { throw Nei(feil: nei) }
        var side = Json.objekt([])
        if case .objekt? = d["side"], let s = d["side"] { side = s }
        let hvem = try d.valgfriTekst("hvem")
        if aktiv != nil { stopp() }
        let t = Tur(id: id, hvem: hvem.flatMap { $0.count <= 64 ? $0 : nil }, sti: sti, start: verden.naa(), side: side)
        try lagre(t)
        guard folg(t) else {
            slett(id)
            throw Nei(feil: "ukjent")
        }
        return svar(t, medSide: false)
    }

    private func folg(_ t: Tur) -> Bool {
        guard verden.folg(t) else { return false }
        aktiv = t
        t.slutt = nil
        sisteSted = verden.naa()
        skrevet = sisteSted
        nye = []
        feil = nil
        borte = false
        return true
    }

    /// Går videre med en tur telefonen har stoppet.
    func fortsett(_ t: Tur) -> Bool {
        guard verden.stengt() == nil else { return false }
        rett(t.id)
        t.antall = tell(t.id)
        guard folg(t) else { return false }
        try? lagre(t)
        return true
    }

    /// Turen som gikk da appen ble stoppet.
    func avbrutt() -> Tur? { aktiv != nil ? nil : alle().first { $0.slutt == nil } }

    /// Siden som skal åpnes når en tur går eller ble avbrutt.
    var sti: String? { (aktiv ?? avbrutt())?.sti }

    /// En måling. feil er meter, og under 0 når telefonen ikke vet hvor den er.
    func sted(lon: Double, lat: Double, feil f: Double, tid: Int64) {
        guard let t = aktiv, f >= 0, f.isFinite, tid >= t.start || t.antall == 0 && tid > t.start - 10_000 else { return } // iPhone kan sende et gammelt sted først
        guard tid > t.sist || t.antall == 0 else { return } // stedene kommer i rekkefølge
        nye.append("\(tid) \(rund(lon, 7)) \(rund(lat, 7)) \(rund(f, 1))")
        t.antall += 1
        t.sist = tid
        sisteSted = verden.naa()
        feil = f
        if borte {
            borte = false
            verden.gpsEndret(false)
            gps(t)
        }
        if sisteSted - skrevet >= Turer.HVER { skriv() }
    }

    /// Hvert sekund.
    func tikk() {
        guard let t = aktiv else { return }
        let naa = verden.naa()
        if !borte, naa - sisteSted > Turer.BORTE {
            borte = true
            verden.gpsEndret(true)
            gps(t)
        }
        if naa - t.start > Turer.LENGST { stopp() }
    }

    /// Løperen har trykket Stopp, eller siden er ferdig.
    func stopp() {
        guard let t = aktiv else { return }
        skriv()
        t.slutt = verden.naa()
        aktiv = nil
        try? lagre(t) // er telefonen full, er sporet som er skrevet, der likevel
        verden.slipp()
        verden.send("logg.endret", .objekt([.init(navn: "id", verdi: .tekst(t.id)), .init(navn: "gaar", verdi: .bool(false))]))
    }

    /// Telefonen stopper appen. Det som er i minnet, må ned nå, og turen kan gå videre senere.
    func legg() { skriv() }

    private var slag: String { borte ? "borte" : (feil ?? 99) > Turer.GROV ? "grov" : "god" }
    private var naaFeil: Json { borte ? .null : feil.map { .nr($0) } ?? .null }

    private func gps(_ t: Tur) { verden.send("logg.gps", .objekt([.init(navn: "id", verdi: .tekst(t.id)), .init(navn: "slag", verdi: .tekst(slag)), .init(navn: "feil", verdi: naaFeil)])) }

    private func svar(_ t: Tur, medSide: Bool) -> Json {
        let gaar = t === aktiv
        if !gaar { t.antall = tell(t.id) }
        return .objekt(t.fast + [
            .init(navn: "gaar", verdi: .bool(gaar)), .init(navn: "antall", verdi: .nr(t.antall)),
            .init(navn: "gps", verdi: gaar ? .objekt([.init(navn: "slag", verdi: .tekst(slag)), .init(navn: "feil", verdi: naaFeil)]) : .null),
        ] + (medSide ? [.init(navn: "side", verdi: t.side)] : []))
    }

    // ---------- filene ----------
    private func fil(_ id: String, _ slag: String) -> URL { mappe.appendingPathComponent("\(id).\(slag)") }
    private func rund(_ v: Double, _ siffer: Int) -> String { String(format: "%.\(siffer)f", v) }

    private func skriv() {
        skrevet = verden.naa()
        guard let t = aktiv, !nye.isEmpty else { return }
        let f = fil(t.id, "steder")
        if !FileManager.default.fileExists(atPath: f.path), !FileManager.default.createFile(atPath: f.path, contents: nil) { return }
        guard let h = try? FileHandle(forWritingTo: f) else { return }
        defer { try? h.close() }
        do {
            let slutt = try h.seekToEnd()
            do { try h.write(contentsOf: Data(nye.map { $0 + "\n" }.joined().utf8)) } catch { // full telefon. De ligger i minnet, og prøves igjen
                try? h.truncate(atOffset: slutt)
                return
            }
            nye = []
        } catch { return }
    }

    private func lagre(_ t: Tur) throws {
        do {
            if !FileManager.default.fileExists(atPath: mappe.path) {
                try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
                nyMappe(mappe)
            }
            let ny = fil(t.id, "ny")
            guard FileManager.default.createFile(atPath: ny.path, contents: nil) else { throw FulltLager() }
            let h = try FileHandle(forWritingTo: ny)
            defer { try? h.close() }
            try h.write(contentsOf: Data(Json.objekt(t.fast + [.init(navn: "sti", verdi: .tekst(t.sti)), .init(navn: "side", verdi: t.side)]).utskrift.utf8))
            try h.synchronize()
            guard rename(ny.path, fil(t.id, "tur").path) == 0 else { throw FulltLager() }
        } catch { throw Nei(feil: "fullt") }
    }

    private func les(_ id: String) -> Tur? {
        guard erUuid(id), let o = (try? String(contentsOf: fil(id, "tur"), encoding: .utf8)).flatMap({ Json($0) }) else { return nil }
        return try? Tur(id: o.hentTekst("id"), hvem: o.valgfriTekst("hvem"), sti: o.hentTekst("sti"), start: o.hentHeltall("start"), side: o.hent("side"), slutt: o.valgfrittHeltall("slutt"), sist: o.hentHeltall("sist"))
    }

    private func finn(_ d: Json) throws -> Tur {
        let id = try d.hentTekst("id")
        if let t = aktiv, t.id == id { return t }
        guard let t = les(id) else { throw Nei(feil: "finnes-ikke") }
        return t
    }

    /// Turene på telefonen, den nyeste først.
    func alle() -> [Tur] {
        ((try? FileManager.default.contentsOfDirectory(atPath: mappe.path)) ?? []).filter { $0.hasSuffix(".tur") }.compactMap { les(String($0.dropLast(4))) }.sorted { $0.start > $1.start }
    }

    private func linjer(_ id: String) -> [Substring] { ((try? String(contentsOf: fil(id, "steder"), encoding: .utf8)) ?? "").split(separator: "\n") }
    private func tell(_ id: String) -> Int { linjer(id).count }

    private func punkter(_ id: String, _ fra: Int) -> Json {
        .liste(linjer(id).dropFirst(fra).prefix(Turer.HOYST).map { .liste($0.split(separator: " ").map { .tall(String($0)) }) })
    }

    /// Ble appen stoppet midt i en linje, tas den halve linja bort.
    private func rett(_ id: String) {
        guard let d = try? Data(contentsOf: fil(id, "steder")), let h = try? FileHandle(forWritingTo: fil(id, "steder")) else { return }
        let slutt = d.lastIndex(of: 0x0a).map { d.distance(from: d.startIndex, to: $0) + 1 } ?? 0
        try? h.truncate(atOffset: UInt64(slutt))
        try? h.close()
    }

    private func slett(_ id: String) {
        guard erUuid(id) else { return }
        for slag in ["tur", "steder", "ny"] { try? FileManager.default.removeItem(at: fil(id, slag)) }
    }
}

import Foundation
@testable import KlokkeKjerne
@testable import OkartRegler

/// Filene i felles/, seks mapper over denne filen.
func felles(_ fil: String) throws -> Data {
    var mappe = URL(fileURLWithPath: #filePath)
    for _ in 0..<6 { mappe.deleteLastPathComponent() }
    return try Data(contentsOf: mappe.appendingPathComponent("felles/" + fil))
}

/// Løypa i en .okk, og hele filen.
func okk(_ fil: String = "pakke/prove-apple.okk") throws -> (json: Data, alt: Data) {
    let d = try felles(fil)
    let n = d[4..<8].reduce(0) { $0 * 256 + Int($1) }
    return (d.subdata(in: 8..<(8 + n)), d)
}

/// Løypa med noen felt byttet ut.
func endret(_ json: Data, _ gjor: (inout [String: Any]) -> Void) throws -> Data {
    var d = try JSONSerialization.jsonObject(with: json) as! [String: Any]
    gjor(&d)
    return try JSONSerialization.data(withJSONObject: d)
}

/// Den andre veien, fra plass i utsnittet til grader: gjett, se hvor mye det bommer, og rett.
func grader(_ g: [Double], _ x: Double, _ y: Double) -> (lon: Double, lat: Double) {
    let p = Plass(g)!
    var lon = g[0] / 1e7, lat = g[1] / 1e7
    for _ in 0..<6 {
        func sted(_ a: Double, _ b: Double) -> Maaling { return p.maaling(lon: a, lat: b, feil: 0, tid: 0) }
        let m = sted(lon, lat), o = sted(lon + 1e-5, lat), a = sted(lon, lat + 1e-5)
        let ox = (o.x - m.x) / 1e-5, oy = (o.y - m.y) / 1e-5, ax = (a.x - m.x) / 1e-5, ay = (a.y - m.y) / 1e-5
        let n = ox * ay - ax * oy, u = x - m.x, v = y - m.y
        lon += (u * ay - v * ax) / n
        lat += (v * ox - u * oy) / n
    }
    return (lon, lat)
}

/// En oppdiktet verden der prøven styrer tiden.
@MainActor
final class Proveverden: Verden {
    var naa: Int64 = 1_800_000_000_000
    var varsler: [Varsel] = []
    var kraftig = false
    var braak = false
    var gpsPaa = false
    var svar: [(Nettsvar?)] = [] // de neste svarene fra nettet
    var spurte: [String] = []
    var sendte: [Data?] = []
    var maaSpoerre = false
    var hinder: Hinder?
    var okter: [String] = []
    var turer: [Tur] = []
    var iTrening: [String] = [] // det som virkelig ligger i Helse
    var helse = "ja" // ja, feil, feil1 (bare første gang), ikkeLov, aldri, sen (ligger der, men svaret mangler) eller blind (svarer ikke på om den ligger der)
    var frister: [CheckedContinuation<Void, Never>] = [] // de som venter på en frist i prøven
    var svarer: [CheckedContinuation<Void, Never>] = [] // de som venter på Helse

    func vent(_ ms: Int64) async {
        if ms == Klokke.lagrefrist { await withCheckedContinuation { frister.append($0) } } else { await Task.yield() }
    }
    func fristUte() { let f = frister; frister = []; f.forEach { $0.resume() } }
    func svar(_ hva: String) { helse = hva; let s = svarer; svarer = []; s.forEach { $0.resume() } }
    func hent(_ sti: String, _ innhold: Data?) async -> Nettsvar? {
        spurte.append(sti)
        sendte.append(innhold)
        await Task.yield()
        return svar.isEmpty ? nil : svar.removeFirst()
    }
    var gjentatt: [Varsel] = []
    var fortsett: () -> Bool = { true }
    func varsle(_ v: Varsel, kraftig: Bool, igjen: Bool, fortsett: @escaping @MainActor () -> Bool) {
        if igjen { gjentatt.append(v) } else { varsler.append(v) }
        self.kraftig = kraftig
        self.fortsett = fortsett
        braak = true
    }
    func stille() { braak = false }
    func gps(_ paa: Bool) { gpsPaa = paa }
    func spoer() async { maaSpoerre = false }
    var merker: [String] = [] // merket på hver økt
    func startOkt(_ tur: String, _ fra: Int64, videre: Bool) { okter.append(videre ? "videre" : "start"); merker.append(tur) }
    func stoppOkt() { okter.append("stopp") }
    func finnes(_ tur: String) async -> Bool? { await Task.yield(); return helse == "blind" ? nil : iTrening.contains(tur) }
    func skriv(_ tur: Tur) async -> Lagresvar {
        turer.append(tur)
        if helse == "sen" { iTrening.append(tur.id) }
        let sen = helse == "sen"
        if helse == "aldri" || sen { await withCheckedContinuation { svarer.append($0) } } else { await Task.yield() }
        if sen { return helse == "feil" ? .feil : .lagret }
        if helse == "feil1" { helse = "ja"; return .feil }
        if helse == "feil" { return .feil }
        if helse == "ikkeLov" { return .ikkeLov }
        iTrening.append(tur.id)
        return .lagret
    }
    func kastOkt() { okter.append("kast") }
    var puls: Int? { return 151 }
    var spurtePuls = false
    func spoerPuls() async { spurtePuls = true }

    func json(_ tekst: String, _ status: Int = 200) { svar.append(Nettsvar(status: status, data: Data(tekst.utf8))) }
}

/// Venter til noe er sant. Alt i appen går på den samme tråden, så noen få runder holder.
@MainActor
func ventTil(_ sant: () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if sant() { return true }
        await Task.yield()
    }
    return false
}

/// En klokke med en løype, og en løper som kan gå rundt med den.
@MainActor
final class Proveloper {
    let verden = Proveverden()
    let mappe: URL
    var klokke: Klokke
    let g: [Double]
    var x = 0.0, y = 0.0
    var feil = 5.0

    init(_ json: Data? = nil, _ alt: Data? = nil, b: Double = 416, h: Double = 496) async throws {
        let q = try okk()
        let j = json ?? q.json
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent("okart-\(UUID().uuidString)")
        struct G: Decodable { let g: [Double] }
        g = try JSONDecoder().decode(G.self, from: j).g
        let lager = Lager(mappe)
        let p = try Pakke(json: j)
        _ = lager.legg(j, p, "billett")
        if let a = alt ?? (json == nil ? q.alt : nil) { _ = lager.leggKart(p.id, a) }
        klokke = Klokke(verden, lager, bredde: b, hoyde: h)
        klokke.apne(p.id)
        klokke.lest()
        x = p.steder[0].x
        y = p.steder[0].y
    }

    var p: Pakke { return klokke.pakke! }

    /// Appen stopper, og blir åpnet igjen.
    func omstart(etter ms: Int64) {
        klokke.lagreLopet()
        verden.naa += ms
        klokke = Klokke(verden, Lager(mappe), bredde: klokke.bredde, hoyde: klokke.hoyde)
    }

    func sekund(gps: Bool = true) {
        verden.naa += 1000
        if gps {
            let q = grader(g, x, y)
            klokke.maaling(lon: q.lon, lat: q.lat, feil: feil, tid: verden.naa)
        }
        klokke.tikk()
    }

    func staa(_ sekunder: Int, gps: Bool = true) { for _ in 0..<sekunder { sekund(gps: gps) } }

    /// Går rett til et sted, tre meter i sekundet.
    func gaa(_ til: (Double, Double), fart: Double = 3, gps: Bool = true) {
        while true {
            let dx = til.0 - x, dy = til.1 - y, d = (dx * dx + dy * dy).squareRoot()
            if d <= fart { x = til.0; y = til.1; sekund(gps: gps); return }
            x += dx / d * fart
            y += dy / d * fart
            sekund(gps: gps)
        }
    }

    func gaa(til i: Int) { gaa((p.steder[i].x, p.steder[i].y)); staa(5) }

    func start() { staa(3); klokke.begynn() }

    /// Tar post 1, avslutter og sier ja til Trening.
    func lopOgLagre(_ helse: String) {
        start()
        gaa(til: 1)
        staa(6)
        klokke.aapneValg()
        klokke.velg(.avslutt)
        verden.naa += 800
        klokke.ja()
        klokke.ferdigLest()
        verden.helse = helse
        klokke.lagreTuren()
    }
}

import Foundation
import XCTest
@testable import Kjerne

/// Det øverste i prosjektet, fire mapper over denne filen.
let ROT = (0..<4).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }

func lesTekst(_ fil: String) throws -> String { try String(contentsOf: ROT.appendingPathComponent(fil), encoding: .utf8) }

func felles(_ fil: String) throws -> Json {
    guard let j = Json(try lesTekst("felles/" + fil)) else { throw UgyldigJson() }
    return j
}

extension Json {
    /// {"a": 1} til Json.
    static func av(_ felt: (String, Json)...) -> Json { .objekt(felt.map { .init(navn: $0.0, verdi: $0.1) }) }

    /// Det samme objektet med et felt byttet. nil tar feltet bort.
    func med(_ navn: String, _ verdi: Json?) -> Json {
        guard case .objekt(let f) = self else { return self }
        guard let verdi else { return .objekt(f.filter { $0.navn != navn }) }
        return .objekt(f.contains { $0.navn == navn } ? f.map { $0.navn == navn ? .init(navn: navn, verdi: verdi) : $0 } : f + [.init(navn: navn, verdi: verdi)])
    }

    var navn: [String] {
        guard case .objekt(let f) = self else { return [] }
        return f.map(\.navn)
    }

    var liste: [Json] { somListe ?? [] }

    var ord: String? {
        guard case .tekst(let t) = self else { return nil }
        return t
    }
}

/// En telefon som bare skriver ned det løpet ber om.
final class ProveVerden: Verden {
    var klokke: Int64 = 1_766_660_400_000
    var stengtMed: String?
    var gir = true
    var signaler: [String] = []
    var varsler: [String] = []
    var sendt: [(hva: String, data: Json)] = []
    var slutt: [Bool] = []
    let ord: Ord

    init() throws { ord = Ord(try lesTekst("felles/tekster/nb.json")) }

    func naa() -> Int64 { klokke }
    func stengt() -> String? { stengtMed }
    func folg(_ lop: Lop) -> Bool { gir }
    func slipp(_ lop: Lop, ferdig: Bool) { slutt.append(ferdig) }
    func signal(_ navn: String, _ lop: Lop, _ i: Int?) {
        signaler.append(navn)
        if let v = ord.varsel(navn, lop, i) { varsler.append("\(v.tittel) / \(v.tekst)") }
    }
    func send(_ hva: String, _ data: Json) { sendt.append((hva, data)) }

    var hendelser: [String] { sendt.filter { $0.hva == "lop.hendelse" }.map { "\($0.data["hva"]?.ord ?? "") \($0.data["i"]?.somHeltall ?? -9)" } }
}

/// Løpene i en egen mappe, og en telefon som later som.
class LopProve: XCTestCase {
    let ID = "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64"
    var bro = Json.null
    var mappe = URL(fileURLWithPath: "/")
    var verden: ProveVerden!
    var lopene: Lopene!

    override func setUpWithError() throws {
        bro = try felles("bro/bro.json")
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        verden = try ProveVerden()
        nyApp()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: mappe) }

    /// Appen er stoppet av telefonen, og starter på nytt med bare det som er lagret.
    func nyApp() { lopene = Lopene(Lager(mappe), verden) }

    var filer: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: mappe.path)) ?? []).sorted() }

    func kall(_ hva: String) throws -> Json { try XCTUnwrap(bro["kall"]?.liste.first { $0["hva"]?.ord == hva }) }

    var startData: Json { get throws { try XCTUnwrap(kall("lop.start")["send"]?["data"]) } }

    @discardableResult
    func start(_ endre: (Json) -> Json = { $0 }) throws -> Json { try lopene.kall("lop.start", endre(startData)) }

    @discardableResult
    func be(_ hva: String, _ felt: (String, Json)...) throws -> Json { try lopene.kall(hva, .objekt([.init(navn: "id", verdi: .tekst(ID))] + felt.map { .init(navn: $0.0, verdi: $0.1) })) }

    func nei(_ feil: String, _ f: () throws -> Json, line: UInt = #line) {
        XCTAssertThrowsError(try f(), line: line) { XCTAssertEqual($0 as? Nei, Nei(feil: feil), line: line) }
    }

    /// Har svaret de samme feltene, av samme slag, som eksemplet? Bare det avtalen sier kan være tomt, kan være tomt.
    func lik(_ eksempel: Json, _ svar: Json?, _ sted: String, line: UInt = #line) {
        let navn = sted.split(separator: ".").last.map(String.init) ?? ""
        if ["slutt", "hendt", "gps", "feil", "m", "hvem"].contains(navn), svar == nil || svar == .null || eksempel == .null { return }
        switch (eksempel, svar) {
        case (.objekt(let f), .objekt?):
            if ["side", "tatt"].contains(navn) { return }
            for q in f { lik(q.verdi, svar?[q.navn], "\(sted).\(q.navn)", line: line) }
        case (.liste(let a), .liste(let b)?):
            if case .objekt? = a.first, let forste = b.first { lik(a[0], forste, "\(sted).0", line: line) }
        case (.tall, .tall?), (.tekst, .tekst?), (.bool, .bool?), (.null, .null?): break
        default: XCTFail("\(sted) skal være som \(eksempel.utskrift.prefix(60)), men er \(svar?.utskrift.prefix(60) ?? "borte")", line: line)
        }
    }
}

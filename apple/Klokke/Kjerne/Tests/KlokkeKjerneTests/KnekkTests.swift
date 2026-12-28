import Foundation
import XCTest
@testable import KlokkeKjerne
@testable import OkartRegler

@MainActor
final class KnekkTests: XCTestCase {
    /// Hentet som en vanlig løype, med kartet, og løpt fra start til mål. Den første utgaven av prøven kjørte på appen fra før feltene k, kl og po fantes.
    func testPakkerMedKnekkOgPoengKanHentesOgLopes() async throws {
        for (fil, felt) in [("knekk", ["k", "kl"]), ("poeng", ["po"])] {
            let q = try okk("pakke/eksempler/\(fil)-apple.okk")
            let d = try XCTUnwrap(JSONSerialization.jsonObject(with: q.json) as? [String: Any])
            for f in felt { XCTAssertNotNil(d[f], f) }
            let p = try Pakke(json: q.json)
            XCTAssertEqual(p.antallPoster, 3)
            let kart = try XCTUnwrap(Kartfil(q.alt, p))
            for (nr, b) in p.bilder.enumerated() { for (i, n) in b.l.enumerated() { XCTAssertEqual(kart.rute(nr, i)?.count ?? 0, n) } }
            let l = try await Proveloper(q.json, q.alt)
            let hentet = await ventTil { l.klokke.kartfil != nil }
            XCTAssertTrue(hentet)
            l.start()
            for i in 1..<p.steder.count { l.gaa(til: i); l.staa(6) }
            XCTAssertTrue(l.klokke.iMaal, fil)
            XCTAssertEqual(l.klokke.tatte, 3, fil)
            XCTAssertEqual(l.verden.varsler, [.start, .post, .post, .post, .maal], fil) // knekken er aldri med i reglene
        }
    }
}

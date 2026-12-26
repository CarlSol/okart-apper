import XCTest
@testable import KlokkeKjerne

/// Veien tilbake skal bare føre løperen dit hun selv har gått.
final class VeienTests: XCTestCase {
    private var tid: Int64 = 0

    private func langs(_ steder: [(Double, Double)], hull: Set<Int> = []) -> [Sporpunkt] {
        var ut: [Sporpunkt] = []
        for (k, til) in steder.enumerated() {
            guard let fra = ut.last else { ut.append(Sporpunkt(x: til.0, y: til.1, tid: 0)); continue }
            let dx = til.0 - fra.x, dy = til.1 - fra.y, d = (dx * dx + dy * dy).squareRoot(), n = hull.contains(k) ? 1 : max(1, Int(d / 3))
            for i in 1...n { tid += 1000; ut.append(Sporpunkt(x: fra.x + dx * Double(i) / Double(n), y: fra.y + dy * Double(i) / Double(n), tid: tid, hull: hull.contains(k))) }
        }
        return ut
    }

    private func gaa(_ v: inout Veien, _ steder: [(Double, Double)], hver: (Veien) -> Void = { _ in }) {
        for p in langs([(v.her.x, v.her.y)] + steder).dropFirst() { v.gikk(p, feil: 5); hver(v) }
    }

    func testLoperenFolgerSporetTilbakeTilMalet() throws {
        let spor = langs([(0, 0), (100, 0), (100, 100), (200, 100)])
        var v = try XCTUnwrap(Veien(spor, til: 0))
        XCTAssertEqual(v.igjen, 300, accuracy: 1)
        var forrige = v.igjen
        gaa(&v, [(100, 100), (100, 0)]) { XCTAssertLessThanOrEqual($0.igjen, forrige + 1); forrige = $0.igjen; XCTAssertFalse($0.feilVei) }
        XCTAssertEqual(v.igjen, 100, accuracy: 15)
        gaa(&v, [(10, 0)])
        XCTAssertTrue(v.erFramme)
    }

    func testVeienErAldriEtStedLoperenIkkeHarGatt() throws {
        // en stor sløyfe som kommer tilbake 15 meter fra seg selv. Det korteste er rett over, men der har ingen gått
        let spor = langs([(0, 0), (200, 0), (200, 150), (15, 150), (15, 15)])
        var v = try XCTUnwrap(Veien(spor, til: 0))
        XCTAssertGreaterThan(v.igjen, 600)
        func prov(_ v: Veien) {
            for p in v.linje { XCTAssertTrue(spor.contains(p) || p == v.her || v.linje.contains(p)) }
            XCTAssertTrue(spor.contains(v.mot()) || v.mot().tid > spor.last!.tid)
        }
        prov(v)
        gaa(&v, [(15, 100)]) { prov($0) }
        XCTAssertEqual(v.igjen, 600 - 50 - 15 + 50, accuracy: 60)
        XCTAssertEqual(v.mot().x, 15, accuracy: 0.1) // videre bakover langs den samme siden
        XCTAssertGreaterThan(v.mot().y, 100)
    }

    func testGarLoperenFeilFarHunVeteDetOgSporetErFortsattHelt() throws {
        let spor = langs([(0, 0), (150, 0)])
        var v = try XCTUnwrap(Veien(spor, til: 0))
        gaa(&v, [(100, 0)])
        XCTAssertFalse(v.feilVei)
        gaa(&v, [(100, 60)]) // ut av sporet
        XCTAssertTrue(v.feilVei)
        XCTAssertEqual(v.igjen, 160, accuracy: 25)
        XCTAssertLessThan(v.mot().y, 60) // samme vei tilbake som hun kom
        XCTAssertEqual(v.mot().x, 100, accuracy: 1)
        gaa(&v, [(100, 0), (50, 0)])
        XCTAssertFalse(v.feilVei)
        XCTAssertEqual(v.igjen, 50, accuracy: 15)
    }

    func testFolgerHunEnEldreDelAvSporetHopperVeienDit() throws {
        let spor = langs([(0, 0), (300, 0), (300, 200), (150, 200)])
        var v = try XCTUnwrap(Veien(spor, til: 0))
        gaa(&v, [(150, 2)]) // rett ned til den gamle delen, der hun ikke har gått før
        XCTAssertGreaterThan(v.igjen, 500)
        gaa(&v, [(100, 2)])
        XCTAssertEqual(v.igjen, 100, accuracy: 15)
        XCTAssertFalse(v.feilVei)
    }

    func testAKrysseSporetFlytterIngenting() throws {
        let spor = langs([(0, 0), (300, 0), (300, 100), (150, 100)])
        var v = try XCTUnwrap(Veien(spor, til: 0))
        gaa(&v, [(150, -100)]) // rett over den gamle delen
        XCTAssertGreaterThan(v.igjen, 600)
    }

    func testDerGpsenVarBorteErDetIngenPil() throws {
        let spor = langs([(0, 0), (100, 0), (200, 0), (260, 0)], hull: [2])
        var v = try XCTUnwrap(Veien(spor, til: 0))
        XCTAssertFalse(v.hullForan)
        XCTAssertEqual(v.mot(300).x, 200, accuracy: 0.1) // pila peker aldri forbi hullet
        gaa(&v, [(205, 0)])
        XCTAssertTrue(v.hullForan)
        gaa(&v, [(150, 30)]) { XCTAssertTrue($0.hullForan); XCTAssertFalse($0.feilVei) }
        gaa(&v, [(98, 5)])
        XCTAssertFalse(v.hullForan)
        XCTAssertEqual(v.igjen, 98, accuracy: 15)
    }

    func testAStaStilleGirIkkeFeilVei() throws {
        var v = try XCTUnwrap(Veien(langs([(0, 0), (200, 0)]), til: 0))
        for i in 0..<120 { v.gikk(Sporpunkt(x: 200 + 6 * Double(i % 3 - 1), y: 5 * Double(i % 2), tid: 500_000 + Int64(i) * 1000), feil: 8) }
        XCTAssertFalse(v.feilVei)
        XCTAssertEqual(v.igjen, 200, accuracy: 30)
    }

    func testUtenSporErDetIngenVei() {
        XCTAssertNil(Veien([], til: 0))
        XCTAssertNil(Veien(langs([(0, 0)]), til: 0))
        XCTAssertNil(Veien(langs([(0, 0), (50, 0)]), til: 99))
    }
}

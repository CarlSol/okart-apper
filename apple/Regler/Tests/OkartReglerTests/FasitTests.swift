import XCTest
@testable import OkartRegler

/// Alle appene må svare likt med fasiten.
final class FasitTests: XCTestCase {
    private func prov(_ alle: [Lop], minst: Int) throws {
        XCTAssertGreaterThanOrEqual(alle.count, minst)
        for l in alle {
            var lop = try l.begynt()
            let svar = try spill(&lop, l.maalinger, l.trykk ?? [])
            XCTAssertEqual(svar, l.rett, l.navn)
        }
    }

    func testAlleLopeneGirSammeSvar() throws {
        try prov(les(Fasit.self, "fasit/fasit.json").lop, minst: 122)
    }

    func testLopeneMedKnappetrykkGirSammeSvar() throws {
        try prov(les(Fasit.self, "fasit/fasit.json").medtrykk, minst: 14)
    }
}

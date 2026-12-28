import XCTest
@testable import Kjerne

/// De samme sakene som VidereTest.kt i android/.
final class VidereTests: XCTestCase {
    /// En løper rett nordover. Posten tas når sekund er 0. fart er meter i sekundet for hvert sekund.
    private struct Loper {
        var v = Videre(), meter = 0.0
        let fart: (Int) -> Double
        init(_ fart: @escaping (Int) -> Double) { self.fart = fart }

        mutating func til(_ sekund: Int) { v.sted(lon: -27, lat: 65 + meter / 111_320, ms: Int64(sekund) * 1000) }

        mutating func gaa(_ fra: Int, _ til: Int) {
            for s in fra...til {
                self.til(s)
                if s < til { meter += fart(s) }
            }
        }
    }

    func testDenSomLoperVidereHorerIngentingMerEnn15MeterFraPosten() throws {
        for fart in [3.0, 4, 5, 6] {
            var l = Loper { _ in fart }
            l.gaa(-5, 0)
            l.v.begynn()
            XCTAssertEqual(Double(try XCTUnwrap(l.v.igjen(0))), 15 / fart * 1000, accuracy: 30)
            l.meter += fart
            l.til(1)
            XCTAssertEqual(Double(try XCTUnwrap(l.v.igjen(1400))), 15 / fart * 1000 - 1400, accuracy: 30, "ett sekund etter")
            XCTAssertFalse(l.v.staar)
        }
    }

    func testDenSomErLangtUnnaSkalHaDetStilleNaa() {
        var l = Loper { _ in 8 }
        l.gaa(-3, 0)
        l.v.begynn()
        l.meter += 16
        l.til(2)
        XCTAssertEqual(l.v.igjen(2000), 0)
    }

    func testDenSomStaarFaarVarseletEnGangTilMenIkkeDenSomLoperVidere() throws {
        var staar = Loper { $0 < 0 ? 3 : 0 }
        staar.gaa(-5, 0)
        staar.v.begynn()
        staar.gaa(1, 4)
        XCTAssertTrue(staar.v.staar)
        XCTAssertGreaterThan(try XCTUnwrap(staar.v.igjen(4000)), 5000)
        var videre = Loper { $0 < 0 ? 5 : $0 < 2 ? 0.5 : 4 }
        videre.gaa(-5, 0)
        videre.v.begynn()
        videre.gaa(1, 4)
        XCTAssertFalse(videre.v.staar)
    }

    func testUtenPosisjonVetViIngenting() {
        var v = Videre()
        v.begynn()
        XCTAssertNil(v.igjen(0))
        XCTAssertFalse(v.staar)
    }
}

import XCTest
@testable import Kjerne

final class JsonTests: XCTestCase {
    func testAltKommerTilbakeHeltLikt() {
        for t in [#"{"b":1,"a":[1.50,-2e-3,0,12345678901234567890],"å":"æ\"\\ø","tom":{},"n":null,"ja":true,"nei":false}"#, "[]", "\"x\"", "0", "[[],{}]"] {
            XCTAssertEqual(Json(t)?.utskrift, t)
        }
        XCTAssertEqual(Json(" { \"a\" : [ 1 , 2 ] }\n")?.utskrift, #"{"a":[1,2]}"#)
    }

    func testTegn() {
        XCTAssertEqual(Json(#""\u00e5\n\t\/ \ud83d\ude00 \ud83d x""#), .tekst("å\n\t/ 😀 \u{fffd} x"))
        XCTAssertEqual(Json.tekst("\u{2028}\u{1}").utskrift, #""\u2028\u0001""#)
        XCTAssertEqual(Json("{\"a\":\"\(String(repeating: "é", count: 1000))\"}")?["a"], .tekst(String(repeating: "é", count: 1000)))
    }

    func testDetSomErGaltBlirNei() {
        for t in ["", "{", "[1,]", "{\"a\":1,}", "{a:1}", "01", "1.", "+1", "NaN", "tru", "'x'", "\"\n\"", #""\x""#, #""\u12""#, #""\u+123""#, "[1] 2", "\"x", String(repeating: "[", count: 5000)] {
            XCTAssertNil(Json(t), t)
        }
    }

    func testTall() throws {
        let j = try XCTUnwrap(Json(#"{"a":1766660400000,"b":12.0,"c":1.5,"d":"1","e":null,"f":1e30}"#))
        XCTAssertEqual(try j.hentHeltall("a"), 1_766_660_400_000)
        XCTAssertEqual(try j.hentPlass("b"), 12)
        for galt in ["c", "d", "e", "f", "finnes-ikke"] { XCTAssertThrowsError(try j.hentHeltall(galt), galt) }
        XCTAssertNil(try j.valgfrittHeltall("e"))
        XCTAssertThrowsError(try j.valgfrittHeltall("d"))
        XCTAssertEqual(Json.nr(Double.nan), .null)
    }
}

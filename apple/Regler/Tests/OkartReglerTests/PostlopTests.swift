import Foundation
import XCTest
@testable import OkartRegler

/// felles/plass/plass.json
private struct Utsnittene: Decodable {
    struct Utsnitt: Decodable {
        let navn: String
        let g: [Double]
        let punkter: [[Double]] // lengdegrad, breddegrad, x og y
    }

    let steder: [Utsnitt]
}

/// Det fasiten ikke prøver: å fortsette et løp, spørsmålet før «Jeg er ved posten», trykk som kommer for sent, og løyper som ikke er hele.
final class PostlopTests: XCTestCase {
    private let steder = [
        Sted(slag: .start, kode: 0, x: 300, y: 400),
        Sted(slag: .post, kode: 31, x: 380, y: 400),
        Sted(slag: .post, kode: 32, x: 380, y: 338),
        Sted(slag: .post, kode: 33, x: 442, y: 338),
        Sted(slag: .maal, kode: 0, x: 442, y: 400),
    ]

    private func loype() throws -> Loype {
        return try XCTUnwrap(Loype(rekke: true, steder: steder, regler: les(Regler.self, "fasit/regler.json")))
    }

    private func begynt() throws -> Postlop {
        var lop = Postlop(try loype())
        lop.begynn(0)
        return lop
    }

    /// Løperen står ved post i, med én måling i sekundet.
    private func staar(_ i: Int, _ sekunder: ClosedRange<Int64>) -> [Maaling] {
        return sekunder.map { Maaling(x: steder[i].x, y: steder[i].y, feil: 5, tid: $0 * 1000) }
    }

    private func fasit(_ navn: String) throws -> Lop {
        let alle = try les(Fasit.self, "fasit/fasit.json").lop
        return try XCTUnwrap(alle.first(where: { $0.navn == navn }))
    }

    func testLopetFortsetterDerDetVarNarAppenHarStoppet() throws {
        let l = try fasit("god GPS 1")
        for k in 0..<(l.svar.count - 1) {
            let stopp = l.svar[k].tid + 3000
            var gammel = try l.begynt()
            XCTAssertEqual(try spill(&gammel, l.maalinger.filter { $0.tid <= stopp }), Array(l.rett.prefix(k + 1)))
            let lagret = try JSONEncoder().encode(gammel.tilstand)
            let loype = try XCTUnwrap(Loype(rekke: true, steder: l.loype.p, regler: l.r))
            var ny = Postlop(loype, fra: try JSONDecoder().decode(Tilstand.self, from: lagret))
            XCTAssertEqual(ny.tilstand, gammel.tilstand)
            XCTAssertEqual(ny.neste, k + 2)
            XCTAssertEqual(try spill(&ny, l.maalinger.filter { $0.tid > stopp }), Array(l.rett.dropFirst(k + 1)))
            XCTAssertEqual(ny.tilstand.tatt.count, l.svar.count)
            XCTAssertEqual(ny.tilstand.start, 0)
            XCTAssertEqual(ny.tilstand.slutt, ny.tilstand.tatt[4]?.tid)
        }
    }

    func testDetForDenSistePostenTellerHellerIkkeNarAppenHarStartetPaNytt() throws {
        var tatt = try begynt()
        tatt.knapp(1, 60_000, nil)
        var a = Postlop(try loype(), fra: tatt.tilstand)
        XCTAssertEqual(try spill(&a, staar(2, 50...70)), ["62000 post 2"])
        var hoppet = try begynt()
        hoppet.hoppOver(1, 60_000)
        var b = Postlop(try loype(), fra: hoppet.tilstand)
        XCTAssertEqual(try spill(&b, staar(2, 50...70)), ["52000 post 2"])
    }

    func testTilstandenHarSammeFormSomPaNettsiden() throws {
        let tekst = #"{"hjelp":[5000],"hull":[[1000,20000]],"start":0,"tatt":{"1":{"feil":5,"hvordan":"gps","m":3,"tid":60000},"2":{"hvordan":"hoppet","tid":90000}}}"#
        let t = try JSONDecoder().decode(Tilstand.self, from: Data(tekst.utf8))
        XCTAssertEqual(t.tatt[1], Tatt(tid: 60_000, hvordan: .gps, m: 3, feil: 5))
        XCTAssertEqual(t.tatt[2], Tatt(tid: 90_000, hvordan: .hoppet, m: nil, feil: nil))
        XCTAssertNil(t.slutt)
        let skriver = JSONEncoder()
        skriver.outputFormatting = .sortedKeys
        XCTAssertEqual(String(decoding: try skriver.encode(t), as: UTF8.self), tekst)
        let medNull = tekst.replacingOccurrences(of: #""start":0"#, with: #""start":0,"slutt":null"#) // slik nettsiden skriver det
        XCTAssertEqual(try JSONDecoder().decode(Tilstand.self, from: Data(medNull.utf8)), t)
    }

    func testEtFerdigLopFortsetterIkke() throws {
        var lop = try begynt()
        let foer = lop.tilstand
        lop.knapp(1, 10_000, nil)
        lop.hjelp(12_000)
        XCTAssertEqual(foer.tatt, [:])
        XCTAssertEqual(lop.tilstand.tatt, [1: Tatt(tid: 10_000, hvordan: .knapp, m: nil, feil: nil)])
        lop.avslutt(20_000)
        lop.avslutt(30_000)
        lop.hjelp(31_000)
        XCTAssertEqual(lop.tilstand.slutt, 20_000)
        XCTAssertEqual(lop.tilstand.hjelp, [12_000])
        var ny = Postlop(try loype(), fra: lop.tilstand)
        XCTAssertEqual(try spill(&ny, staar(2, 40...50)), [])
        XCTAssertEqual(ny.tilstand, lop.tilstand)
    }

    func testTideneKanVaereMillisekunderSiden1970() throws {
        let l = try fasit("korte hopp i GPS-en 3")
        let start: Int64 = 1_700_000_000_000
        var lop = try l.begynt(start)
        let flyttet = l.maalinger.map { Maaling(x: $0.x, y: $0.y, feil: $0.feil, tid: $0.tid + start) }
        XCTAssertEqual(try spill(&lop, flyttet), l.svar.map { "\($0.tid + start) \($0.hva) \($0.i)" })
        XCTAssertEqual(lop.tilstand.hull.count, 1)
        XCTAssertEqual(lop.tilstand.hull.first?.last, start + 61_838)
    }

    func testAppenSpoerNaarGpsenIkkeErEnig() throws {
        let lop = try begynt()
        let x = steder[1].x
        let y = steder[1].y
        XCTAssertEqual(lop.tviler(1, nil), .uten)
        XCTAssertEqual(lop.tviler(1, Maaling(x: x, y: y, feil: 25.1, tid: 0)), .uten)
        XCTAssertEqual(lop.tviler(1, Maaling(x: x, y: y, feil: .nan, tid: 0)), .uten)
        XCTAssertEqual(lop.tviler(1, Maaling(x: x, y: y, feil: -1, tid: 0)), .uten)
        XCTAssertEqual(lop.tviler(1, Maaling(x: x, y: y, feil: 25, tid: 0)), .nei)
        XCTAssertEqual(lop.tviler(1, Maaling(x: x, y: y + 37.7, feil: 8, tid: 0)), .nei) // 25 + 1,6 · 8 = 37,8
        XCTAssertEqual(lop.tviler(1, Maaling(x: x, y: y + 37.9, feil: 8, tid: 0)), .langt)
    }

    func testEtTrykkSomKommerEtterAtGpsenTokPostenEndrerIngenting() throws {
        var lop = try begynt()
        XCTAssertEqual(try spill(&lop, staar(1, 1...5)), ["3000 post 1"])
        let foer = lop.tilstand
        XCTAssertNil(lop.knapp(1, 6000, nil))
        lop.hoppOver(1, 6000)
        for i in [-1, 0, 4, 99] { // starten, målet før alt er tatt, og plasser som ikke finnes
            XCTAssertNil(lop.knapp(i, 6000, nil))
            lop.hoppOver(i, 6000)
        }
        XCTAssertEqual(lop.tilstand, foer)
        lop.hoppOver(2, 7000)
        XCTAssertNil(lop.knapp(2, 8000, nil))
        XCTAssertNotNil(lop.knapp(3, 9000, nil))
        XCTAssertEqual(lop.knapp(4, 10_000, nil), Hendelse(hva: .maal, i: 4, tid: 10_000))
        XCTAssertNil(lop.knapp(4, 11_000, nil))
        XCTAssertEqual(lop.tilstand.slutt, 10_000)
        var ikkeBegynt = Postlop(try loype())
        XCTAssertNil(ikkeBegynt.knapp(1, 1000, nil))
    }

    func testResultatetFarMedHvorLangtUnnaTelefonenMenteLoperenVar() throws {
        var lop = try begynt()
        let post = steder[1]
        lop.knapp(1, 1000, Maaling(x: post.x + 18.4, y: post.y, feil: 40.6, tid: 1000)) // for grov til å brukes av reglene, men løperen skal få vite det
        XCTAssertEqual(lop.tilstand.tatt[1], Tatt(tid: 1000, hvordan: .knapp, m: 18, feil: 41))
        lop.knapp(2, 2000, Maaling(x: post.x, y: post.y, feil: .nan, tid: 2000))
        XCTAssertEqual(lop.tilstand.tatt[2], Tatt(tid: 2000, hvordan: .knapp, m: nil, feil: nil))
    }

    func testMalingerUtenEtEkteStedEllerEnEkteFeilBrukesIkke() throws {
        let x = steder[1].x
        let y = steder[1].y
        let darlige: [[Double]] = [[x, y, .nan], [x, y, -1], [x, y, .infinity], [.nan, y, 5], [x, .nan, 5]]
        for d in darlige {
            var lop = try begynt()
            let malinger = (1...10).map { (s: Int64) in Maaling(x: d[0], y: d[1], feil: d[2], tid: s * 1000) }
            XCTAssertEqual(try spill(&lop, malinger), [])
            XCTAssertEqual(lop.nye, [])
            XCTAssertEqual(try spill(&lop, staar(1, 11...15)), ["13000 post 1"]) // og de ødelegger ikke for dem som kommer etterpå
        }
    }

    func testAlleMalingeneViTrorPaKommerTilSporetEnGang() throws {
        let l = try fasit("GPS-en flytter seg til et nytt sted og blir der")
        var lop = try l.begynt()
        var spor: [Int64] = []
        var flest = 0
        for m in l.maalinger {
            _ = lop.maaling(m)
            spor.append(contentsOf: lop.nye.map { $0.tid })
            flest = max(flest, lop.nye.count)
        }
        XCTAssertEqual(spor, Array(Set(spor)).sorted())
        XCTAssertEqual(spor.last, l.maalinger.last?.tid)
        XCTAssertGreaterThan(flest, 3)
    }

    func testEnLoypeSomIkkeErHelKanIkkeBrukes() throws {
        let tall = try les([String: Double].self, "fasit/regler.json")
        XCTAssertEqual(tall.count, 16)
        for navn in tall.keys {
            var mangler = tall
            mangler[navn] = nil
            let tekst = try JSONEncoder().encode(mangler)
            XCTAssertThrowsError(try JSONDecoder().decode(Regler.self, from: tekst), navn)
        }
        var likt = tall
        likt["darlig"] = tall["bra"]
        let regler = try JSONDecoder().decode(Regler.self, from: JSONEncoder().encode(likt))
        XCTAssertNil(Loype(rekke: true, steder: steder, regler: regler))
        XCTAssertNil(Loype(rekke: true, steder: Array(steder.prefix(1)), regler: try les(Regler.self, "fasit/regler.json")))
        XCTAssertEqual(try JSONDecoder().decode(Sted.self, from: Data(#"[1, 31, 3800, 4005, "Stein, vest for", "a|b"]"#.utf8)), Sted(slag: .post, kode: 31, x: 380, y: 400.5))
        for feil in ["[3, 0, 1, 2]", "[1, 34, 1]", #"[1, 34, "x", 2]"#] {
            XCTAssertThrowsError(try JSONDecoder().decode(Sted.self, from: Data(feil.utf8)), feil)
        }
    }

    func testGpsBlirTilPlassIUtsnittetMedUnder10CentimeterFeil() throws {
        let alle = try les(Utsnittene.self, "plass/plass.json").steder
        XCTAssertGreaterThanOrEqual(alle.count, 3)
        for sted in alle {
            let plass = try XCTUnwrap(Plass(sted.g))
            XCTAssertNil(Plass(Array(sted.g.dropFirst())))
            for q in sted.punkter {
                let m = plass.maaling(lon: q[0], lat: q[1], feil: 4, tid: 7000)
                XCTAssertLessThan(langt(m, Maaling(x: q[2], y: q[3], feil: 0, tid: 0)), 0.1, "\(sted.navn): \(q)")
                XCTAssertEqual(m.feil, 4)
                XCTAssertEqual(m.tid, 7000)
            }
        }
    }
}

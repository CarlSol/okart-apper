import XCTest
@testable import Kjerne

final class VarslingTests: XCTestCase {
    private let alle = ["start", "post", "mål", "feil", "borte"]
    private func v(_ navn: String, _ s: Styrke = .kraftig) throws -> Varsling { try XCTUnwrap(Varsling.av(navn, s), navn) }

    /// Den gjennomsnittlige styrken i lyden, i desibel under det høyeste filen kan gi.
    private func db(_ lyd: [Double]) -> Double {
        let hores = lyd.filter { $0 != 0 }
        return 10 * log10(hores.reduce(0) { $0 + $1 * $1 } / Double(hores.count))
    }

    /// Løperen skal ikke høre posten når hen er på vei til den neste.
    func testVarseletVedEnPostErFerdigPaaTreSekunder() throws {
        for navn in ["post", "feil"] {
            let q = try v(navn), ristet = q.rist.reduce(0) { $0 + $1.ms }
            XCTAssertLessThan(q.ms, 3000, navn)
            XCTAssertEqual(q.runder, 1, navn)
            XCTAssertGreaterThan(try XCTUnwrap(q.igjen), q.ms + 1000, "Det er stille en stund før det kommer igjen")
            XCTAssertGreaterThan(Double(ristet), Double(q.ms) * 0.8, "\(navn) rister bare \(ristet) ms")
        }
        XCTAssertTrue((9000...10_500).contains(try v("mål").ms))
        XCTAssertNil(try v("mål").igjen)
        XCTAssertEqual(try v("start").runder, 1)
        XCTAssertNil(try v("borte").wav, "Bare risting")
    }

    func testLydenErSaaHoySomFilenKanGi() throws {
        let delt = try Data(contentsOf: ROT.appendingPathComponent("felles/lyd/post.wav")).dropFirst(44)
        let foer = stride(from: delt.startIndex, to: delt.endIndex - 1, by: 2).map { Double(Int16(bitPattern: UInt16(delt[$0]) | UInt16(delt[$0 + 1]) << 8)) / 32768 }
        for navn in ["post", "feil", "mål", "start"] {
            let lyd = try v(navn).bolge
            XCTAssertGreaterThan(lyd.map(abs).max() ?? 0, 0.97, navn)
            XCTAssertLessThanOrEqual(lyd.map(abs).max() ?? 9, 1, navn)
            XCTAssertGreaterThan(db(lyd), db(foer) + 4, "\(navn) skal være minst fire desibel høyere enn den vanlige lyden")
        }
    }

    func testDeTreErLetteAaSkille() throws {
        let post = try v("post"), feil = try v("feil"), maal = try v("mål")
        let toner = { (q: Varsling) in q.toner.filter { $0.hz > 0 } }
        XCTAssertGreaterThan(toner(post).map(\.hz).min()!, toner(feil).map(\.hz).max()! * 1.5, "Post er lys, og feil er mørk")
        XCTAssertGreaterThan(toner(feil).map(\.ms).min()!, toner(post).map(\.ms).min()! * 5, "Post er rask, og feil er lang")
        XCTAssertEqual(toner(maal).map(\.hz), toner(maal).map(\.hz).sorted(), "Mål går oppover")
        XCTAssertEqual([post, feil, maal].map(\.rist.count), [3, 1, 4], "Ristingen alene er nok")
        for q in [post, feil, maal] {
            XCTAssertTrue(toner(q).allSatisfy { (900...3000).contains($0.hz) }, "Der telefonen er sterkest og øret hører best")
            for (a, b) in zip(q.rist, q.rist.dropFirst()) { XCTAssertGreaterThanOrEqual(b.fra, a.fra + a.ms) }
            XCTAssertLessThanOrEqual(q.rist.last!.fra + q.rist.last!.ms, q.runde)
            XCTAssertLessThanOrEqual(q.toner.reduce(0) { $0 + $1.ms }, q.runde)
        }
    }

    /// Tallene ligger i felles/lyd/varsling.json, så Android og iPhone høres og kjennes like ut.
    func testTalleneErDeSammeSomPaaAndroid() throws {
        let fil = try felles("lyd/varsling.json")
        for (slag, s) in [("kraftig", Styrke.kraftig), ("rolig", .rolig)] {
            let lyder = try XCTUnwrap(fil[slag])
            XCTAssertEqual(lyder.navn.sorted(), alle.sorted())
            for navn in alle {
                let q = try v(navn, s), j = try XCTUnwrap(lyder[navn])
                XCTAssertEqual(q.toner.map { [$0.hz, Double($0.ms)] }, j["toner"]?.liste.map { $0.liste.compactMap(\.somDesimal) }, "\(slag) \(navn)")
                XCTAssertEqual(q.rist.map { [Double($0.fra), Double($0.ms)] }, j["rist"]?.liste.map { $0.liste.compactMap(\.somDesimal) }, "\(slag) \(navn)")
                XCTAssertEqual([Double(q.runde), Double(q.runder), q.styrke], ["runde", "runder", "styrke"].map { j[$0]?.somDesimal }, "\(slag) \(navn)")
                XCTAssertEqual(q.igjen.map(Double.init), j["igjen"]?.somDesimal, "\(slag) \(navn)")
            }
        }
    }

    func testTrinneneErDeSammeSomPaaAndroid() throws {
        let fil = try felles("lyd/varsling.json"), lyd = try XCTUnwrap(fil["lydstyrke"]).liste, rist = try XCTUnwrap(fil["risting"]).liste
        XCTAssertEqual(lyd.map { $0["navn"]?.ord }, Lydstyrke.allCases.map(\.rawValue))
        XCTAssertEqual(lyd.map { [$0["db"]?.somDesimal, $0["oret"]?.somDesimal] }, Lydstyrke.allCases.map { [$0.db.ute, $0.db.oret] })
        XCTAssertEqual(rist.map { $0["navn"]?.ord }, Risting.allCases.map(\.rawValue))
        XCTAssertEqual(rist.map { $0["monster"]?.ord }, ["kraftig", "rolig", nil])
        XCTAssertEqual(Risting.allCases.map(\.sett), [.kraftig, .rolig, nil])
        XCTAssertEqual(rist.map { $0["kraft"]?.somDesimal }, Risting.allCases.map(\.kraft))
        XCTAssertEqual(rist.map { $0["gjenta"] }, Risting.allCases.map { .bool($0.gjenta) })
        XCTAssertEqual(Lydstyrke.hoyest.faktor(iOret: false), 1)
        XCTAssertEqual(Lydstyrke.lav.faktor(iOret: false), 0.0501, accuracy: 0.0001)
        XCTAssertEqual(Lydstyrke.allCases.flatMap { l in Risting.allCases.filter { lettAaMiste(l, $0) } }.count, 1)
    }

    func testRistingenFoelgerValgetOgTonenErDenSamme() throws {
        for navn in alle {
            let k = try v(navn), r = try v(navn, .rolig)
            for valg in Risting.allCases { XCTAssertEqual(Varsling.valgt(navn, valg)?.toner, k.toner, navn) }
            for valg in Risting.allCases { XCTAssertEqual(Varsling.valgt(navn, valg)?.igjen, k.igjen, navn) }
            XCTAssertEqual(Varsling.valgt(navn, .kraftig), k, navn)
            XCTAssertEqual(Varsling.valgt(navn, .kraftig)?.stot.count, k.rist.count * k.runder)
            XCTAssertEqual(Varsling.valgt(navn, .rolig)?.stot, r.rist, "Rolig rister bare i den første runden")
            XCTAssertEqual(Varsling.valgt(navn, .av)?.stot, [])
        }
        for navn in ["hold", "sendt", "ikke"] { for valg in Risting.allCases { XCTAssertEqual(Varsling.valgt(navn, valg), Varsling.HJELP[navn], "Hjelpeknappen følger ikke valget") } }
        XCTAssertNil(Varsling.valgt("finnes ikke", .kraftig))
    }

    func testRoligErLydeneIBroenEnGang() throws {
        let lyder = try XCTUnwrap(felles("bro/bro.json")["lyder"])
        XCTAssertEqual(lyder.navn.sorted(), Bro.LYDER.sorted())
        for navn in lyder.navn {
            let q = try v(navn, .rolig)
            XCTAssertEqual(q.runder, 1)
            XCTAssertEqual(q.toner.filter { $0.hz > 0 }.map { [$0.hz, Double($0.ms) / 1000] }, lyder[navn]!["toner"]!.liste.map { $0.liste.compactMap(\.somDesimal) }, navn)
        }
    }

    func testFilen() throws {
        for navn in alle.dropLast() {
            let q = try v(navn), fil = try XCTUnwrap(q.wav)
            XCTAssertEqual(String(decoding: fil.prefix(4), as: UTF8.self), "RIFF")
            XCTAssertEqual(fil.count, 44 + q.bolge.count * 2)
            XCTAssertEqual(Double(q.bolge.count) / Varsling.TAKT, Double(q.runde) / 1000, accuracy: 0.002, navn)
        }
        XCTAssertEqual(try v("mål").enRunde.ms, try v("mål").runde)
    }
}

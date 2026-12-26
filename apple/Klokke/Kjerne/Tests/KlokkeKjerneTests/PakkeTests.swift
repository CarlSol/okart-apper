import Foundation
import XCTest
@testable import KlokkeKjerne

final class PakkeTests: XCTestCase {
    func testLeserLoypaOgAlleKartrutene() throws {
        let q = try okk()
        let p = try Pakke(json: q.json)
        XCTAssertEqual(p.navn, "Løype 2")
        XCTAssertEqual(p.antallPoster, 9)
        XCTAssertEqual(p.steder.count, 11)
        XCTAssertEqual(p.tekst[2], "Skrent, 2,5 m, sørøstre fot")
        XCTAssertEqual(p.kreditering, "Laget med O-map maker av Sondre Strømberg")
        XCTAssertFalse(p.synfart)
        XCTAssertEqual(p.lilla, 0xB000A8)
        XCTAssertEqual(p.bilder.map { $0.p }, [20, 150])
        let k = try XCTUnwrap(Kartfil(q.alt, p))
        for (nr, b) in p.bilder.enumerated() {
            for (i, n) in b.l.enumerated() {
                let r = k.rute(nr, i)
                XCTAssertEqual(r?.count ?? 0, n)
                if let r = r { XCTAssertEqual(Array(r.prefix(4)), [137, 80, 78, 71]) }
            }
        }
        XCTAssertNil(k.rute(2, 0))
        XCTAssertNil(k.rute(0, 999))
    }

    func testLoyperMedOgUtenKartKanBrukes() throws {
        let q = try okk("pakke/prove.okk")
        XCTAssertNotNil(Kartfil(q.alt, try Pakke(json: q.json)))
        let uten = try Pakke(json: endret(q.json) { $0["b"] = [Any]() })
        XCTAssertTrue(uten.bilder.isEmpty)
    }

    func testBareDenSomLagerLoypaKanSperreKartet() throws {
        let q = try okk().json
        let p = try Pakke(json: q)
        XCTAssertTrue(p.kanSeKart && p.kanSeSeg) // mangler feltet, er det tillatt
        let av = try Pakke(json: endret(q) { $0["se"] = 0; $0["her"] = 0 }), paa = try Pakke(json: endret(q) { $0["se"] = 1; $0["her"] = 1 })
        XCTAssertFalse(av.kanSeKart || av.kanSeSeg)
        XCTAssertTrue(paa.kanSeKart && paa.kanSeSeg)
    }

    func testEnOdelagtPakkeBrukesIkke() throws {
        let q = try okk()
        let p = try Pakke(json: q.json)
        for felt in ["id", "navn", "kart", "rekke", "s", "g", "p", "r", "rute", "b", "fe", "synfart", "pass", "om"] {
            XCTAssertThrowsError(try Pakke(json: endret(q.json) { $0[felt] = nil }), felt) { XCTAssertEqual($0 as? PakkeFeil, .ikkeHel) }
        }
        XCTAssertThrowsError(try Pakke(json: endret(q.json) { $0["g"] = [1, 2] }))
        XCTAssertThrowsError(try Pakke(json: endret(q.json) { $0["b"] = [["p": 20, "kol": 4, "rad": 4, "l": [1]]] }))
        XCTAssertThrowsError(try Pakke(json: endret(q.json) { $0["v"] = 2 })) { XCTAssertEqual($0 as? PakkeFeil, .nyere) }
        XCTAssertThrowsError(try Pakke(json: Data("ikke json".utf8))) { XCTAssertEqual($0 as? PakkeFeil, .ikkeHel) }
        XCTAssertNil(Kartfil(q.alt.dropLast(1), p))
        XCTAssertNil(Kartfil(Data(q.alt.prefix(6)), p))
        XCTAssertNil(Kartfil(Data("OKK1".utf8) + [255, 255, 255, 255, 1, 2], p))
        XCTAssertNil(Kartfil(q.alt, try Pakke(json: endret(q.json) { $0["id"] = "en annen" })))
    }

    /// Utsnittene og rutene er de samme som siden regnet ut da den laget pakken. Tallene i utsnitt.json er regnet ut av koden på nettsiden.
    func testUtsnitteneErDeSammeSomPaNettsiden() throws {
        let p = try Pakke(json: okk().json)
        let fil = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("utsnitt.json")
        let alle = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: fil)) as? [[Any]])
        XCTAssertEqual(alle.count, 63)
        for (nr, q) in alle.enumerated() {
            let t = q.prefix(9).map { ($0 as! NSNumber).doubleValue }
            let v = t[2] == 0 ? Visning.strekk(p, Int(t[3]), t[0], t[1]) : (t[2] == 1 ? Visning.posten(p, Int(t[3]), t[0], t[1]) : Visning.hele(p, t[0], t[1]))
            XCTAssertEqual(v.x, t[4], accuracy: 0.001, "\(nr)")
            XCTAssertEqual(v.y, t[5], accuracy: 0.001, "\(nr)")
            XCTAssertEqual(v.vinkel, t[6], accuracy: 0.0001, "\(nr)")
            XCTAssertEqual(v.skala, t[7], accuracy: 0.0001, "\(nr)")
            XCTAssertEqual(v.bilde, Int(t[8]), "\(nr)")
            XCTAssertEqual(Visning.synlige(p, v, v.bilde), (q[9] as! [Any]).map { ($0 as! NSNumber).intValue }, "\(nr)")
        }
    }

    func testPostenStarOverstPaStrekket() throws {
        let p = try Pakke(json: okk().json)
        for i in 1..<p.steder.count {
            let v = Visning.strekk(p, i, 416, 496)
            let til = v.punkt(p.steder[i]), fra = v.punkt(p.steder[i - 1])
            XCTAssertEqual(til.x, 208, accuracy: 0.01)
            XCTAssertEqual(fra.x, 208, accuracy: 0.01)
            XCTAssertLessThan(til.y, fra.y)
            XCTAssertGreaterThan(til.y, 0)
        }
    }

    func testFingerenOgHjuletFlytterKartet() throws {
        let p = try Pakke(json: okk().json)
        let v = Visning.strekk(p, 4, 416, 496) // dreid
        let sted = p.steder[4]
        let foer = v.punkt(sted)
        let etter = Visning.flytt(p, v, 30, -20).punkt(sted)
        XCTAssertEqual(etter.x, foer.x + 30, accuracy: 0.01) // stedet følger fingeren
        XCTAssertEqual(etter.y, foer.y - 20, accuracy: 0.01)
        let g = Visning.grenser(p, 416, 496)
        XCTAssertEqual(Visning.zoom(p, v, 99).skala, g.upperBound)
        XCTAssertEqual(Visning.zoom(p, v, 0.001).skala, g.lowerBound)
        let langt = Visning.flytt(p, v, 1e6, 1e6)
        XCTAssertTrue((0...p.bredde).contains(langt.x) && (0...p.hoyde).contains(langt.y))
    }
}

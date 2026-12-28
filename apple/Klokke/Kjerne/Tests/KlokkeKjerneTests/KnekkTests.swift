#if canImport(CoreGraphics)
import CoreGraphics // CGRect. På Linux ligger den i Foundation
#endif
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

    private func eksempel(_ navn: String) throws -> (json: Data, alt: Data) { return try okk("pakke/eksempler/\(navn)-apple.okk") }

    func testLeserKnekkLengderOgPoeng() throws {
        let p = try Pakke(json: eksempel("knekk").json)
        XCTAssertEqual(p.knekk, [1: [Knekkpunkt(672.2, 1092.2), Knekkpunkt(677.2, 922.2)], 3: [Knekkpunkt(872.2, 992.2)]])
        XCTAssertEqual(p.lengder, [3: 627, 4: 849]) // strekk 4 er rett, men går over et passeringssted
        XCTAssertEqual(p.omKnekk, "Streken knekker på vei til post 1 og post 3. Følg streken, ikke rett fram.")
        XCTAssertEqual(p.poeng, [])
        let q = try Pakke(json: eksempel("poeng").json)
        XCTAssertEqual(q.poeng, [0, 20, 1, 30, 0])
        XCTAssertNil(q.omKnekk)
        let gammel = try Pakke(json: okk().json)
        XCTAssertTrue(gammel.knekk.isEmpty && gammel.lengder.isEmpty && gammel.poeng.isEmpty)
        let alt = try Pakke(json: endret(eksempel("knekk").json) { $0["k"] = [[1, 5000, 5000], [2, 5000, 5000], [4, 6000, 6000]] })
        XCTAssertEqual(alt.omKnekk, "Streken knekker på vei til post 1, post 2 og mål. Følg streken, ikke rett fram.")
    }

    /// En rett strek der arket har en knekk, kan gå gjennom noe farlig. Da er det bedre å si nei til løypa.
    func testHengerIkkeFelteneSammenBrukesIkkeLoypa() throws {
        let knekk = try eksempel("knekk").json, poeng = try eksempel("poeng").json
        let mye = [1] + Array(repeating: 5000, count: 18)
        let galt: [(String, Any)] = [
            ("k", [[0, 1, 1]]), ("k", [[5, 1, 1]]), ("k", [[1]]), ("k", [[1, 5]]), ("k", [[1, 5, 5, 5]]), ("k", [[Int]()]), ("k", [mye]),
            ("k", [[3, 1, 1], [1, 1, 1]]), ("k", [[1, 1, 1], [1, 2, 2]]), ("k", [[1, -1, 5]]), ("k", [[1, 5, 19045]]), ("k", [[1, 1.5, 2]]), ("k", "nei"), ("k", 1),
            ("kl", [[0, 5]]), ("kl", [[5, 5]]), ("kl", [[1, 0]]), ("kl", [[1, -4]]), ("kl", [[1]]), ("kl", [[1, 5, 6]]), ("kl", [[3, 5], [2, 5]]), ("kl", [[1, 2.5]]), ("po", [0, 1, 1, 1, 0]),
        ]
        for (felt, v) in galt { XCTAssertThrowsError(try Pakke(json: endret(knekk) { $0[felt] = v }), "\(felt): \(v)") { XCTAssertEqual($0 as? PakkeFeil, .ikkeHel) } }
        let galePoeng: [Any] = [[0, 20, 1, 30], [0, 20, 1, 30, 0, 0], [1, 20, 1, 30, 0], [0, 20, 1, 30, 5], [0, 0, 1, 30, 0], [0, 1000, 1, 30, 0], [0, 2.5, 1, 30, 0], "nei"]
        for v in galePoeng {
            XCTAssertThrowsError(try Pakke(json: endret(poeng) { $0["po"] = v }), "\(v)") { XCTAssertEqual($0 as? PakkeFeil, .ikkeHel) }
        }
        XCTAssertThrowsError(try Pakke(json: endret(poeng) { $0["k"] = [[1, 5000, 5000]] }))
        XCTAssertThrowsError(try Pakke(json: endret(poeng) { $0["kl"] = [[1, 500]] }))
    }

    /// Tallene er regnet ut av koden på nettsiden, som velger hvilke kartruter klokka får. Stemmer de ikke, blir det hull i kartet.
    func testUtsnitteneMedKnekkErDeSammeSomPaNettsiden() throws {
        let fil = try XCTUnwrap(JSONSerialization.jsonObject(with: felles("pakke/eksempler/utsnitt.json")) as? [String: [[Any]]])
        for (navn, antall) in [("knekk", 27), ("poeng", 3)] {
            let e = try eksempel(navn), p = try Pakke(json: e.json), kart = try XCTUnwrap(Kartfil(e.alt, p)), alle = try XCTUnwrap(fil["\(navn)-apple.okk"])
            XCTAssertEqual(alle.count, antall)
            for (nr, q) in alle.enumerated() {
                let t = q.prefix(9).map { ($0 as! NSNumber).doubleValue }, i = Int(t[3])
                let v = t[2] == 0 ? Visning.strekk(p, i, t[0], t[1]) : (t[2] == 1 ? Visning.posten(p, i, t[0], t[1]) : Visning.hele(p, t[0], t[1]))
                XCTAssertEqual(v.x * 10, t[4], accuracy: 0.01, "\(navn) \(nr)") // desimeter her, meter på klokka
                XCTAssertEqual(v.y * 10, t[5], accuracy: 0.01, "\(navn) \(nr)")
                XCTAssertEqual(v.vinkel, t[6], accuracy: 0.0001, "\(navn) \(nr)")
                XCTAssertEqual(v.skala, t[7], accuracy: 0.0001, "\(navn) \(nr)")
                XCTAssertEqual(v.bilde, Int(t[8]), "\(navn) \(nr)")
                let ruter = Visning.synlige(p, v, v.bilde)
                XCTAssertEqual(ruter, (q[9] as! [Any]).map { ($0 as! NSNumber).intValue }, "\(navn) \(nr)")
                XCTAssertTrue(ruter.allSatisfy { kart.rute(v.bilde, $0) != nil })
                guard t[2] == 0 else { continue }
                for s in p.streken(i).map({ v.punkt($0) }) { // hele streken synes, med ringene rundt
                    let r = 30 * v.skala
                    XCTAssertTrue(s.x >= r && s.x <= t[0] - r && s.y >= r && s.y <= t[1] - r, "\(navn) \(nr) \(s)")
                }
            }
        }
    }

    func testStrekenGarFraRingTilRingGjennomKnekkene() {
        func s(_ x: Double, _ y: Double) -> Skjermpunkt { return Skjermpunkt(x: x, y: y) }
        XCTAssertEqual(fraRingTilRing([s(0, 0), s(100, 0)], 20), [s(20, 0), s(80, 0)])
        XCTAssertEqual(fraRingTilRing([s(0, 0), s(40, 0)], 20), [])
        XCTAssertEqual(fraRingTilRing([s(0, 0), s(50, 50), s(100, 50)], 20).count, 3)
        XCTAssertEqual(fraRingTilRing([s(0, 0), s(-50, 0), s(-50, 60), s(100, 60)], 20), [s(-20, 0), s(-50, 0), s(-50, 60), s(80, 60)]) // begynner bakover
        XCTAssertEqual(fraRingTilRing([s(0, 0), s(5, 5), s(8, 0)], 20), [])
        let hit = fraRingTilRing([s(0, 0), s(50, 40), s(10, 0)], 20) // ringene ligger oppå hverandre, men streken går ut og tilbake
        XCTAssertEqual(hit.count, 3)
        if hit.count == 3 {
            XCTAssertEqual(hypot(hit[0].x, hit[0].y), 20, accuracy: 0.001)
            XCTAssertEqual(hypot(hit[2].x - 10, hit[2].y), 20, accuracy: 0.001)
        }
    }

    func testMeterIgjenOgTidenFolgerNettsidensLengder() throws {
        let p = try Pakke(json: eksempel("knekk").json)
        func tider(_ tatt: [(Int, Int64)], _ naa: Int64, _ lengder: [Int: Double]) -> Tider {
            var s = Tilstand()
            s.start = 0
            for t in tatt { s.tatt[t.0] = Tatt(tid: t.1, hvordan: .gps, m: nil, feil: nil) }
            return Tider(p.steder, true, lengder, s, Lengde(), [], naa)
        }
        let l1 = meter(p.steder[0], p.steder[1]), l2 = meter(p.steder[1], p.steder[2])
        XCTAssertEqual(try XCTUnwrap(tider([], 1000, p.lengder).meterIgjen), l1 + l2 + 627 + 849, accuracy: 0.01) // knekken på strekk 1 går bare utenom noe, og endrer ikke lengden
        let t = tider([(1, 300_000), (2, 480_000)], 490_000, p.lengder)
        XCTAssertEqual(try XCTUnwrap(t.meterIgjen), 1476, accuracy: 0.01)
        XCTAssertEqual(Double(try XCTUnwrap(t.maal)), 480_000 + 480_000 / (l1 + l2) * 1476, accuracy: 2)
        XCTAssertNotEqual(t.maal, tider([(1, 300_000), (2, 480_000)], 490_000, [:]).maal)
    }

    /// Klokka skal ikke røpe hvor løperen er. Det den viser og sier fra om, er det samme før, ved og etter knekken.
    func testIngentingEndrerSegNarLoperenPassererKnekken() async throws {
        let e = try eksempel("knekk"), l = try await Proveloper(e.json, e.alt), k = l.klokke
        l.start()
        l.staa(6)
        XCTAssertTrue(k.knekker)
        XCTAssertNotNil(k.knekkplass)
        let u = k.utsnitt, plass = k.knekkplass, tekst = k.nesteTekst, igjen = k.tider?.meterIgjen, varsler = l.verden.varsler
        var steg = 0, likt = true
        let naerPosten = Knekkpunkt(l.p.steder[1].x, l.p.steder[1].y + 60)
        for q in Array(l.p.streken(1).dropFirst().dropLast()) + [naerPosten] {
            while hypot(q.x - l.x, q.y - l.y) > 3 {
                let d = hypot(q.x - l.x, q.y - l.y)
                l.x += (q.x - l.x) / d * 3
                l.y += (q.y - l.y) / d * 3
                l.sekund()
                steg += 1
                likt = likt && k.knekker && k.knekkplass == plass && k.utsnitt == u && k.nesteTekst == tekst && k.tider?.meterIgjen == igjen && k.skjerm == .lop
                likt = likt && l.verden.varsler == varsler && l.verden.gjentatt.isEmpty
            }
        }
        XCTAssertTrue(likt)
        XCTAssertGreaterThan(steg, 100)
        l.gaa(til: 1)
        l.staa(6)
        XCTAssertFalse(k.knekker) // strekk 2 er rett
        l.gaa(til: 2)
        l.staa(6)
        XCTAssertTrue(k.knekker)
        XCTAssertLessThan(l.p.bort(Knekkpunkt(872.2, 992.2)), 0.01) // ved knekken er løperen på streken
    }

    func testKlokkaSierAtDenForstarKnekkOgPoeng() async throws {
        let v = Proveverden(), mappe = FileManager.default.temporaryDirectory.appendingPathComponent("okart-\(UUID().uuidString)")
        let k = Klokke(v, Lager(mappe), bredde: 324, hoyde: 394)
        k.hentTall()
        let spurt = await ventTil { !v.sendte.isEmpty }
        XCTAssertTrue(spurt)
        let d = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(v.sendte.first ?? nil)) as? [String: Any])
        XCTAssertEqual(d["slag"] as? String, "apple")
        XCTAssertEqual(d["knekk"] as? Int, 1)
    }

    func testPoengeneStarForstIBeskrivelsen() async throws {
        let e = try eksempel("poeng"), l = try await Proveloper(e.json, e.alt), k = l.klokke
        XCTAssertEqual(k.beskrivelse(1), "20 poeng. Østre kolle")
        XCTAssertEqual(k.beskrivelse(4), "Mål")
        l.start()
        XCTAssertFalse(k.knekker)
        let f = try eksempel("knekk"), m = try await Proveloper(f.json, f.alt)
        XCTAssertEqual(m.klokke.beskrivelse(1), "Østre kolle")
    }

    /// Teksten dekket en gang starten og den forrige posten, akkurat der løperen skal begynne å følge streken.
    func testStrekenKnekkerDekkerIkkeStrekket() throws {
        let p = try Pakke(json: eksempel("knekk").json)
        func dekker(_ k: CGRect, _ i: Int, _ u: Utsnitt) -> Bool {
            let l = p.streken(i).map { u.punkt($0) }
            let ringer = [l[0], l[l.count - 1]].contains { hypot(max(k.minX - $0.x, 0, $0.x - k.maxX), max(k.minY - $0.y, 0, $0.y - k.maxY)) < u.ring }
            let strek = zip(l, l.dropFirst()).contains { a, z in (0...200).contains { k.contains(CGPoint(x: a.x + (z.x - a.x) * Double($0) / 200, y: a.y + (z.y - a.y) * Double($0) / 200)) } }
            return ringer || strek
        }
        for (b, h) in [(324.0, 394.0), (416, 496), (422, 514)] {
            for i in [1, 3] {
                for (navn, u, hele) in [("strekket", Visning.strekk(p, i, b, h), false), ("posten", Visning.posten(p, i, b, h), false), ("hele", Visning.hele(p, b, h), true)] {
                    let k = Visning.knekkplass(p, i, u, hele: hele)
                    XCTAssertFalse(dekker(k, i, u), "\(navn) \(i) \(b)")
                    XCTAssertTrue(k.minX >= 0 && k.maxX <= b && k.minY >= h * 0.125 - 0.01 && k.maxY <= h * 0.875 + 0.01, "\(navn) \(i) \(b)") // mellom feltene
                    XCTAssertFalse(k.intersects(CGRect(x: b * 0.64, y: 0, width: b * 0.36, height: h * 0.165))) // og ikke bak klokkeslettet
                }
                XCTAssertTrue(dekker(CGRect(x: b * 0.1, y: h * 0.775, width: b * 0.8, height: h * 0.1), i, Visning.strekk(p, i, b, h))) // der den sto før
            }
        }
    }

    /// Rett etter en post dekket «Trykk for stille» halve «Streken knekker».
    func testTrykkForStilleDekkerIkkeStrekenKnekker() throws {
        let p = try Pakke(json: eksempel("knekk").json)
        var nederst = 0
        for (b, h) in [(324.0, 394.0), (416, 496), (422, 514)] {
            let midt = Visning.stilleplass(b, h, nil)
            XCTAssertEqual(midt.midX, b / 2, accuracy: 0.01)
            for i in [1, 3] {
                for (u, hele) in [(Visning.strekk(p, i, b, h), false), (Visning.posten(p, i, b, h), false), (Visning.hele(p, b, h), true)] {
                    let k = Visning.knekkplass(p, i, u, hele: hele), s = Visning.stilleplass(b, h, k)
                    XCTAssertFalse(s.intersects(k), "\(i) \(b)")
                    XCTAssertTrue(s.minX >= 0 && s.maxX <= b && s.maxY <= h * 0.875, "\(i) \(b)")
                    if midt.intersects(k) { nederst += 1 }
                }
            }
            for k in [CGRect(x: 0, y: h * 0.125, width: b * 0.38, height: b * 0.2), CGRect(x: 0, y: (h - b * 0.2) / 2, width: b * 0.38, height: b * 0.2)] { XCTAssertEqual(Visning.stilleplass(b, h, k), midt) }
        }
        XCTAssertGreaterThan(nederst, 0) // midt på ville den ha dekket teksten
    }

    /// På kartet løperen flytter selv, ser hun knekken. Da trengs ikke teksten.
    func testTekstenStarIkkePaKartetLoperenFlytter() async throws {
        let e = try eksempel("knekk"), l = try await Proveloper(e.json, e.alt), k = l.klokke
        l.start()
        l.staa(6)
        XCTAssertNotNil(k.knekkplass)
        k.aapneValg()
        k.velg(.seKart)
        XCTAssertEqual(k.skjerm, .kart)
        XCTAssertNotNil(k.utsnitt)
        XCTAssertNil(k.knekkplass)
    }
}

import Foundation
import XCTest
@testable import KlokkeKjerne
@testable import OkartRegler

/// De verste tilfellene, de samme som på Garmin: mange poster, tett felt, omvendt rekkefølge og lange turer.
/// Klokka gjør alt dette hvert sekund. Grensen er romslig, for prøvene kjøres uten optimalisering, på en maskin mange deler.
@MainActor
final class VersteTests: XCTestCase {
    private static let grense = 0.25 // sekunder for det klokka gjør på ett sekund, eller når løperen trykker

    @discardableResult
    private func tok(_ hva: String, _ gjor: () throws -> Void) rethrows -> Double {
        let fra = clock() // tiden programmet regner, så det ikke teller med når maskinen gjør noe annet
        try gjor()
        let s = Double(clock() - fra) / 1_000_000
        XCTAssertLessThan(s, Self.grense, hva)
        return s
    }

    /// Alt skjermen ber om når noe er endret.
    private func skjermen(_ k: Klokke) {
        _ = (k.utsnitt, k.veilinje, k.pil, k.gaatt, k.vei?.igjen, k.knekkplass)
        _ = (k.tider, k.rader, k.hvilke, k.tatte, k.nesteTekst, k.sidenSist)
    }

    private func seksti() throws -> (json: Data, alt: Data) { return try okk("pakke/eksempler/poeng60-apple.okk") }

    func testPakkenMed60PosterFraNettsiden() throws {
        let e = try seksti(), p = try Pakke(json: e.json), kart = try XCTUnwrap(Kartfil(e.alt, p))
        XCTAssertEqual(p.antallPoster, 60)
        XCTAssertEqual(p.poeng.count, 62)
        XCTAssertFalse(p.rekke)
        let fil = try XCTUnwrap(JSONSerialization.jsonObject(with: felles("pakke/eksempler/utsnitt-60.json")) as? [String: [[Any]]]), alle = try XCTUnwrap(fil["poeng60-apple.okk"])
        XCTAssertEqual(alle.count, 3)
        for q in alle {
            let t = q.prefix(9).map { ($0 as! NSNumber).doubleValue }, v = Visning.hele(p, t[0], t[1])
            XCTAssertEqual(v.x * 10, t[4], accuracy: 0.01)
            XCTAssertEqual(v.y * 10, t[5], accuracy: 0.01)
            XCTAssertEqual(v.skala, t[7], accuracy: 0.0001)
            XCTAssertEqual(v.bilde, Int(t[8]))
            let ruter = Visning.synlige(p, v, v.bilde)
            XCTAssertEqual(ruter, (q[9] as! [Any]).map { ($0 as! NSNumber).intValue })
            XCTAssertTrue(ruter.allSatisfy { kart.rute(v.bilde, $0) != nil })
        }
    }

    func test60PosterTattOmvendtOgTilfeldig() async throws {
        let e = try seksti()
        for froe in 0..<3 {
            let l = try await Proveloper(e.json, e.alt), k = l.klokke
            var orden = Array((1...60).reversed()), s = froe * 7919 + 1
            if froe > 0 { for i in stride(from: 59, to: 0, by: -1) { s = s * 48271 % 2147483647; orden.swapAt(i, s % (i + 1)) } }
            l.start()
            for i in orden {
                l.staa(7)
                tok("post \(i) med knappen") { k.vedPost(i); k.ja(); skjermen(k) }
            }
            XCTAssertEqual(k.tatte, 60)
            XCTAssertEqual(k.rader.map { $0.i }, orden) // i den rekkefølgen de ble tatt
            XCTAssertTrue(k.rader.allSatisfy { $0.tatt && $0.tid.hasSuffix(" *") })
            XCTAssertTrue(k.hvilke.isEmpty)
            l.omstart(etter: 3000) // og etter at appen har stoppet
            XCTAssertEqual(l.klokke.rader.map { $0.i }, orden)
            l.gaa((l.p.steder[61].x, l.p.steder[61].y + 60))
            l.gaa(til: 61)
            XCTAssertTrue(l.klokke.iMaal)
            XCTAssertEqual(l.klokke.rader.map { $0.i }, orden + [61])
        }
    }

    /// 20 poster med 16 meter mellom, og 60 poster på 120 x 80 meter. En post tas aldri to ganger, og aldri langt unna.
    func testTettFelt() async throws {
        let e = try seksti()
        let tett = try endret(e.json) { d in
            var p = d["p"] as! [[Any]]
            for i in 1...60 { p[i][2] = 16000 + (i - 1) % 10 * 130; p[i][3] = 16000 + (i - 1) / 10 * 130 }
            d["p"] = p
        }
        for (navn, json, poster) in [("20", e.json, 41...60), ("60", tett, 1...60)] {
            let l = try await Proveloper(json, e.alt), k = l.klokke, p = l.p
            let xs = poster.map { p.steder[$0].x }, ys = poster.map { p.steder[$0].y }
            l.start()
            l.x = xs.min()! - 40
            l.y = ys.min()!
            l.staa(20)
            var verst = 0.0, y = ys.min()!, mot = true
            while y <= ys.max()! + 1 {
                for x in stride(from: xs.min()! - 10, through: xs.max()! + 10, by: 2.5) {
                    l.x = mot ? x : xs.min()! + xs.max()! - x
                    l.y = y
                    verst = max(verst, tok("måling i felt med \(navn)") { l.sekund(); skjermen(k) })
                }
                mot.toggle()
                y += 13
            }
            print("TETT \(navn): \(k.tatte) poster tatt, verste sekund \(Int(verst * 1000)) ms")
            XCTAssertGreaterThan(k.tatte, poster.count / 3)
            let tatt = try XCTUnwrap(k.lop).tilstand.tatt
            XCTAssertTrue(tatt.keys.allSatisfy { poster.contains($0) })
            XCTAssertTrue(tatt.values.allSatisfy { ($0.m ?? 99) <= 25 })
            XCTAssertEqual(l.verden.varsler.filter { $0 == .post }.count, k.tatte)
        }
    }

    /// Den største løypa formatet tillater: 60 poster og 200 knekker.
    func testStorsteLoype() async throws {
        let e = try seksti(), json = try endret(e.json) { $0 = Pakke.verst($0) }, l = try await Proveloper(json, e.alt), k = l.klokke
        XCTAssertEqual(l.p.knekk.values.reduce(0) { $0 + $1.count }, 200)
        l.start()
        for v in k.visninger { k.bla(til: v); tok("siden \(v)") { l.sekund(); skjermen(k) } }
        // avstanden til strekene er den samme som når hver strek regnes ut for seg
        var ny = 0.0, hver = 0.0
        func tid(_ gjor: () -> Void) -> Double {
            let d = ContinuousClock().measure(gjor).components
            return Double(d.seconds) * 1000 + Double(d.attoseconds) / 1e15
        }
        for i in 0..<200 {
            let q = Knekkpunkt(Double(i * 37 % 330) * 10, Double(i * 53 % 330) * 10)
            var naermest = 0.0, svar = 0.0
            hver += tid { naermest = (1..<l.p.steder.count).flatMap { nr in let s = l.p.streken(nr); return zip(s, s.dropFirst()).map { fraStreken(q, $0, $1) } }.min()! }
            ny += tid { svar = l.p.bort(q) }
            XCTAssertEqual(svar, naermest, accuracy: 1e-9)
        }
        print("LANGT avstand til strekene, 200 steder: \(Int(ny * 1000)) mikrosekunder, og \(Int(hver * 1000)) når hver strek bygges på nytt")
    }

    /// Et spor fram og tilbake med 14 meter mellom, så klokka lett kan ta feil av hvilken del løperen er i.
    private func langt(_ l: Proveloper, _ km: Double) {
        let bort = l.p.bredde + 400, slutt = l.klokke.spor.count + Int(km * 1000 / 3)
        l.gaa((bort, 300))
        var i = 0
        while l.klokke.spor.count < slutt {
            l.gaa((bort + (i % 2 == 0 ? 660 : 0), 300 + Double(i) * 14))
            l.gaa((l.x, l.y + 14))
            i += 1
        }
    }

    func testTilbakeISporetEtterLangeTurer() async throws {
        let e = try seksti(), json = try endret(e.json) { $0 = Pakke.verst($0) }
        for km in [5.0, 11, 22] {
            let l = try await Proveloper(json, e.alt), k = l.klokke
            l.start()
            langt(l, km)
            var verst = tok("\(km) km: et vanlig sekund") { l.sekund(); skjermen(k) }
            let leter = tok("\(km) km: valgene for veien tilbake") { k.tilbake() }
            let start = try XCTUnwrap(k.tilbakevalg.first { $0.maal == .start })
            XCTAssertGreaterThan(start.meter, km * 950)
            XCTAssertEqual(k.tilbakevalg.first { $0.maal == .loypa }?.plass, k.spor.lastIndex { l.p.bort($0.punkt) <= 40 }) // det samme som når hvert sted sjekkes
            tok("\(km) km: veien velges") { k.folgTilbake(start); skjermen(k) }

            // i sporet, 3 meter ved siden av
            let bakover = k.spor.reversed().map { $0.punkt }, foer = try XCTUnwrap(k.vei).igjen
            for q in bakover[1...150] {
                l.x = q.x + 3
                l.y = q.y + 2
                verst = max(verst, tok("\(km) km: i sporet") { l.sekund(); skjermen(k) })
                XCTAssertFalse(k.vei?.feilVei ?? true)
            }
            XCTAssertEqual(foer - (k.vei?.igjen ?? 0), 450, accuracy: 60)

            // GPS-en er borte i ett minutt mens løperen går videre i sporet
            l.staa(60, gps: false)
            for q in bakover[170...220] {
                l.x = q.x
                l.y = q.y
                verst = max(verst, tok("\(km) km: etter et hull") { l.sekund(); skjermen(k) })
            }
            // langt fra sporet, og så inn på en eldre del av det
            l.gaa((l.x + 900, l.y))
            verst = max(verst, tok("\(km) km: langt fra sporet") { l.sekund(); skjermen(k) })
            XCTAssertTrue(k.vei?.feilVei ?? false)
            k.visHeleVeien(true)
            verst = max(verst, tok("\(km) km: hele veien") { l.sekund(); skjermen(k) })
            k.visHeleVeien(false)
            // resten av veien i sporet. Den gamle delen kjennes igjen, og veien blir kort
            let tidlig = Array(k.spor.prefix(400).map { $0.punkt }.reversed())
            l.gaa((tidlig[0].x, tidlig[0].y))
            for q in tidlig {
                guard k.skjerm == .tilbake else { break }
                l.x = q.x
                l.y = q.y
                verst = max(verst, tok("\(km) km: hjem") { l.sekund(); skjermen(k) })
            }
            XCTAssertEqual(k.skjerm, .framme, "\(km) km")

            let antall = k.spor.count
            l.omstart(etter: 2000)
            XCTAssertEqual(l.klokke.spor.count, antall)
            print("LANGT \(km) km: \(antall) steder, verste sekund \(Int(verst * 1000)) ms, valgene \(Int(leter * 1000)) ms")
        }
    }

    func testSporetTegnesMedFaerreSteder() {
        let alle: [Sporpunkt] = (0..<8000).map { (i: Int) -> Sporpunkt in
            let x = Double(i % 60) * 3, y = Double(i / 60) * 14
            return Sporpunkt(x: x, y: y, tid: Int64(i) * 1000, hull: i == 4000)
        }
        for minst in [5.0, 10] {
            let g = glissent(alle, minst)
            XCTAssertLessThan(g.count, 4300)
            XCTAssertEqual(g.first, alle.first)
            XCTAssertEqual(g.last, alle.last)
            XCTAssertTrue(g.contains(alle[3999]) && g.contains(alle[4000]) && g.contains(alle[4001])) // begge sidene av hullet
            for q in stride(from: 0, to: 8000, by: 37).map({ alle[$0] }) { XCTAssertLessThan(g.map { meter($0, q) }.min()!, minst) }
        }
        XCTAssertEqual(glissent([], 5), [])
        XCTAssertEqual(glissent([alle[0]], 5), [alle[0]])
    }

    func testTurenMedLangtSporHolderSegInnenforTiden() {
        let g = Gaatt(punkt: Sporpunkt(x: 1, y: 2, tid: 5000), lat: 56, lon: 6, feil: 5), t = Tur(id: "a", start: 5000, slutt: 29_000, poster: [], spor: [g]).medLangtSpor(8000)
        XCTAssertEqual(t.spor.count, 8000)
        XCTAssertTrue(zip(t.spor, t.spor.dropFirst()).allSatisfy { $0.punkt.tid < $1.punkt.tid } && t.spor[7999].punkt.tid < t.slutt)
    }

    func testLangeAvstanderKanLeses() {
        XCTAssertEqual(Klokke.rundt(41), "50\u{A0}meter")
        XCTAssertEqual(Klokke.rundt(310), "350\u{A0}meter")
        XCTAssertEqual(Klokke.rundt(1210), "1,3\u{A0}km")
        XCTAssertEqual(Klokke.rundt(22_840), "22,9\u{A0}km")
    }
}

import XCTest
@testable import Regning

/// Oppdiktede logger fra én time, med én ting galt om gangen. De samme sakene som DomTest.kt i android/.
final class DomTests: XCTestCase {
    private func svar(_ e: Eksempel, _ stopp: Stopp? = nil, _ lyd: Lyd = .alle, _ rist: Rist = .alle) -> Dom { dom(regn(e.logg), stopp, lyd, rist) }

    func testAltGikkBra() {
        let t = regn(Eksempel().logg)
        XCTAssertEqual(dom(t, nil, .alle, .alle).svar, .ja)
        XCTAssertEqual(t.signalerPlanlagt, 12)
        XCTAssertEqual(t.spilt, 12)
        XCTAssertEqual(t.ristetApp, 6)
        XCTAssertEqual(t.ristetVarsel, 6)
        XCTAssertEqual(t.lengsteApp, 1, accuracy: 0.01)
        XCTAssertEqual(t.lengsteGps, 1, accuracy: 0.01)
        XCTAssertEqual(t.skjermAv, 3604, accuracy: 1)
        XCTAssertTrue(t.hullApp.isEmpty && t.hullGps.isEmpty)
        XCTAssertEqual(t.batteriPerTime!, 6, accuracy: 0.05)
    }

    func testAppenBleSattPaaVent() {
        let stille = { (s: Int) in !(1000...1039).contains(s) }
        let d = svar(Eksempel(puls: stille, gps: stille))
        XCTAssertEqual(d.svar, .nei)
        XCTAssertTrue(d.hvorfor.contains("satte appen på vent i 41 s"), d.hvorfor)
    }

    func testGamlePunkterEtterVentingTellerIkke() {
        // iPhone tar vare på stedene mens appen er satt på vent, og sender dem i en klump etterpå
        var e = Eksempel(puls: { !(1000...1039).contains($0) }, gps: { !(1000...1039).contains($0) })
        e.mer = (0..<40).map { "\(e.fra + 1_040_000) gps \(40_000 - $0 * 1000) 5" }
        let t = regn(e.logg)
        XCTAssertGreaterThan(t.gamle, 30)
        XCTAssertEqual(t.hullGps.first?.grunn, .appen)
    }

    func testTiSekunderErLov() { XCTAssertEqual(svar(Eksempel(puls: { !(1000...1008).contains($0) })).svar, .ja) }

    func testTelefonenSluttetAaSendeSteder() {
        let d = svar(Eksempel(gps: { !(1000...1059).contains($0) }))
        XCTAssertEqual(d.svar, .nei)
        XCTAssertTrue(d.hvorfor.contains("sluttet å si hvor du var"), d.hvorfor)
    }

    func testDaarligMottakErIkkeTelefonensSkyld() {
        let kort = regn(Eksempel(feil: { (1000...1059).contains($0) ? 165 : 5 }).logg)
        XCTAssertEqual(kort.hullGps.map(\.grunn), [.mottak])
        XCTAssertEqual(dom(kort, nil, .alle, .alle).svar, .ja)
        XCTAssertEqual(svar(Eksempel(feil: { (1000...1700).contains($0) ? 165 : 5 })).svar, .vetIkke)
        var leter = Eksempel(gps: { !(1000...1059).contains($0) })
        leter.mer = (1000...1059).map { "\(leter.fra + Int64($0) * 1000) ukjent" }
        XCTAssertEqual(regn(leter.logg).hullGps.map(\.grunn), [.mottak])
    }

    func testPosisjonBleSlaattAv() {
        var e = Eksempel(gps: { !(1000...1059).contains($0) })
        e.mer = ["\(e.fra + 1_000_000) posisjonAv"]
        XCTAssertEqual(svar(e).svar, .vetIkke)
    }

    func testAppenBleBorte() {
        let e = Eksempel(lengde: 1380, slutt: nil)
        for s in [Stopp.sveipet, .slattAv, .ukjent] {
            let d = svar(e, s)
            XCTAssertEqual(d.svar, .vetIkke)
            XCTAssertTrue(d.hvorfor.contains("23 min"), d.hvorfor)
        }
    }

    func testEtSignalMangler() {
        XCTAssertEqual(svar(Eksempel(signal: { $0 == 7 ? nil : "1 1 1 60" })).svar, .nei)
        XCTAssertEqual(svar(Eksempel(signal: { $0 > 3 ? "1 0 1 60" : "1 1 1 60" })).svar, .nei)
        XCTAssertEqual(svar(Eksempel(signal: { _ in "0 1 1 60" })).svar, .nei)
        var samtale = Eksempel(signal: { $0 == 7 ? "0 0 1 60" : "1 1 1 60" })
        samtale.mer = ["\(samtale.fra + 2_095_000) avbrutt"]
        XCTAssertEqual(svar(samtale).svar, .vetIkke)
    }

    func testEnDaarligMaalingGirIkkeSvar() {
        XCTAssertEqual(svar(Eksempel(lengde: 1200, slutt: "bruker")).svar, .vetIkke)
        XCTAssertEqual(svar(Eksempel(lader: 1)).svar, .vetIkke)
        XCTAssertEqual(svar(Eksempel(skjerm: { $0 < 1500 ? 1 : 0 })).svar, .vetIkke)
        XCTAssertEqual(svar(Eksempel(skjerm: { $0 < 1500 ? 2 : 0 })).svar, .vetIkke)
        XCTAssertEqual(svar(Eksempel(flytt: false)).svar, .vetIkke)
        XCTAssertEqual(dom(regn(lesLogg("1000 start 1700000000000 3600000 300000\n601000 slutt fantIkke")), nil, .alle, .alle).svar, .vetIkke)
        XCTAssertEqual(dom(regn([]), .ukjent, .alle, .alle).svar, .vetIkke)
    }

    func testEnFeilFraTelefonenTellerUansett() {
        XCTAssertEqual(svar(Eksempel(lengde: 1200, puls: { !(1000...1100).contains($0) }, lader: 1, slutt: "bruker")).svar, .nei)
    }

    func testLoperenMaaMerkeSignalene() {
        XCTAssertEqual(svar(Eksempel(), nil, .ingen, .alle).svar, .ja)
        XCTAssertEqual(svar(Eksempel(), nil, .alle, .vetIkke).svar, .ja)
        XCTAssertEqual(svar(Eksempel(), nil, .noen, .sist).svar, .ja)
        XCTAssertEqual(svar(Eksempel(), nil, .noen, .ingen).svar, .nesten)
        XCTAssertEqual(svar(Eksempel(), nil, .vetIkke, .vetIkke).svar, .vetIkke)
    }

    func testTid() {
        XCTAssertEqual(tid(1.2), "1,2 s")
        XCTAssertEqual(tid(45), "45 s")
        XCTAssertEqual(tid(3483), "58 min 3 s")
        XCTAssertEqual(tid(3600), "60 min")
    }

    func testRapportenHarBeggeSvarene() {
        let t = regn(Eksempel().logg)
        let r = rapport(dom(t, nil, .alle, .sist), t, .alle, .sist, [Rad(hva: "Telefon", svar: "iPhone")])
        XCTAssertTrue(r.contains("Svar: Ja."))
        XCTAssertTrue(r.contains("Du kjente: bare i den siste halvdelen"))
        XCTAssertTrue(r.hasSuffix("Stedet er ikke med i rapporten."))
    }

    func testUkjentBatteriOgUlaastTelefon() {
        let t = regn(lesLogg("1000 start 1700000000000 3600000 300000\n2000 funnet\n2000 batteri -1\n3000 puls 2 0\n5000 batteri -1\n5000 slutt bruker"))
        XCTAssertTrue(rader(t).contains(Rad(hva: "Batteri", svar: "Ukjent")))
        XCTAssertEqual(t.ulaast, 2, accuracy: 0.01)
    }

    func testLyden() {
        XCTAssertEqual(Toner.post.sek, 0.52, accuracy: 0.001)
        XCTAssertEqual(Toner.post.wav.count, 44 + 22_932 * 2)
        XCTAssertTrue(Toner.stille.wav.dropFirst(44).allSatisfy { $0 == 0 })
    }
}

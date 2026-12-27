import CoreLocation
import XCTest

/// Trygg trening: telefonen til et barn, mot liksom-tjeneren i trygg-tjener.mjs. Prøven er både barnet og treneren.
final class TryggProver: Prover {
    private static let TJENER = "https://localhost:8766"
    private struct Stand: Decodable { let meldinger, steder, medSteder, hull, lange, feil, ko, hjelp, fremtid: Int, numre: [Int], gps: String }

    override func setUp() {
        super.setUp()
        trener("nullstill")
    }

    /// Treneren gjør noe, og vi får vite hva tjeneren har fått.
    @discardableResult
    private func trener(_ hva: String = "stand") -> Stand {
        var ut: Stand?, feil = ""
        for _ in 0..<5 where ut == nil {
            let ferdig = expectation(description: hva)
            URLSession.shared.dataTask(with: URL(string: "\(TryggProver.TJENER)/prove/\(hva)")!) { d, _, e in
                ut = d.flatMap { try? JSONDecoder().decode(Stand.self, from: $0) }
                feil = e.map { "\($0)" } ?? "kan ikke leses"
                ferdig.fulfill()
            }.resume()
            wait(for: [ferdig], timeout: 70)
        }
        if ut == nil { XCTFail("Tjeneren svarer ikke: \(feil)") }
        return ut ?? Stand(meldinger: 0, steder: 0, medSteder: 0, hull: 0, lange: 0, feil: 0, ko: 0, hjelp: 0, fremtid: 0, numre: [], gps: "")
    }

    /// Går i løypa så mange sekunder, fram og tilbake.
    private var skritt = 0
    private func gaa(_ sekunder: Int, _ til: () -> Bool = { false }) throws {
        let p = try spor(1), alle = p + p.dropFirst().dropLast().reversed()
        for _ in 0..<sekunder {
            let fra = Date()
            staa(alle[skritt % alle.count])
            skritt += 1
            if til() { return }
            let igjen = fra.addingTimeInterval(1).timeIntervalSinceNow
            if igjen > 0 { Thread.sleep(forTimeInterval: igjen) }
        }
    }

    private func gaaTil(_ hva: String, _ sekunder: Int, _ sant: () -> Bool, _ linje: UInt = #line) throws {
        var ja = false
        try gaa(sekunder) {
            ja = sant()
            return ja
        }
        if !ja { bilde("feil-\(hva)") }
        XCTAssertTrue(ja, "\(hva): \(trener())", line: linje)
    }

    private func bli(_ kode: String = "135790") {
        let js = "while (!document.documentElement.dataset.klar) await new Promise(ok => setTimeout(ok, 200)); document.getElementById('kode').value = '\(kode)'; document.getElementById('bli').click(); return 'kode'"
        start(["-nullstill", "-tryggtjener", TryggProver.TJENER, "-side", "/bro/prove/trygg.html", "-js64", b64(js)])
    }

    private func bliMedOgKobles() throws {
        staa(try spor(1)[0])
        bli()
        try gaaTil("telefonen er med", 60, { self.trener().meldinger >= 2 })
        XCTAssertEqual(trener().steder, 0, "Ingen steder før treneren har koblet telefonen")
        trener("koble")
        try gaaTil("det første stedet", 40, { self.trener().steder > 0 })
    }

    private func varsel(_ del: String) -> XCUIElement { system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", del)).firstMatch }

    /// Tenner skjermen uten å låse opp.
    private func sePaaLaast(_ navn: String) {
        laas()
        Thread.sleep(forTimeInterval: 1.5)
        bilde(navn)
    }

    private func staar(_ tekst: String) -> Bool { app.staticTexts[tekst].exists }

    // ---------- prøvene ----------
    func test1AvslaattOgGalKode() throws {
        staa(try spor(1)[0])
        start(["-nullstill", "-tryggtjener", TryggProver.TJENER, "-side", "/bro/prove/trygg.html"])
        let lov = side.buttons["Gi lov"]
        XCTAssertTrue(lov.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 3)
        lov.tap()
        // En iPhone kan huske svaret selv om appen har vært slettet, så den spør ikke alltid om begge. Er det ikke gitt lov, stopper neste prøve
        for navn in ["40-trygg-lov", "41-trygg-lov"] where system.alerts.firstMatch.waitForExistence(timeout: 20) {
            svarSystemet(navn) { !$0.contains("Ikke") && !$0.contains("Don") && ($0.contains("bruk") || $0.contains("Using") || ["Tillat", "Allow"].contains($0)) }
        }
        trener("av")
        bli()
        XCTAssertTrue(tekst("Nei: stengt").waitForExistence(timeout: 40), alleTekster)
        trener("nullstill")
        bli("000000")
        XCTAssertTrue(tekst("Nei: kode").waitForExistence(timeout: 40), alleTekster)
        trener("nede")
        bli()
        XCTAssertTrue(tekst("Nei: nett").waitForExistence(timeout: 40), alleTekster)
        Thread.sleep(forTimeInterval: 5)
        XCTAssertEqual(trener("oppe").meldinger, 0, "Uten en godkjent kode sendes ingenting")
    }

    /// Låst i lomma, uten dekning, og stoppet av telefonen.
    func test2LaastOgUtenDekning() throws {
        try bliMedOgKobles()
        try gaa(3)
        bilde("42-trygg-er-med")
        laas()
        trener("tom")
        try gaa(90)
        var s = trener()
        XCTAssertTrue((4...8).contains(s.meldinger) && s.hull <= 11_000 && s.fremtid == 0, "Låst: \(s)")
        sePaaLaast("43-trygg-laast")
        XCTAssertTrue(varsel("Treneren ser hvor du er").exists, "Varselet mangler på låst skjerm")
        XCTAssertTrue(varsel("Foresatte også").exists)
        XCTAssertFalse(varsel("Ulv").exists || varsel("Far også").exists, "Navn skal ikke stå på låst skjerm")
        trener("nede")
        try gaaTil("varselet sier at det ikke er kontakt", 100, { self.varsel("Ikke kontakt").exists })
        sePaaLaast("44-trygg-ikke-kontakt")
        app.terminate()
        print("STOPPET uten dekning")
        try gaa(5)
        start(["-tryggtjener", TryggProver.TJENER])
        XCTAssertTrue(app.staticTexts["Ikke kontakt"].waitForExistence(timeout: 40), "Vår egen skjerm kom ikke")
        XCTAssertTrue(app.buttons["Jeg trenger hjelp"].exists)
        bilde("45-trygg-uten-nett")
        laas()
        try gaa(25)
        let foer = trener().numre
        trener("oppe")
        try gaaTil("køen er tom", 60, { self.trener().meldinger > foer.count + 3 && self.trener().ko == 0 })
        s = trener()
        let nye = Array(s.numre.dropFirst(foer.count)), rest = nye.dropFirst().filter { $0 < nye[0] }
        XCTAssertTrue(rest.count >= 3 && rest == rest.sorted(), "Den nyeste først, så resten fra den eldste: \(nye)")
        XCTAssertEqual(Set(s.numre).count, s.numre.count, "Ingen nummer to ganger")
        XCTAssertTrue(s.lange <= 1 && s.hull < 60_000 && s.fremtid == 0, "Bare det som gikk tapt da appen ble stoppet, mangler: \(s)")
        XCTAssertEqual(s.feil, 0)
    }

    /// Barnet har gått seg bort uten dekning.
    func test3Hjelp() throws {
        try bliMedOgKobles()
        trener("nede")
        app.terminate()
        start(["-tryggtjener", TryggProver.TJENER])
        let knapp = app.buttons["Jeg trenger hjelp"]
        XCTAssertTrue(knapp.waitForExistence(timeout: 40), "Hjelpeknappen er ikke der uten nett")
        try gaa(3)
        bilde("46-trygg-hjelpeknappen")
        knapp.press(forDuration: 4)
        XCTAssertTrue(app.staticTexts["Hold inne i 10 sekunder."].waitForExistence(timeout: 5), "Barnet får vite at det slapp for tidlig")
        bilde("47-trygg-sluppet")
        try gaa(9)
        XCTAssertTrue(knapp.exists && !staar("Ikke sendt"), "Fire sekunder er ikke hjelp, og beskjeden går bort")
        app.terminate()
        start(["-tryggtjener", TryggProver.TJENER, "-travel"]) // appen står stille i tolv sekunder idet knappen trykkes
        XCTAssertTrue(knapp.waitForExistence(timeout: 40))
        knapp.press(forDuration: 0.6)
        try gaa(16)
        XCTAssertTrue(knapp.exists && !staar("Telefonen prøver igjen hele tiden."), "Et kort trykk på en treg telefon er ikke hjelp")
        app.terminate()
        start(["-tryggtjener", TryggProver.TJENER])
        XCTAssertTrue(knapp.waitForExistence(timeout: 40))
        // Fingeren glir litt mens den holder, også utenfor knappen
        let midt = knapp.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        midt.press(forDuration: 3, thenDragTo: midt.withOffset(CGVector(dx: 30, dy: -90)), withVelocity: .slow, thenHoldForDuration: 8)
        XCTAssertTrue(app.staticTexts["Ikke sendt"].waitForExistence(timeout: 15))
        bilde("48-trygg-ikke-sendt")
        XCTAssertTrue(staar("Bli der du er. Ring treneren.") && !staar("Sendt") && !knapp.exists)
        app.buttons["Ring treneren"].tap()
        // Simulatoren har ingen telefon, så nummeret vises i stedet. Ingen ringes opp
        XCTAssertTrue(app.alerts["Ring treneren"].waitForExistence(timeout: 10))
        bilde("48b-trygg-ring")
        app.alerts.buttons["Greit"].tap()
        trener("oppe")
        trener("taus")
        try gaa(20) {
            XCTAssertFalse(self.staar("Sendt"), "Tjeneren har ikke svart")
            return false
        }
        XCTAssertTrue(staar("Ikke sendt"))
        trener("oppe")
        try gaaTil("«Sendt»", 30, { self.staar("Sendt") })
        bilde("49-trygg-sendt")
        XCTAssertEqual(trener().hjelp, 1)
        laas()
        trener("kommer")
        try gaaTil("varselet om at treneren kommer", 30, { self.varsel("Treneren kommer").exists })
        sePaaLaast("50-trygg-kommer-laast")
        app.activate()
        XCTAssertTrue(app.staticTexts["Treneren kommer"].waitForExistence(timeout: 20))
        bilde("51-trygg-treneren-kommer")
        trener("ferdig")
        try gaaTil("knappen er tilbake", 30, { knapp.exists })
        try gaa(12)
        XCTAssertEqual(trener().hjelp, 0, "Ropet kommer ikke tilbake av seg selv")
    }

    /// Et løp og Trygg trening på én gang, og et løp der tjeneren aldri svarer.
    func test4LopSamtidig() throws {
        try bliMedOgKobles()
        let punkter = try spor(0)
        staa(punkter[0])
        start(["-tryggtjener", TryggProver.TJENER, "-side", "/vis?prove=1&hav=1"])
        startLopet(punkter[0])
        trener("tom")
        laas()
        gaa(punkter[..<45])
        trener("taus")
        gaa(punkter[45...])
        trener("oppe")
        _ = ventStille(punkter.last!, 25) { false }
        app.activate()
        XCTAssertTrue(tekst("I mål på").waitForExistence(timeout: 20), "Løpet kom ikke i mål: \(alleTekster)")
        bilde("52-trygg-og-et-loep")
        let s = trener()
        XCTAssertTrue(s.steder > 10 && s.hull <= 11_000 && s.feil == 0, "\(s)")
        laas()
        trener("tom")
        try gaa(45)
        XCTAssertGreaterThanOrEqual(trener().steder, 5, "Trygg trening går videre når løpet er slutt")
    }

    /// Inne, ute igjen, og så sier foresatte nei.
    func test5InneOgNei() throws {
        try bliMedOgKobles()
        laas()
        trener("inne")
        try gaaTil("varselet sier at barnet er inne", 60, { self.varsel("Du er inne").exists })
        trener("tom")
        try gaa(50)
        var s = trener()
        XCTAssertTrue(s.medSteder == 0 && s.meldinger >= 2, "Inne sendes ingen steder, men telefonen spør fortsatt: \(s)")
        trener("ute")
        try gaaTil("telefonen sender igjen", 60, { self.trener().steder > 0 })
        trener("nei")
        try gaaTil("varselet om at det er slutt", 60, { self.varsel("Telefonen sender ikke hvor du er").exists })
        sePaaLaast("53-trygg-nei")
        s = trener("tom")
        try gaa(40)
        XCTAssertEqual(trener().meldinger, 0, "Ingenting sendes etterpå")
        XCTAssertFalse(varsel("Telefonen stoppet O-kart").exists)
        start(["-tryggtjener", TryggProver.TJENER])
        XCTAssertTrue(app.staticTexts["Telefonen sender ikke hvor du er"].waitForExistence(timeout: 40))
        XCTAssertFalse(app.buttons["Jeg trenger hjelp"].exists)
        XCTAssertFalse(app.buttons["Ring treneren"].exists, "Nummeret er slettet sammen med resten")
        bilde("54-trygg-etter-nei")
    }
}

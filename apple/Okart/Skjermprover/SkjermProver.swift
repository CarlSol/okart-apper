import CoreLocation
import XCTest

/// Bruker appen slik en løper gjør det: svarer på spørsmålene fra telefonen, starter et løp, låser telefonen og går. Posisjonen kommer herfra, ett sted i sekundet, fra de oppdiktede sporene i felles/spor/.
/// Det appen skrev ned imens (Krok.swift), ser prov.sh over etterpå.
final class SkjermProver: XCTestCase {
    private let app = XCUIApplication()
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var side: XCUIElement { app.webViews.firstMatch }

    override func setUp() { continueAfterFailure = false }

    // ---------- hjelp ----------
    private func bilde(_ navn: String) {
        let v = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        v.name = navn
        v.lifetime = .keepAlways
        add(v)
    }

    /// Punktene i et av sporene.
    private func spor(_ nr: Int) throws -> [CLLocation] {
        let fil = (0..<4).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }.appendingPathComponent("felles/spor/lop.json")
        let j = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fil)) as? [String: Any]), lop = try XCTUnwrap(j["lop"] as? [[String: Any]])
        return try XCTUnwrap(lop[nr]["punkter"] as? [[Double]]).map { CLLocation(latitude: $0[2], longitude: $0[1]) }
    }

    private func staa(_ l: CLLocation) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: l.coordinate, altitude: 10, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: Date()))
    }

    /// Går gjennom punktene, ett i sekundet. gjor kjøres ved hvert punkt.
    private func gaa(_ punkter: ArraySlice<CLLocation>, _ gjor: (Int) -> Void = { _ in }) {
        let fra = Date()
        for (n, i) in punkter.indices.enumerated() {
            staa(punkter[i])
            gjor(i)
            let igjen = fra.addingTimeInterval(Double(n + 1)).timeIntervalSinceNow
            if igjen > 0 { Thread.sleep(forTimeInterval: igjen) }
        }
    }

    /// Står på det samme stedet til noe er sant.
    private func ventStille(_ l: CLLocation, _ sekunder: Double, _ til: () -> Bool) -> Bool {
        let frist = Date().addingTimeInterval(sekunder)
        while Date() < frist {
            staa(l)
            if til() { return true }
            Thread.sleep(forTimeInterval: 1)
        }
        return til()
    }

    private func start(_ argumenter: [String]) {
        // På en treg maskin kan et spørsmål ligge igjen fra prøven før
        let tillat = system.alerts.buttons.matching(NSPredicate(format: "label == 'Tillat' OR label == 'Allow'")).firstMatch
        for _ in 0..<3 where tillat.exists { tillat.tap() }
        app.launchArguments = argumenter
        app.launch()
    }

    private func b64(_ kode: String) -> String { Data(kode.utf8).base64EncodedString() }

    /// Låseknappen finnes ikke i det åpne verktøyet til Apple, men simulatoren har den.
    private func laas() {
        let l = NSSelectorFromString("pressLockButton")
        if XCUIDevice.shared.responds(to: l) { XCUIDevice.shared.perform(l) } else { XCUIDevice.shared.press(.home) }
    }

    /// Trykker på en knapp i et spørsmål fra telefonen. Loggen sier hva som sto der.
    private func svarSystemet(_ navn: String, _ passer: (String) -> Bool) {
        let boks = system.alerts.firstMatch
        XCTAssertTrue(boks.waitForExistence(timeout: 20), "Telefonen spurte ikke: \(navn)")
        bilde(navn)
        let knapper = boks.buttons.allElementsBoundByIndex
        print("SPØRSMÅL \(navn): \(boks.label) | \(boks.staticTexts.allElementsBoundByIndex.map(\.label)) | \(knapper.map(\.label))")
        guard let k = knapper.first(where: { passer($0.label) }) else { return XCTFail("Fant ikke knappen: \(knapper.map(\.label))") }
        k.tap()
    }

    private func tekst(_ del: String) -> XCUIElement { app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", del)).firstMatch }

    private var alleTekster: String { app.webViews.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ") }

    /// Trykker Start når posisjonen er klar.
    private func startLopet(_ her: CLLocation) {
        let knapp = side.buttons["Start"]
        XCTAssertTrue(ventStille(her, 60) { knapp.exists && knapp.isEnabled }, "Start kan ikke trykkes")
        knapp.tap()
        XCTAssertTrue(ventStille(her, 20) { side.buttons["Avslutt"].exists }, "Løpet startet ikke")
    }

    // ---------- prøvene ----------
    /// Den første gangen: hva løperen blir spurt om.
    func test1ForsteGang() throws {
        let her = try spor(0)[0]
        staa(her)
        start(["-nullstill", "-side", "/vis?prove=1"])
        let lov = side.buttons["Tillat posisjon"]
        XCTAssertTrue(lov.waitForExistence(timeout: 60), "Prøveløypa åpnet seg ikke")
        bilde("01-proveloype")
        Thread.sleep(forTimeInterval: 3) // knappen synes litt før siden er klar til å ta imot
        lov.tap()
        svarSystemet("02-spor-om-posisjon") { ($0.contains("bruk") || $0.contains("Using")) && !$0.contains("Ikke") && !$0.contains("Don") }
        // Siden gir opp etter seks sekunder uten svar. Er maskinen så treg, må løperen trykke en gang til
        for _ in 0..<4 where !system.alerts.firstMatch.waitForExistence(timeout: 15) && lov.exists { lov.tap() }
        svarSystemet("03-spor-om-varsler") { ["Tillat", "Allow"].contains($0) }
        let knapp = side.buttons["Start"]
        XCTAssertTrue(ventStille(her, 60) { knapp.exists && knapp.isEnabled }, alleTekster)
        bilde("04-klar-til-start")
    }

    /// Alle kallene i broen, med prøvesiden i felles/bro/prove/.
    func test2Broen() throws {
        let her = try spor(0)[0]
        start(["-nullstill", "-side", "/bro/prove/?auto=1"])
        let ferdig = ventStille(her, 120) { tekst("Alt er riktig").exists || tekst("er feil").exists }
        bilde("05-broen")
        for t in app.webViews.staticTexts.allElementsBoundByIndex.map(\.label) { print("BROEN \(t)") }
        XCTAssertTrue(ferdig, "Prøven ble ikke ferdig")
        XCTAssertTrue(tekst("Alt er riktig").exists, "Se BROEN i loggen")
        Thread.sleep(forTimeInterval: 3)
        bilde("06-delearket") // prøven avslutter med å lagre en fil
    }

    /// En ramme inni siden får ikke svar, og siden selv gjør det.
    func test3Laasen() throws {
        let kode = """
        const vent = ms => new Promise(ok => setTimeout(ok, ms));
        while (!window.okartHendelse) await vent(100); // siden legger den inn litt etter at den er åpnet
        const dom = document.getElementById('dom'), f = window.okartHendelse; let svar = 0;
        window.okartHendelse = t => { if (JSON.parse(t).id === 424242) svar++; f(t); };
        const m = JSON.stringify({ v: 1, id: 424242, hva: 'app.hei' }), r = document.createElement('iframe');
        r.srcdoc = `<script>webkit.messageHandlers.okartApp.postMessage(${JSON.stringify(m)})<\\/script>`; document.body.append(r); await vent(4000);
        const ramme = svar; webkit.messageHandlers.okartApp.postMessage(m); for (let i = 0; i < 100 && svar === ramme; i++) await vent(200);
        const g = document.createElement('iframe'); g.src = 'https://example.com/'; document.body.append(g); await vent(1500);
        dom.textContent = `Rammen fikk ${ramme} svar, og siden fikk ${svar - ramme}`; return dom.textContent;
        """
        start(["-nullstill", "-side", "/bro/prove/index.html", "-js64", b64(kode)])
        let gikk = tekst("Rammen fikk 0 svar, og siden fikk 1").waitForExistence(timeout: 60)
        XCTAssertTrue(gikk, "Låsen på broen holder ikke: \(alleTekster)")
    }

    /// En lenke til et fremmed sted åpnes i nettleseren, og ikke i appen.
    func test4FremmedeSteder() throws {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        start(["-nullstill", "-side", "/bro/prove/index.html", "-js64", b64("location.href = 'https://example.com/'; return 1")])
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 60), "Safari åpnet seg ikke")
        app.activate()
        XCTAssertTrue(side.buttons["Start"].waitForExistence(timeout: 20), "Appen skal fortsatt vise siden vår")
        start(["-nullstill", "-side", "/bro/prove/index.html", "-js64", b64("location.href = '/inn/google?til=%2F'; return 1")])
        XCTAssertTrue(app.alerts["Bruk e-posten din"].waitForExistence(timeout: 30))
        bilde("07-innlogging-hos-andre")
        app.alerts.buttons["Greit"].tap()
        XCTAssertTrue(side.buttons["Start"].exists)
    }

    /// Et helt løp med telefonen låst. Løperen er innom post 2 før post 1.
    func test5EtHeltLop() throws {
        let punkter = try spor(1)
        staa(punkter[0])
        start(["-nullstill", "-side", "/vis?prove=1&hav=1"])
        startLopet(punkter[0])
        bilde("10-lopet-gaar")
        staa(punkter[0])
        laas()
        gaa(punkter[...]) { i in
            guard i % 20 == 19 else { return }
            laas() // tenner skjermen, som når løperen tar fram telefonen og ser på den
            Thread.sleep(forTimeInterval: 1)
            bilde("11-laast-\(String(format: "%03d", i))")
            laas()
        }
        _ = ventStille(punkter.last!, 5) { false }
        bilde("13-i-maal-laast")
        app.activate()
        XCTAssertTrue(tekst("I mål på").waitForExistence(timeout: 20), "Løpet kom ikke i mål: \(alleTekster)")
        bilde("14-resultatet")
        XCTAssertFalse(tekst("med knappen").exists)
        // «Spill av» åpner sporet i appen, og aldri i Safari
        side.links["Spill av"].firstMatch.tap()
        XCTAssertTrue(tekst("Hvor løp du?").waitForExistence(timeout: 20), alleTekster)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(side.buttons["Last ned sporet (GPX)"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 4)
        bilde("14b-spill-av")
        XCTAssertFalse(tekst("Fant ikke løpet").exists || tekst("ikke noe spor").exists, alleTekster)
        XCTAssertTrue(tekst("0:").exists || tekst("1:").exists || tekst("2:").exists, alleTekster)
        side.buttons["Åpne rute fra fil"].tap()
        let velg = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Velg fil' OR label BEGINSWITH 'Choose File'")).firstMatch
        if velg.waitForExistence(timeout: 3) { velg.tap() } // noen utgaver spør først hvor filen er
        let lukk = app.buttons.matching(NSPredicate(format: "label IN {'Avbryt', 'Cancel', 'Lukk', 'Close'}")).firstMatch
        XCTAssertTrue(lukk.waitForExistence(timeout: 20), "Filvelgeren åpnet seg ikke")
        bilde("14c-filvelgeren")
        lukk.tap()
        XCTAssertTrue(tekst("Hvor løp du?").waitForExistence(timeout: 10))
    }

    /// Telefonen stopper appen midt i løpet. Den sier fra på låst skjerm, og løpet går videre når løperen åpner den.
    func test6Stoppet() throws {
        let punkter = try spor(0)
        staa(punkter[0])
        start(["-nullstill", "-side", "/vis?prove=1&hav=1"])
        startLopet(punkter[0])
        laas()
        gaa(punkter[..<45])
        app.terminate()
        print("STOPPET etter 45 målinger")
        let varsel = system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Telefonen stoppet O-kart'")).firstMatch
        let sagt = ventStille(punkter[45], 110) { varsel.exists }
        laas()
        Thread.sleep(forTimeInterval: 1)
        bilde("15-telefonen-stoppet")
        XCTAssertTrue(sagt, "Telefonen sa ikke fra")
        start([])
        XCTAssertTrue(ventStille(punkter[45], 40) { side.buttons["Avslutt"].exists }, "Løpet åpnet seg ikke igjen")
        bilde("16-gaar-igjen")
        laas()
        gaa(punkter[45...])
        app.activate()
        XCTAssertTrue(ventStille(punkter.last!, 20) { tekst("I mål på").exists }, "Løpet kom ikke i mål: \(alleTekster)")
        bilde("17-resultatet-etter-stopp")
    }

    /// De ekte sidene. Krever nett.
    func test7DenEkteSiden() throws {
        start(["-nullstill", "-side", "/inn"])
        XCTAssertTrue(app.webViews.buttons.firstMatch.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 3)
        bilde("20-innlogging")
        start(["-nullstill"])
        XCTAssertTrue(app.webViews.links.firstMatch.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 3)
        bilde("21-forsiden")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    /// Den som sier nei, får vite det, og siden får ordet «aldri».
    func test8Nei() throws {
        app.terminate() // går det et løp når tilgangen blir borte, spør iPhone av seg selv, og da er ikke spørsmålet vårt
        app.resetAuthorizationStatus(for: .location)
        start(["-nullstill", "-side", "/vis?prove=1"])
        let lov = side.buttons["Tillat posisjon"]
        XCTAssertTrue(lov.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 3) // knappen synes litt før siden er klar til å ta imot
        lov.tap()
        svarSystemet("30-posisjon-nei") { $0.contains("Ikke") || $0.contains("Don") }
        XCTAssertTrue(tekst("Appen får ikke vite hvor du er").waitForExistence(timeout: 10), alleTekster)
        bilde("31-siden-etter-nei")
    }
}

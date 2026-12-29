import CoreLocation
import XCTest

/// Det skjermprøvene har felles: posisjonen, låsen på telefonen og spørsmålene den stiller. Posisjonen kommer herfra, ett sted i sekundet, fra de oppdiktede sporene i felles/spor/.
class Prover: XCTestCase {
    let app = XCUIApplication()
    let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    var side: XCUIElement { app.webViews.firstMatch }

    override func setUp() { continueAfterFailure = false }

    // ---------- hjelp ----------
    func bilde(_ navn: String) {
        let v = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        v.name = navn
        v.lifetime = .keepAlways
        add(v)
    }

    /// Punktene i et av sporene.
    func spor(_ nr: Int) throws -> [CLLocation] {
        let fil = (0..<4).reduce(URL(fileURLWithPath: #filePath)) { u, _ in u.deletingLastPathComponent() }.appendingPathComponent("felles/spor/lop.json")
        let j = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fil)) as? [String: Any]), lop = try XCTUnwrap(j["lop"] as? [[String: Any]])
        return try XCTUnwrap(lop[nr]["punkter"] as? [[Double]]).map { CLLocation(latitude: $0[2], longitude: $0[1]) }
    }

    func staa(_ l: CLLocation) {
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: l.coordinate, altitude: 10, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: Date()))
    }

    /// Går gjennom punktene, ett i sekundet. gjor kjøres ved hvert punkt.
    func gaa(_ punkter: ArraySlice<CLLocation>, _ gjor: (Int) -> Void = { _ in }) {
        let fra = Date()
        for (n, i) in punkter.indices.enumerated() {
            staa(punkter[i])
            gjor(i)
            let igjen = fra.addingTimeInterval(Double(n + 1)).timeIntervalSinceNow
            if igjen > 0 { Thread.sleep(forTimeInterval: igjen) }
        }
    }

    /// Står på det samme stedet til noe er sant. Simulatoren gir ikke nye steder når telefonen er helt i ro. En ekte GPS vandrer litt, og det gjør vi når vandrer er sann.
    func ventStille(_ l: CLLocation, _ sekunder: Double, vandrer: Bool = false, _ til: () -> Bool) -> Bool {
        let frist = Date().addingTimeInterval(sekunder)
        var nr = 0.0
        while Date() < frist {
            nr = 1 - nr
            staa(vandrer ? CLLocation(latitude: l.coordinate.latitude + nr * 5e-6, longitude: l.coordinate.longitude) : l)
            if til() { return true }
            Thread.sleep(forTimeInterval: 1)
        }
        return til()
    }

    func start(_ argumenter: [String]) {
        // På en treg maskin kan et spørsmål ligge igjen fra prøven før
        let tillat = system.alerts.buttons.matching(NSPredicate(format: "label == 'Tillat' OR label == 'Allow'")).firstMatch
        for _ in 0..<3 where tillat.exists { tillat.tap() }
        app.launchArguments = argumenter
        app.launch()
    }

    func b64(_ kode: String) -> String { Data(kode.utf8).base64EncodedString() }

    /// Låseknappen finnes ikke i det åpne verktøyet til Apple, men simulatoren har den.
    func laas() {
        let l = NSSelectorFromString("pressLockButton")
        if XCUIDevice.shared.responds(to: l) { XCUIDevice.shared.perform(l) } else { XCUIDevice.shared.press(.home) }
    }

    /// Trykker på en knapp i et spørsmål fra telefonen. Loggen sier hva som sto der.
    func svarSystemet(_ navn: String, _ passer: (String) -> Bool) {
        let boks = system.alerts.firstMatch
        XCTAssertTrue(boks.waitForExistence(timeout: 20), "Telefonen spurte ikke: \(navn)")
        bilde(navn)
        let knapper = boks.buttons.allElementsBoundByIndex
        print("SPØRSMÅL \(navn): \(boks.label) | \(boks.staticTexts.allElementsBoundByIndex.map(\.label)) | \(knapper.map(\.label))")
        guard let k = knapper.first(where: { passer($0.label) }) else { return XCTFail("Fant ikke knappen: \(knapper.map(\.label))") }
        k.tap()
    }

    func tekst(_ del: String) -> XCUIElement { app.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", del)).firstMatch }

    var alleTekster: String { app.webViews.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ") }

    /// Trykker Start når posisjonen er klar.
    func startLopet(_ her: CLLocation) {
        let knapp = side.buttons["Start"]
        XCTAssertTrue(ventStille(her, 60) { knapp.exists && knapp.isEnabled }, "Start kan ikke trykkes")
        knapp.tap()
        XCTAssertTrue(ventStille(her, 20) { side.buttons["Avslutt"].exists }, "Løpet startet ikke")
    }
}

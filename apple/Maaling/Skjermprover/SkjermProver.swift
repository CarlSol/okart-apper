import XCTest

/// Gjør en hel måling slik en person gjør den: trykker, svarer på spørsmålene fra telefonen, låser den, og leser svaret.
/// GPS-en kommer fra prov.sh, som lar simulatoren gå en tur på et oppdiktet sted.
final class SkjermProver: XCTestCase {
    private let app = XCUIApplication()
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    private func bilde(_ navn: String) {
        let v = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        v.name = navn
        v.lifetime = .keepAlways
        add(v)
    }

    /// Trykker på en knapp i et spørsmål fra telefonen. Ordene avhenger av språket, så loggen sier hva som sto der.
    private func svarSystemet(_ navn: String, _ passer: (String) -> Bool) {
        let boks = system.alerts.firstMatch
        XCTAssertTrue(boks.waitForExistence(timeout: 20), "Telefonen spurte ikke: \(navn)")
        bilde(navn)
        let knapper = boks.buttons.allElementsBoundByIndex
        print("SPØRSMÅL \(navn): \(boks.label) | \(boks.staticTexts.allElementsBoundByIndex.map(\.label)) | \(knapper.map(\.label))")
        guard let k = knapper.first(where: { passer($0.label) }) else { return XCTFail("Fant ikke knappen: \(knapper.map(\.label))") }
        k.tap()
    }

    func testEnHelMaaling() {
        let hvert = 15.0, minutter = 2.0
        app.launchArguments = ["-nullstill", "-minutter", "\(minutter)", "-hvert", "\(hvert)"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Slik gjør du"].waitForExistence(timeout: 20))
        bilde("01-start")
        app.swipeUp()
        bilde("02-start-nederst")
        app.buttons["Prøv signalet"].tap()
        app.buttons["Start måling"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        bilde("03-forklaring")
        app.alerts.buttons["Greit"].tap()
        svarSystemet("04-sted") { ($0.contains("bruk") || $0.contains("Using")) && !$0.contains("Ikke") }
        svarSystemet("05-varsler") { ["Tillat", "Allow"].contains($0) }

        XCTAssertTrue(app.staticTexts["Målingen er i gang"].waitForExistence(timeout: 60))
        let begynte = Date()
        bilde("06-gaar")

        // Låseknappen finnes ikke i det åpne verktøyet til Apple, men simulatoren har den
        let laas = NSSelectorFromString("pressLockButton")
        if XCUIDevice.shared.responds(to: laas) { XCUIDevice.shared.perform(laas); print("LÅST med låseknappen") } else { XCUIDevice.shared.press(.home); print("LÅST gikk ikke, bruker Hjem") }
        Thread.sleep(forTimeInterval: 85) // da er de første varslene kommet
        bilde("07-laast")
        Thread.sleep(forTimeInterval: max(0, minutter * 60 + 12 + begynte.timeIntervalSinceNow))
        bilde("08-timen-er-over")
        if XCUIDevice.shared.responds(to: laas) { XCUIDevice.shared.press(.home) }
        app.activate()

        XCTAssertTrue(app.staticTexts["Timen er over. To spørsmål:"].waitForExistence(timeout: 20), "Målingen ga ikke det svaret vi ventet")
        bilde("09-sporsmaal")
        app.buttons["Alle"].tap()
        app.swipeUp()
        bilde("10-sporsmaal-nederst")
        app.buttons["Hele tiden"].tap()
        let svar = app.staticTexts["svar"]
        XCTAssertTrue(svar.waitForExistence(timeout: 10))
        bilde("11-svar")
        XCTAssertEqual(svar.label, "Ja")
        app.swipeUp()
        bilde("12-svar-nederst")
        app.buttons["Del rapporten"].tap()
        Thread.sleep(forTimeInterval: 4)
        bilde("13-del")
    }

    /// Den som sier nei, får vite hvor det rettes. Bildet av innstillingene viser hva knappene heter.
    func testNeiTilSted() {
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-nullstill"]
        app.launch()
        XCTAssertTrue(app.buttons["Start måling"].waitForExistence(timeout: 20))
        app.buttons["Start måling"].tap()
        app.alerts.buttons["Greit"].tap()
        svarSystemet("20-sted-nei") { $0.contains("Ikke") || $0.contains("Don") }
        let knapp = app.buttons["Åpne innstillingene"]
        XCTAssertTrue(knapp.waitForExistence(timeout: 10))
        bilde("21-mangler-lov")
        knapp.tap()
        let innstillinger = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(innstillinger.wait(for: .runningForeground, timeout: 20))
        Thread.sleep(forTimeInterval: 3)
        bilde("22-innstillinger")
        print("INNSTILLINGER: \(innstillinger.staticTexts.allElementsBoundByIndex.map(\.label))")
        let sted = innstillinger.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Sted' OR label BEGINSWITH 'Posisjon' OR label BEGINSWITH 'Location'")).firstMatch
        if sted.waitForExistence(timeout: 5) {
            sted.tap()
            Thread.sleep(forTimeInterval: 2)
            bilde("23-innstillinger-sted")
            print("INNSTILLINGER: \(innstillinger.descendants(matching: .any).allElementsBoundByIndex.map(\.label).filter { !$0.isEmpty })")
        }
    }
}

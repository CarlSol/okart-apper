import XCTest

/// Gjør det løperen gjør, med trykk, drag og hjulet, i simulatoren. GPS-en og løypa kommer fra prov/tjener.mjs på den samme maskinen.
final class SkjermProver: XCTestCase {
    private let app = XCUIApplication()
    private let tjener = "http://127.0.0.1:9141"

    override func setUp() { continueAfterFailure = false }

    private func bilde(_ navn: String) {
        let v = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        v.name = navn
        v.lifetime = .keepAlways
        add(v)
    }

    @discardableResult
    private func be(_ sti: String) -> [String: Any] {
        var svar: [String: Any] = [:]
        let ferdig = expectation(description: sti)
        URLSession.shared.dataTask(with: URL(string: tjener + sti)!) { d, _, e in
            if let d { svar = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:] }
            if let e { print("TJENEREN: \(e)") }
            ferdig.fulfill()
        }.resume()
        wait(for: [ferdig], timeout: 30)
        return svar
    }

    private func skjerm(_ navn: String) -> XCUIElement { return app.descendants(matching: .any)["skjerm-\(navn)"].firstMatch }

    private func vent(_ navn: String, _ sek: Double = 15, _ linje: UInt = #line) {
        let ok = skjerm(navn).waitForExistence(timeout: sek)
        if !ok { bilde("feil-\(navn)"); print("TREET: \(app.debugDescription)") }
        XCTAssertTrue(ok, "Kom aldri til \(navn)", line: linje)
    }

    /// Trykker på en knapp, og ruller ned til den hvis den ikke synes.
    private func trykk(_ navn: String, _ linje: UInt = #line) {
        let k = app.buttons[navn].firstMatch
        XCTAssertTrue(k.waitForExistence(timeout: 10), "Fant ikke «\(navn)»", line: linje)
        for _ in 0..<8 where !k.isHittable { app.swipeUp(velocity: .slow) }
        k.tap()
    }

    /// Klokka spør selv om posisjon og Helse. Ordene avhenger av språket og utgaven, så loggen sier hva som sto der.
    private func svarJa(_ nr: Int) {
        for prosess in ["com.apple.Carousel", "com.apple.NanoHealthPermissions", "com.apple.HealthPrivacyService"] {
            print("SPØRSMÅL \(nr) \(prosess): \(XCUIApplication(bundleIdentifier: prosess).debugDescription.prefix(3000))")
        }
        print("SPØRSMÅL \(nr) appen: \(app.debugDescription.prefix(4000))")
    }

    func testEnHelTur() {
        app.launchArguments = ["-nullstill", "-tjener", tjener]
        be("/sprett?til=1240,1700")
        app.launch()
        vent("meny")
        bilde("01-meny")
        trykk("Hent løype")
        vent("tall")
        XCTAssertEqual(app.staticTexts["tallet"].label, "4719")
        bilde("02-tall")
        be("/send")
        vent("faatt")
        bilde("03-faatt")
        trykk("Hent kartet")
        vent("sedeg", 30)
        bilde("04-sedeg")
        trykk("Jeg har lest det")
        vent("lov")
        bilde("05-lov")
        trykk("Greit")
        Thread.sleep(forTimeInterval: 4)
        bilde("06-posisjon")
        svarJa(1)
        Thread.sleep(forTimeInterval: 3)
        bilde("07-helse")
        svarJa(2)
    }
}

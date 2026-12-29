import CoreLocation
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
        _ = k.waitForExistence(timeout: 4)
        for _ in 0..<8 where !k.exists { app.swipeUp(velocity: .slow) } // i en lang liste finnes ikke linjene før de er rullet fram
        XCTAssertTrue(k.exists, "Fant ikke «\(navn)»", line: linje)
        for _ in 0..<8 where !k.isHittable { app.swipeUp(velocity: .slow) }
        k.tap()
    }

    /// Svarer på det klokka selv spør om. Ordene avhenger av språket og utgaven, så loggen sier hva som sto der.
    private func svarJa(_ navn: String, _ ord: [String], _ til: () -> Bool) {
        let steder = [app, XCUIApplication(bundleIdentifier: "com.apple.Carousel")]
        var brukt: Set<String> = [] // en bryter som er slått på, skal ikke slås av igjen
        for runde in 0..<14 {
            if til() { return }
            let foer = brukt.count
            for q in steder {
                for o in ord where !brukt.contains(o) {
                    let k = q.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@ AND (elementType == %d OR elementType == %d OR elementType == %d)", o, XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.switch.rawValue, XCUIElement.ElementType.cell.rawValue)).firstMatch
                    guard k.exists else { continue }
                    for _ in 0..<6 where !k.isHittable { q.swipeUp(velocity: .slow) }
                    if k.isHittable { print("SPØRSMÅL \(navn): trykker «\(o)»"); bilde("\(navn)-\(runde)"); k.tap(); brukt.insert(o); Thread.sleep(forTimeInterval: 1.5); break }
                }
            }
            if brukt.count == foer && runde > 1 { app.swipeUp(velocity: .slow) } // knappen kan ligge lenger ned
            Thread.sleep(forTimeInterval: 1)
        }
        if !til() { bilde("feil-\(navn)"); for q in steder { print("SPØRSMÅL \(navn), ingen svar: \(q.debugDescription.prefix(6000))") } }
    }

    /// Går fra menyen til klar, med løypa hentet.
    private func hentLoypa(langt: Bool = false) {
        be("/sprett?til=1240,1700")
        app.launchArguments = ["-nullstill", "-tjener", tjener] + (langt ? ["-langt", "ja"] : [])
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
        XCTAssertEqual(app.staticTexts["om-knekk"].label, "Streken knekker på vei til post 2. Følg streken, ikke rett fram.")
        trykk("Jeg har lest det")
        if skjerm("lov").waitForExistence(timeout: 3) {
            bilde("05-lov")
            trykk("Greit")
            Thread.sleep(forTimeInterval: 2)
            svarJa("06-lov", ["Tillat mens appen er i bruk", "Tillat når appen er i bruk", "Når appen er i bruk", "Allow While Using App", "Alle forespurte data nedenfor", "All Requested Data Below", "Se gjennom", "Review", "Neste", "Next", "Tillat", "Allow", "Ferdig", "Done"]) { skjerm("klar").exists }
        }
        vent("klar", 20)
    }

    private func klarTilLop() {
        be("/sprett?til=1240,1700")
        let god = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'GPS: '")).firstMatch
        if !god.waitForExistence(timeout: 25) { gpsHerfra() }
        if !god.waitForExistence(timeout: 40) { bilde("feil-gps"); XCTFail("Klokka fant ikke GPS-en") }
        bilde("07-klar")
        trykk("Løp!")
        if !skjerm("lop").waitForExistence(timeout: 6), app.buttons["Løp!"].exists { print("LAGRET: trykket på Løp! ble borte"); trykk("Løp!") }
        vent("lop")
    }

    private var gps: Timer?

    /// Når simulatoren ikke tar imot stedene fra tjeneren, setter prøven dem selv.
    private func gpsHerfra() {
        print("GPS: prøven setter stedene selv")
        be("/selv")
        gps = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [tjener] _ in
            URLSession.shared.dataTask(with: URL(string: tjener + "/sted")!) { d, _, _ in
                guard let d, let s = (try? JSONSerialization.jsonObject(with: d)) as? [String: Double], let lat = s["lat"], let lon = s["lon"] else { return }
                DispatchQueue.main.async { XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon), altitude: 100, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: Date())) }
            }.resume()
        }
    }

    override func tearDown() { gps?.invalidate(); gps = nil }

    /// Venter til teksten nederst på kartet passer.
    private func nede(_ tekst: String, _ sek: Double = 60, _ linje: UInt = #line) {
        let t = app.staticTexts.matching(NSPredicate(format: "identifier == 'nede' AND label CONTAINS %@", tekst)).firstMatch
        XCTAssertTrue(t.waitForExistence(timeout: sek), "Så aldri «\(tekst)»", line: linje)
    }

    /// Vrir på hjulet. 1 er en hel runde, og under 0 er ned.
    private func hjul(_ runder: Double) { XCUIDevice.shared.rotateDigitalCrown(delta: runder, velocity: .default) }

    private func verdi() -> [Double] {
        return (app.descendants(matching: .any)["flytt"].firstMatch.value as? String ?? "").split(separator: " ").compactMap { Double($0) }
    }

    private func dra(_ fra: CGVector, _ til: CGVector) {
        app.coordinate(withNormalizedOffset: fra).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: til), withVelocity: .fast, thenHoldForDuration: 0)
    }

    func testEnHelTur() {
        hentLoypa()
        klarTilLop()
        bilde("08-strekket")
        XCTAssertFalse(app.staticTexts["knekker"].exists) // det første strekket er rett

        // feil post først
        be("/gaa?til=1120,1620&fart=4")
        vent("feilpost", 60)
        bilde("09-feil-post")
        app.tap() // stille, og tilbake til kartet
        vent("lop")
        be("/gaa?til=1165,1690&fart=4")
        vent("tatt", 60)
        bilde("10-post-1")
        nede("2 · kode 32", 20)
        XCTAssertTrue(app.staticTexts["knekker"].waitForExistence(timeout: 5))
        bilde("10-streken-knekker")

        // hjulet bytter side
        func side() -> String {
            let s = app.staticTexts["side"].firstMatch
            if s.exists { return s.label }
            let n = app.staticTexts["nede"].firstMatch
            return n.exists ? (n.value as? String ?? "") : "?"
        }
        var sett = [side()]
        for i in 0..<14 {
            hjul(0.12)
            Thread.sleep(forTimeInterval: 0.5)
            let s = side()
            if !sett.contains(s) { sett.append(s); bilde("11-\(i)-\(s.replacingOccurrences(of: "?", with: "ukjent"))") }
        }
        print("HJULET fram: \(sett)")
        bilde("12-hjul-fram")
        hjul(-4)
        Thread.sleep(forTimeInterval: 1)
        print("HJULET tilbake: \(side())")
        bilde("13-hjul-tilbake")
        continueAfterFailure = true // resten av turen prøves også
        XCTAssertGreaterThanOrEqual(sett.count, 5, "Hjulet bytter ikke side: \(sett)")
        XCTAssertEqual(side(), sett[0], "Hjulet kommer ikke tilbake til kartet")
        continueAfterFailure = false

        // se på kartet: hjulet zoomer og fingeren flytter
        dra(CGVector(dx: 0.85, dy: 0.5), CGVector(dx: 0.2, dy: 0.5))
        vent("valg")
        bilde("13-valg")
        trykk("Se på kartet")
        vent("kart")
        Thread.sleep(forTimeInterval: 1)
        bilde("14-kart")
        let foer = verdi()
        XCTAssertEqual(foer.count, 3)
        hjul(0.4)
        Thread.sleep(forTimeInterval: 1)
        let zoomet = verdi()
        XCTAssertGreaterThan(zoomet[2], foer[2], "Hjulet opp skal gi et nærmere kart")
        dra(CGVector(dx: 0.7, dy: 0.6), CGVector(dx: 0.3, dy: 0.4))
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertNotEqual(verdi()[0], zoomet[0], "Fingeren flyttet ikke kartet")
        bilde("15-kart-flyttet")
        app.buttons["Lukk"].tap()
        vent("lop")

        // går seg bort, og følger sporet tilbake
        be("/gaa?til=1090,1760;1040,1740&fart=4")
        Thread.sleep(forTimeInterval: 42)
        dra(CGVector(dx: 0.85, dy: 0.5), CGVector(dx: 0.2, dy: 0.5))
        trykk("Vis veien tilbake")
        vent("hvorTil")
        bilde("16-hvor-vil-du")
        let post = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Post 1'")).firstMatch
        XCTAssertTrue(post.waitForExistence(timeout: 5))
        post.tap()
        vent("tilbake")
        Thread.sleep(forTimeInterval: 1)
        bilde("17-tilbake")
        let kart = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'kart'")).firstMatch
        hjul(-0.5)
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertEqual(kart.value as? String, "hele veien")
        bilde("17-hele-veien")
        hjul(0.5)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(kart.value as? String, "nær")
        be("/gaa?til=1090,1760;1165,1690&fart=4")
        Thread.sleep(forTimeInterval: 8)
        bilde("18-paa-vei-tilbake")
        vent("framme", 60)
        bilde("19-framme")

        // en annen app er framme når posten blir tatt
        app.tap()
        vent("lop", 15)
        be("/hjem")
        Thread.sleep(forTimeInterval: 3)
        bilde("20-en-annen-app")
        be("/gaa?til=1120,1620&fart=4")
        Thread.sleep(forTimeInterval: 45)
        be("/app")
        nede("3 · kode 33", 20)
        bilde("21-post-2-tatt-i-bakgrunnen")

        // appen stopper midt i løpet
        app.terminate()
        Thread.sleep(forTimeInterval: 3)
        app.launchArguments = ["-tjener", tjener]
        app.launch()
        Thread.sleep(forTimeInterval: 12) // klokka starter appen selv også, fordi en økt var i gang
        bilde("22-gaar-videre")
        if skjerm("videre").exists { trykk("Til kartet") } // den går også over til kartet av seg selv
        nede("3 · kode 33", 20)
        be("/gaa?til=1195,1585&fart=4")
        vent("tatt", 60)
        be("/gaa?til=1240,1650&fart=4")
        vent("resultat", 60)
        bilde("23-resultat")
        XCTAssertEqual(app.staticTexts["tatte"].label.replacingOccurrences(of: "\u{A0}", with: " "), "3 av 3 poster")
        trykk("Videre")
        vent("lagre")
        bilde("24-lagre")
        trykk("Ja, i Trening")
        blirLagret("hel tur")
        bilde("25-lagret")
        trykk("Ferdig")
        vent("meny")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kort løype'")).firstMatch.exists, "Løypa ligger på klokka")
    }

    /// Et nei til Helse stopper ikke løpet. Slik kan det også bli på klokka til et barn uten egen iPhone.
    /// Trenger en klokke der appen ikke har spurt om noe ennå, så prov.sh legger inn appen på nytt først.
    func testUtenHelse() {
        be("/sprett?til=1240,1700")
        app.launchArguments = ["-nullstill", "-tjener", tjener]
        app.launch()
        vent("meny")
        trykk("Hent løype")
        vent("tall")
        be("/send")
        vent("faatt")
        trykk("Hent kartet")
        vent("sedeg", 30)
        trykk("Jeg har lest det")
        vent("lov")
        trykk("Greit")
        svarJa("40-lov", ["Tillat mens appen er i bruk"]) { app.staticTexts["Helsetilgang"].exists || XCUIApplication(bundleIdentifier: "com.apple.Carousel").staticTexts["Helsetilgang"].exists }
        bilde("41-helse")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.13, dy: 0.12)).tap() // krysset
        svarJa("42-varsler", ["Tillat", "Allow"]) { skjerm("klar").exists }
        vent("klar", 20)
        Thread.sleep(forTimeInterval: 3)
        app.swipeUp()
        bilde("43-klar-uten-helse")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'ikke lov til å bruke Helse'")).firstMatch.exists)
        app.swipeDown()
        trykk("Løp!")
        vent("lop")
        be("/hjem")
        Thread.sleep(forTimeInterval: 3)
        be("/gaa?til=1165,1690&fart=4")
        Thread.sleep(forTimeInterval: 32)
        bilde("44-post-1-i-bakgrunnen")
        be("/app")
        nede("2 · kode 32", 20)
        bilde("45-tilbake-i-appen")

        // avslutter uten å lagre
        dra(CGVector(dx: 0.85, dy: 0.5), CGVector(dx: 0.2, dy: 0.5))
        vent("valg")
        trykk("Avslutt")
        vent("bekreft")
        Thread.sleep(forTimeInterval: 1)
        trykk("Ja")
        vent("resultat")
        trykk("Videre")
        vent("lagre")
        trykk("Nei")
        vent("bekreft")
        Thread.sleep(forTimeInterval: 1)
        trykk("Ja")
        vent("meny")
    }

    /// Apple Helse svarer av og til sent, og en sjelden gang aldri. Turen skal aldri bli borte, og aldri ligge der to ganger.
    /// prov.sh ser etterpå i loggen at hver tur ligger i Trening én gang.
    func testLagring() {
        hentLoypa(langt: true)
        for i in 1...5 {
            kortTur()
            blirLagret("tur \(i)")
            trykk("Ferdig")
            vent("meny")
            apneLoypa()
        }

        // lagringen feiler. Klokka prøver selv én gang til, så løperen trenger ikke å få vite det
        paaNytt("feil")
        kortTur()
        blirLagret("feil")

        // Helse lagrer turen, men svarer etter fristen
        paaNytt("sen")
        kortTur()
        vent("lagrer")
        bilde("51-lagrer")
        XCTAssertTrue(app.staticTexts["tiden"].exists && app.staticTexts["tatte"].exists, "Resultatet mangler")
        XCTAssertEqual(utfall(), "ikkeLagret")
        bilde("50-ikke-lagret")
        blirLagret("sen")
        bilde("52-lagret-sent")

        // det samme, men appen stopper før svaret kommer
        paaNytt("sen")
        kortTur()
        vent("lagrer")
        Thread.sleep(forTimeInterval: 4)
        app.terminate()
        Thread.sleep(forTimeInterval: 3)
        app.launchArguments = ["-tjener", tjener]
        app.launch()
        // klokka kan starte appen flere ganger etter et stopp. Da er turen lagret første gang, og menyen er framme
        blirLagret("etter stopp", ellerMeny: true)
        bilde("53-lagret-etter-stopp")

        paaNytt("aldri")
        kortTur()
        XCTAssertEqual(utfall(), "ikkeLagret")
        blirLagret("aldri")

        // sier løperen nei, skal ingenting ligge i Trening
        paaNytt("")
        kortTur(lagre: false)
        trykk("Nei")
        vent("bekreft")
        Thread.sleep(forTimeInterval: 1)
        trykk("Ja")
        vent("meny")

        paaNytt("dobbelt")
        kortTur()
        blirLagret("dobbelt")

        // økten lar seg ikke avslutte. Turen lagres likevel, og neste løp går som vanlig
        paaNytt("henger")
        for _ in 0..<2 {
            kortTur()
            blirLagret("henger")
            trykk("Ferdig")
            vent("meny")
            apneLoypa()
        }
        Thread.sleep(forTimeInterval: 6)
        bilde("54-ferdig")
    }

    /// Det løperen får vite: «lagret» eller «ikkeLagret». Klokka skal si fra innen 25 sekunder. Blir skjermen stående uten beskjed, feiler prøven.
    @discardableResult
    private func utfall(_ ellerMeny: Bool = false, _ linje: UInt = #line) -> String {
        let slutt = Date().addingTimeInterval(35)
        while Date() < slutt {
            for s in ["lagret", "ikkeLagret"] + (ellerMeny ? ["meny"] : []) where skjerm(s).exists { return s }
            Thread.sleep(forTimeInterval: 0.5)
        }
        bilde("feil-uten-beskjed")
        XCTFail("Klokka sa verken at turen var lagret, eller at den ikke var det", line: linje)
        return ""
    }

    /// Turen skal bli lagret, enten med en gang eller når løperen har fått beskjed og prøver igjen. Begge deler er riktig når Helse er treg.
    /// Hvor mange som ligger i Trening, ser prov.sh etterpå.
    private func blirLagret(_ navn: String, ellerMeny: Bool = false, _ linje: UInt = #line) {
        for forsoek in 0..<5 {
            let u = utfall(ellerMeny, linje)
            if u != "ikkeLagret" {
                print("LAGRET \(navn), etter \(forsoek) trykk på «Prøv igjen»")
                Thread.sleep(forTimeInterval: 2)
                svarVarsler()
                return
            }
            svarVarsler() // ligger oppå knappene
            XCTAssertTrue(app.staticTexts["tiden"].exists, "Tiden mangler", line: linje)
            if forsoek == 4 { break }
            let k = app.buttons["Prøv igjen"].firstMatch
            if k.exists && k.isHittable { k.tap() } // den kan bli lagret akkurat nå
            Thread.sleep(forTimeInterval: 1.5)
        }
        // Helse på klokka kan ha stoppet helt. prov.sh ser om det stemmer, starter klokka på nytt, og ser at turen da blir lagret
        for _ in 0..<4 where !(app.staticTexts["av-og-paa"].exists && app.staticTexts["av-og-paa"].isHittable) { app.swipeUp(velocity: .slow) }
        bilde("55-av-og-paa")
        XCTAssertTrue(app.staticTexts["av-og-paa"].exists, "Løperen får ikke vite hva som hjelper", line: linje)
        XCTFail("HELSE STILLE: \(navn)", line: linje)
    }

    /// Har økten hengt seg, spør klokka om lov til å sende varsler.
    private func svarVarsler() {
        for q in [app, XCUIApplication(bundleIdentifier: "com.apple.Carousel")] {
            let k = q.buttons["Tillat"].firstMatch
            guard k.exists else { continue }
            for _ in 0..<6 where !k.isHittable { q.swipeUp(velocity: .slow) }
            print("LAGRET: sa ja til varsler")
            bilde("56-varsler")
            k.tap()
            Thread.sleep(forTimeInterval: 1.5)
            return
        }
    }

    private func paaNytt(_ helse: String) {
        Thread.sleep(forTimeInterval: 6) // så loggen rekker å telle
        app.terminate()
        Thread.sleep(forTimeInterval: 2)
        app.launchArguments = ["-tjener", tjener, "-helse", helse]
        app.launch()
        vent("meny", 30)
        Thread.sleep(forTimeInterval: 1)
        svarVarsler()
        apneLoypa()
    }

    private func apneLoypa() {
        let l = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kort løype'")).firstMatch
        for _ in 0..<6 where !l.exists || !l.isHittable { app.swipeUp(velocity: .slow) }
        l.tap()
        vent("sedeg")
        trykk("Jeg har lest det")
        vent("klar", 20)
    }

    /// Løper litt, avslutter og sier ja til Trening.
    private func kortTur(lagre: Bool = true) {
        klarTilLop()
        be("/gaa?til=1220,1690&fart=4")
        Thread.sleep(forTimeInterval: 8)
        dra(CGVector(dx: 0.85, dy: 0.5), CGVector(dx: 0.2, dy: 0.5))
        vent("valg")
        trykk("Avslutt")
        vent("bekreft")
        Thread.sleep(forTimeInterval: 1)
        trykk("Ja")
        vent("resultat")
        trykk("Videre")
        vent("lagre")
        if lagre { trykk("Ja, i Trening") }
    }

    /// Når noe går galt med nettet, får løperen vite hva han skal gjøre.
    func testNettetSvikter() {
        be("/styr?hva=ny-503")
        app.launchArguments = ["-nullstill", "-tjener", tjener]
        app.launch()
        vent("meny")
        trykk("Hent løype")
        vent("stopp")
        XCTAssertTrue(app.staticTexts["stopp-tekst"].label.contains("Vent litt"))
        be("/styr")
        trykk("Nytt tall")
        vent("tall")
        app.terminate()
        app.launchArguments = ["-nullstill", "-tjener", "http://127.0.0.1:9"] // der svarer ingen
        app.launch()
        vent("meny")
        trykk("Hent løype")
        vent("stopp", 40)
        bilde("30-uten-nett")
        XCTAssertTrue(app.staticTexts["stopp-tekst"].label.contains("uten nett"))
    }
}

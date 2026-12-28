import CoreLocation
import XCTest

/// Bruker appen slik en løper gjør det: svarer på spørsmålene fra telefonen, starter et løp, låser telefonen og går.
/// Det appen skrev ned imens (Krok.swift), ser prov.sh over etterpå.
final class SkjermProver: Prover {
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
        let ferdig = ventStille(her, 120, vandrer: true) { tekst("Alt er riktig").exists || tekst("er feil").exists }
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

    /// Siden åpner «Varsler ved postene», og løperen prøver et varsel.
    func test9Varselvalg() throws {
        let kode = "while (!window.okartHendelse) await new Promise(ok => setTimeout(ok, 100)); webkit.messageHandlers.okartApp.postMessage(JSON.stringify({ v: 1, id: 7, hva: 'innstillinger.apne', data: { hva: 'lyd' } })); return 1"
        start(["-nullstill", "-side", "/bro/prove/index.html", "-js64", b64(kode)])
        let hoyest = app.buttons["Høyest"].firstMatch
        XCTAssertTrue(hoyest.waitForExistence(timeout: 40))
        XCTAssertTrue(hoyest.isSelected && app.buttons["Kraftig"].isSelected, "Det kraftigste er det vanlige")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Appen kan ikke skru opp telefonen'")).firstMatch.exists)
        bilde("09-varselvalg")
        app.buttons["Lav"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        app.buttons["Av"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.staticTexts["Lav lyd og ingen risting: da er det lett å gå forbi en post."].waitForExistence(timeout: 5))
        bilde("09b-varselvalg-lav")
        app.buttons["Kraftig"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Høyest"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        app.staticTexts["Mål"].tap()
        Thread.sleep(forTimeInterval: 3)
        app.navigationBars.firstMatch.tap() // stopper det
        Thread.sleep(forTimeInterval: 1)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(side.buttons["Start"].waitForExistence(timeout: 10))
    }

    /// Et barn holder hjelpeknappen på siden mens den første posten tas. Varselet holdes tilbake, og posten telles.
    func test10Stille() throws {
        let punkter = try spor(0), kode = """
        const vent = ms => new Promise(ok => setTimeout(ok, ms)), be = (id, ms) => webkit.messageHandlers.okartApp.postMessage(JSON.stringify({ v: 1, id, hva: 'trygg.stille', data: { ms } }));
        while (document.title !== 'går') await vent(100);
        await vent(5000); be(901, 15000); await vent(10000); be(902, 15000); await vent(10000); be(903, 9000); return 'stille';
        """
        staa(punkter[0])
        start(["-nullstill", "-side", "/vis?prove=1&hav=1", "-js64", b64(kode)])
        startLopet(punkter[0])
        gaa(punkter[...])
        XCTAssertTrue(ventStille(punkter.last!, 25) { tekst("I mål på").exists }, "Løpet kom ikke i mål: \(alleTekster)")
        _ = ventStille(punkter.last!, 11) { false }
    }

    /// De ekte sidene. Krever nett.
    func test11Samle() throws {
        let punkter = try spor(1)
        staa(punkter[0])
        start(["-nullstill", "-side", "/vis?prove=samle"])
        let knapp = side.buttons["Start"], merk = side.buttons["Merk her"]
        XCTAssertTrue(ventStille(punkter[0], 60) { knapp.exists }, alleTekster)
        XCTAssertTrue(ventStille(punkter[0], 30) {
            if knapp.exists { knapp.tap() }
            return merk.waitForExistence(timeout: 3)
        }, alleTekster)
        merk.tap()
        XCTAssertTrue(ventStille(punkter[0], 20) { tekst("1 merker").exists }, alleTekster)
        laas()
        gaa(punkter[..<45])
        laas() // tenner skjermen
        Thread.sleep(forTimeInterval: 1)
        bilde("30-sporet-laast")
        XCTAssertTrue(system.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'O-kart husker hvor du går'")).firstMatch.exists, "Varselet om turen mangler på låst skjerm")
        laas()
        app.terminate()
        print("STOPPET etter 45 målinger")
        gaa(punkter[45..<55])
        // Nettsiden ber om den samme turen igjen når telefonen har stoppet appen. Prøvesiden gjør ikke det selv
        let kode = """
        const vent = ms => new Promise(ok => setTimeout(ok, ms)), svar = {};
        while (!window.okartHendelse) await vent(100);
        const f = window.okartHendelse; window.okartHendelse = t => { const m = JSON.parse(t); if (m.id > 900000000000) svar[m.id] = m; else f(t); };
        let nr = 900000000000; const be = async (hva, data = {}) => { const id = ++nr; webkit.messageHandlers.okartApp.postMessage(JSON.stringify({ v: 1, id, hva, data })); while (!svar[id]) await vent(50); return svar[id].data; };
        const t = await be('logg.tilstand'); if (t.gaar || t.slutt !== null) return 'gal tilstand';
        const n = await be('logg.start', { id: t.id, hvem: t.hvem, sti: '/vis?prove=samle', side: t.side }); return n.gaar && n.antall === t.antall ? 'samme tur' : 'ny tur';
        """
        start(["-js64", b64(kode)])
        let slutt = side.buttons["Avslutt"]
        XCTAssertTrue(ventStille(punkter[55], 40, vandrer: true) { tekst("1 merker").exists && slutt.exists }, "Turen gikk ikke videre: \(alleTekster)")
        bilde("31-sporet-igjen")
        laas()
        gaa(punkter[55..<85])
        app.activate()
        XCTAssertTrue(slutt.waitForExistence(timeout: 20))
        slutt.tap()
        XCTAssertTrue(tekst("Turen er slutt").waitForExistence(timeout: 20), alleTekster)
        let antall = Int(tekst(" steder").label.prefix { $0.isNumber }) ?? 0
        print("SPORET \(antall) steder")
        XCTAssertGreaterThan(antall, 65, "Appen mistet steder med skjermen av")
        side.buttons["Slett sporet"].tap()
        XCTAssertTrue(knapp.waitForExistence(timeout: 20), alleTekster)
    }

    /// Det en nettvisning mangler: en ny fane, og et spørsmål før løperen går fra noe som ikke er lagret.
    func test12Faner() throws {
        let kode = """
        const a = document.createElement('a'), b = document.createElement('a');
        a.textContent = 'Ny fane'; a.href = '/ruter?prove=1'; a.target = '_blank'; b.textContent = 'Gå herfra'; b.href = '/vilkar';
        const u = document.createElement('a'); u.textContent = 'Fremmed fane'; u.href = 'https://example.com/'; u.target = '_blank';
        document.querySelector('h1').after(a, ' ', b, ' ', u); addEventListener('beforeunload', h => h.preventDefault()); return 1
        """
        start(["-nullstill", "-side", "/bro/prove/index.html", "-js64", b64(kode)])
        let ny = side.links["Ny fane"]
        XCTAssertTrue(ny.waitForExistence(timeout: 60))
        ny.tap()
        let lukk = app.buttons["Lukk"]
        XCTAssertTrue(lukk.waitForExistence(timeout: 20), "Ingen ny fane")
        XCTAssertTrue(app.webViews.staticTexts["Hvor løp du?"].firstMatch.waitForExistence(timeout: 20))
        bilde("32-ny-fane")
        lukk.tap()
        XCTAssertTrue(ny.waitForExistence(timeout: 10), "Siden under er borte")
        // En lenke ut i en ny fane åpnes i nettleseren, og det blir ingen tom fane igjen
        side.links["Fremmed fane"].tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 60), "Safari åpnet seg ikke")
        app.activate()
        XCTAssertTrue(ny.waitForExistence(timeout: 20))
        XCTAssertFalse(lukk.exists, "En tom fane ble stående")
        side.links["Gå herfra"].tap()
        let sporsmaal = app.alerts["Vil du gå herfra?"]
        XCTAssertTrue(sporsmaal.waitForExistence(timeout: 20))
        bilde("33-ikke-lagret")
        sporsmaal.buttons["Avbryt"].tap()
        XCTAssertTrue(ny.exists)
    }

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

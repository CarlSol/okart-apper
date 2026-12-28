import XCTest
@testable import Kjerne

final class SparingTests: XCTestCase {
    /// Går løperen, eller er målingene dårlige, skal GPS-en alltid gi alt.
    func testFullInnsatsNaarLoperenErIBevegelse() {
        var s = Sparing(fra: 0, grov: 25)
        for t in 0..<3600 {
            s.maaling(x: Double(t) * 0.5, y: 0, feil: 5, tid: Int64(t) * 1000)
            XCTAssertEqual(s.innsats(Int64(t) * 1000), .full, "\(t)")
        }
    }

    func testRoligNaarLoperenHarStaattStilleITominutter() {
        var s = Sparing(fra: 0, grov: 25)
        for t in 0..<200 {
            s.maaling(x: Double(t % 3) * 2, y: 0, feil: 6, tid: Int64(t) * 1000)
            XCTAssertEqual(s.innsats(Int64(t) * 1000), t < 120 ? .full : .rolig, "\(t)")
        }
        s.maaling(x: 14, y: 0, feil: 6, tid: 200_000)
        XCTAssertEqual(s.innsats(200_000), .full, "Løperen går igjen")
    }

    func testEtGammeltStedVedStartGirIkkeRolig() {
        var s = Sparing(fra: 1_000_000, grov: 25)
        s.maaling(x: 0, y: 0, feil: 5, tid: 800_000)
        s.maaling(x: 0, y: 0, feil: 5, tid: 1_001_000)
        XCTAssertEqual(s.innsats(1_001_000), .full)
    }

    func testDaarligeMaalingerGirFullInnsatsMedEnGang() {
        var s = Sparing(fra: 0, grov: 25)
        for t in 0..<200 { s.maaling(x: 0, y: 0, feil: 6, tid: Int64(t) * 1000) }
        XCTAssertEqual(s.innsats(200_000), .rolig)
        s.maaling(x: 1, y: 0, feil: 18, tid: 201_000)
        XCTAssertEqual(s.innsats(201_000), .full)
        s.maaling(x: 1, y: 0, feil: 6, tid: 202_000)
        XCTAssertEqual(s.innsats(202_000), .rolig)
        XCTAssertEqual(s.innsats(215_000), .full, "Ingen måling på ti sekunder")
    }

    func testHvilerHalveTidenNaarGpsenHarLettITiMinutter() {
        var s = Sparing(fra: 0, grov: 25)
        s.maaling(x: 0, y: 0, feil: 5, tid: 0)
        for t in 1..<600 { XCTAssertEqual(s.innsats(Int64(t) * 1000), .full, "\(t)") }
        let hviler = (600..<1200).filter { s.innsats(Int64($0) * 1000) == .hvile }.count
        XCTAssertEqual(hviler, 300)
        for (feil, svar) in [(-1.0, Innsats.hvile), (100.0, .hvile), (8.0, .full)] { // bare en måling reglene kan bruke, vekker den
            s.maaling(x: 0, y: 0, feil: feil, tid: 1_210_000)
            XCTAssertEqual(s.innsats(1_210_000), svar)
        }
    }
}

/// Det Apple krever i filene til appen, og ordene løperen får se der.
final class FileneTests: XCTestCase {
    private func plist(_ fil: String) throws -> [String: Any] {
        let d = try Data(contentsOf: ROT.appendingPathComponent("apple/Okart/" + fil))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any])
    }

    func testOrdeneOmPosisjonErDeSammeSomIFellesTekster() throws {
        let info = try plist("Info.plist"), ord = Ord(try lesTekst("felles/tekster/nb.json"))
        XCTAssertEqual(info["NSLocationWhenInUseUsageDescription"] as? String, ord.gi("lov_posisjon_trygg"))
        XCTAssertEqual((info["NSLocationTemporaryUsageDescriptionDictionary"] as? [String: String])?["lop"], ord.gi("lov_noyaktig_trygg"))
        XCTAssertNil(info["NSLocationAlwaysAndWhenInUseUsageDescription"], "Vi ber aldri om posisjonen hele tiden")
        XCTAssertNil(info["NSAppTransportSecurity"], "Ingen unntak fra https")
        XCTAssertEqual(info["WKAppBoundDomains"] as? [String], [String(VAAR.dropFirst("https://".count))])
        XCTAssertEqual(info["UIBackgroundModes"] as? [String], ["location", "audio"])
    }

    func testPersonvernfilenSierDetSammeSomPersonvernsiden() throws {
        let p = try plist("App/PrivacyInfo.xcprivacy")
        XCTAssertEqual(p["NSPrivacyTracking"] as? Bool, false)
        let samlet = try XCTUnwrap(p["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let sted = samlet.filter { ($0["NSPrivacyCollectedDataType"] as? String ?? "").contains("Location") }
        XCTAssertEqual(sted.map { $0["NSPrivacyCollectedDataType"] as? String }, ["NSPrivacyCollectedDataTypePreciseLocation"], "Trygg trening sender stedet, og «Her er jeg» gjør det når løperen trykker Send")
        XCTAssertEqual(sted.first?["NSPrivacyCollectedDataTypeLinked"] as? Bool, true)
        XCTAssertEqual(sted.first?["NSPrivacyCollectedDataTypePurposes"] as? [String], ["NSPrivacyCollectedDataTypePurposeAppFunctionality"])
        XCTAssertFalse(try lesTekst("felles/tekster/nb.json").contains("Posisjonen blir på telefonen"), "Da ville teksten si noe annet enn filen")
        XCTAssertTrue(samlet.allSatisfy { $0["NSPrivacyCollectedDataTypeTracking"] as? Bool == false })
    }

    /// Valgene i innstillingene på telefonen er de samme som i appen, og det kraftigste er det vanlige.
    func testValgeneIInnstillingene() throws {
        let valg = try XCTUnwrap(try plist("App/Settings.bundle/Root.plist")["PreferenceSpecifiers"] as? [[String: Any]]).filter { $0["Key"] != nil }, ord = Ord(try lesTekst("felles/tekster/nb.json")), kode = try lesTekst("apple/Okart/App/Signal.swift")
        XCTAssertEqual(valg.map { $0["Key"] as? String }, ["lydstyrke", "risting"])
        for (v, (navn, alle)) in zip(valg, [("varsler_styrke", Lydstyrke.allCases.map(\.rawValue)), ("varsler_rist", Risting.allCases.map(\.rawValue))]) {
            XCTAssertEqual(v["Values"] as? [String], alle)
            XCTAssertEqual(v["DefaultValue"] as? String, alle[0])
            XCTAssertEqual(v["Titles"] as? [String], alle.map { ord.gi("\(navn)_\($0)") })
            XCTAssertTrue(kode.contains("\"\(v["Key"] as? String ?? "?")\""))
        }
    }

    /// Bare Mapper.swift lager mapper, så ingen ny mappe med steder glemmer sikkerhetskopien. Krok er bare med i prøvene.
    func testAlleMappeneErUtenSikkerhetskopi() throws {
        for f in ["Motor", "TryggMotor", "TurMotor"] {
            let kode = try lesTekst("apple/Okart/App/\(f).swift")
            XCTAssertTrue(kode.contains("egenMappe(") && kode.contains("utenKopi"), f)
            XCTAssertFalse(kode.contains("applicationSupportDirectory"), f)
        }
    }

    func testRettigheteneErBareDisseTo() throws {
        let r = try plist("Okart.entitlements")
        XCTAssertEqual(r["com.apple.developer.associated-domains"] as? [String], ["applinks:omap.stromberg.no"])
        XCTAssertEqual(r.keys.sorted(), ["com.apple.developer.associated-domains", "com.apple.developer.usernotifications.time-sensitive"])
    }
}

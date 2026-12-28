import XCTest
@testable import Kjerne

/// De samme sakene som AdresserTest.kt i android/.
final class AdresserTests: XCTestCase {
    func testBareVaarEgenAdresseVisesIAppen() {
        for s in ["", "/", "/vis?k=12&l=3#samle", "/inn", "/inn#kode", "/inn.html", "/konto", "/vilkar?til=%2F", "/personvern", "/manual", "/manual/bilder/1.webp", "/forside", "/ruter", "/ruter?k=12&l=3#lop=3f0c8a52", "/slett", "/melding", "/endringer", "/endringer/bilder/1.webp", "/trygg/barn"] { XCTAssertEqual(vei(VAAR + s), .her, s) }
        let fremmede = [
            "https://omap.stromberg.no.eksempel.no/", VAAR + "@" + "eksempel.no/", "https://omap.stromberg.no:8443/", "https://eksempel.no/https://omap.stromberg.no/", "https://o-kart.stromberg.no/",
            "https://OMAP.stromberg.no.eksempel.no/vis", "http://omap.stromberg.no/", "https://accounts.google.com/o/oauth2/v2/auth", "https://noe.cloudflareaccess.com/", VAAR + "\\@" + "eksempel.no/", "https://omap.stromberg.nok/", VAAR + "/\u{338}x",
        ]
        for url in fremmede {
            XCTAssertFalse(erVaar(url), url)
            XCTAssertEqual(vei(url, prove: true), .ut, url)
        }
    }

    func testDetSomIkkeErEnNettadresseAapnesIkke() {
        for url in ["javascript:alert(1)", "file:///private/var/x", "okart://noe", "itms-services://x", "data:text/html,x", "blob:\(VAAR)/x", "about:blank", ""] { XCTAssertEqual(vei(url), .stopp, url) }
        XCTAssertEqual(vei("\(VAAR)/vis/../rediger"), .stopp)
    }

    func testBareEtNummerKanRinges() {
        for url in ["tel:+4700000", "tel:113", "tel:+47 000 00", "tel:+47%20000%2000"] { XCTAssertEqual(vei(url), .ring, url) }
        for url in ["tel:", "tel:12", "tel:*21*99%23", "tel:113;x=1", "tel:113\n", "telprompt:113", "sms:113", "facetime:113"] { XCTAssertEqual(vei(url), .stopp, url) }
        XCTAssertTrue(erTrygg(VAAR + "/trygg/barn?x=1"))
        for url in [VAAR + "/", VAAR + "/inn?til=/trygg/barn", "https://eksempel.no/trygg/barn"] { XCTAssertFalse(erTrygg(url), url) }
    }

    func testAlleSideneVaareVisesIAppenOgInnloggingenHosAndreGjorDetIkke() {
        for s in ["/rediger?k=1#meldt", "/loyper?k=1&skriv=1", "/skriv-ut?k=1", "/nytt", "/styring", "/klubbkart?k=1", "/resultater", "/trygg/trener", "/noe-nytt"] { XCTAssertEqual(vei(VAAR + s), .her, s) }
        for s in ["/api/kart", "/bro/prove/"] { XCTAssertEqual(vei(VAAR + s), .stopp, "\(s) er ikke en side") }
        for s in ["/inn/google?til=%2F", "/inn/microsoft", "/inn/google/svar?code=x", "/logginn?til=%2F"] { XCTAssertEqual(vei(VAAR + s), .innlogging, s) }
        XCTAssertEqual(vei("\(VAAR)/bro/prove/", prove: true), .her)
    }

    /// Fasiten i felles/bro/funksjoner.md: alle adressene der skal åpnes i appen, unntatt innloggingen hos andre.
    func testFasitenOverFunksjonene() throws {
        let rader = try lesTekst("felles/bro/funksjoner.md").split(separator: "\n").filter { $0.hasPrefix("| ") }.map { $0.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } }.filter { $0.count > 2 && $0[1].hasPrefix("`/") }
        XCTAssertGreaterThan(rader.count, 15)
        for r in rader { XCTAssertEqual(vei(VAAR + r[1].replacingOccurrences(of: "`", with: "")), r[2].hasPrefix("ja") ? .her : .innlogging, r[0]) }
    }

    func testNavnetPaaEnNedlastingKanAlltidLagres() {
        XCTAssertEqual(lagbartNavn("Løype 2 1:10000.pdf"), "Løype 2 1-10000.pdf")
        XCTAssertEqual(lagbartNavn("/../x"), "-..-x")
        XCTAssertEqual(lagbartNavn(" ... "), "O-kart")
        XCTAssertEqual(lagbartNavn(String(repeating: "x", count: 300) + ".omap").count, 120)
        XCTAssertTrue(lagbartNavn(String(repeating: "x", count: 300) + ".omap").hasSuffix(".omap"))
    }

    func testDetSidenSenderBlirIkkeTilEnAnnenFilEllerEtAnnetSted() {
        XCTAssertTrue(erSti("/vis?k=12&l=8b1d6f0e"))
        for s in ["//eksempel.no/", "/vis", "/vis?", "/visk=1", "https://eksempel.no", "/vis?k=1#x", "/vis?k=1\n"] { XCTAssertFalse(erSti(s), s) }
        for s in ["../x", "", "3F0C8A52-7d1e-4b6f-9a55-2c1d0e8b7a64", "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64/..", "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64\n"] { XCTAssertFalse(erUuid(s), s) }
        XCTAssertEqual(filnavn("Prøveløypa 2025-12-25.gpx"), "Prøveløypa 2025-12-25.gpx")
        for s in ["../x.gpx", "a/b", ".skjult", "", "a\\b", String(repeating: "x", count: 200)] { XCTAssertNil(filnavn(s), s) }
        XCTAssertTrue(erFilslag("application/gpx+xml"))
        for s in ["", "tekst", "text/plain\r\nX: y", "../x"] { XCTAssertFalse(erFilslag(s), s) }
    }
}

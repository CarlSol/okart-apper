import XCTest
@testable import Kjerne

final class Turprove: Turverden {
    var klokke: Int64 = 1_766_660_400_000
    var stengtMed: String?, folger = false
    var sendt: [(hva: String, data: Json)] = [], borte: [Bool] = []
    func naa() -> Int64 { klokke }
    func stengt() -> String? { stengtMed }
    func folg(_ tur: Tur) -> Bool { folger = true; return true }
    func slipp() { folger = false }
    func send(_ hva: String, _ data: Json) { sendt.append((hva, data)) }
    func gpsEndret(_ b: Bool) { borte.append(b) }
}

/// De samme sakene som TurerTest.kt i android/.
final class TurerTests: XCTestCase {
    private let ID = "3f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64"
    private var mappe = URL(fileURLWithPath: "/"), verden = Turprove()
    private var den: Json { .av(("id", .tekst(ID))) }

    override func setUp() {
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        verden = Turprove()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: mappe) }

    private func turer() -> Turer { Turer(mappe, verden) }
    private func data(_ id: String? = nil) -> Json { .av(("id", .tekst(id ?? ID)), ("hvem", .tekst("1-7")), ("sti", .tekst("/vis?k=12")), ("side", .av(("kart", .nr(12))))) }

    private func gaa(_ t: Turer, _ sekunder: Int, feil: Double = 5) {
        for i in 0..<sekunder {
            verden.klokke += 1000
            t.sted(lon: -27.4 + Double(i) * 1e-5, lat: 65.1, feil: feil, tid: verden.klokke)
            t.tikk()
        }
    }

    private func hent(_ t: Turer) throws -> [Json] {
        var ut: [Json] = []
        while true {
            let d = try t.kall("logg.punkter", .av(("id", .tekst(ID)), ("fra", .nr(ut.count)))).liste
            if d.isEmpty { return ut }
            ut += d
        }
    }

    private func nei(_ t: Turer, _ hva: String, _ d: Json) -> String? { do { _ = try t.kall(hva, d); return nil } catch { return (error as? Nei)?.feil } }

    func testAlleStedeneErMedNaarSidenVaaknerOgsaaDeGrove() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 2500)
        gaa(t, 1, feil: 60)
        t.sted(lon: 0, lat: 0, feil: -1, tid: verden.klokke + 500) // telefonen vet ikke hvor den er
        let p = try hent(t), tider = p.compactMap { $0.liste[0].somHeltall }
        XCTAssertEqual(p.count, 2501)
        XCTAssertTrue(zip(tider.dropFirst(), tider).allSatisfy { $0 - $1 == 1000 })
        XCTAssertEqual(p[10].liste.compactMap(\.somDesimal).dropFirst().map { $0 }, [-27.3999, 65.1, 5])
        XCTAssertEqual(p.last?.liste[3].somDesimal, 60)
        XCTAssertEqual(try t.kall("logg.tilstand", den)["gps"]?["slag"], .tekst("grov"))
    }

    func testEnDreptAppMisterHoystFemSekunderOgTurenGaarVidereIDetSammeSporet() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 63)
        let h = try FileHandle(forWritingTo: mappe.appendingPathComponent("\(ID).steder"))
        try h.seekToEnd()
        try h.write(contentsOf: Data("17666604".utf8)) // stoppet midt i en linje
        try h.close()
        let ny = turer()
        XCTAssertEqual(ny.sti, "/vis?k=12")
        XCTAssertTrue(ny.fortsett(try XCTUnwrap(ny.avbrutt())))
        gaa(ny, 10)
        XCTAssertTrue((68...73).contains(try hent(ny).count))
        let s = try ny.kall("logg.tilstand", .objekt([]))
        XCTAssertEqual(s["gaar"], .bool(true))
        XCTAssertEqual(s["side"]?.utskrift, #"{"kart":12}"#)
    }

    func testErTelefonenFullGaarTurenVidere() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 10)
        t.legg()
        let ny = turer()
        try FileManager.default.createDirectory(at: mappe.appendingPathComponent("\(ID).ny"), withIntermediateDirectories: false) // filen kan ikke skrives
        XCTAssertTrue(ny.fortsett(try XCTUnwrap(ny.avbrutt())))
        XCTAssertEqual(ny.aktiv?.id, ID)
        XCTAssertEqual(nei(ny, "logg.merk", .av(("id", .tekst(ID)), ("side", .objekt([])))), "fullt")
        // Stedene som ikke får plass, ligger i minnet og skrives når det er plass igjen
        let steder = mappe.appendingPathComponent("\(ID).steder"), vekk = mappe.appendingPathComponent("vekk")
        try FileManager.default.moveItem(at: steder, to: vekk)
        try FileManager.default.createDirectory(at: steder, withIntermediateDirectories: false)
        gaa(ny, 12)
        try FileManager.default.removeItem(at: steder)
        try FileManager.default.moveItem(at: vekk, to: steder)
        gaa(ny, 6)
        XCTAssertEqual(try hent(ny).count, 28)
    }

    /// Siden ber om den samme turen når løperen åpner appen igjen.
    func testStartMedSammeIdGaarVidereEtterStopp() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 20)
        t.legg()
        let ny = turer()
        XCTAssertEqual(try ny.kall("logg.start", data())["antall"], .nr(20))
        gaa(ny, 5)
        XCTAssertEqual(try hent(ny).count, 25)
    }

    func testStoppIVarseletSierFraTilSidenOgSporetLiggerDerTilSidenSletterDet() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 7)
        t.stopp()
        XCTAssertFalse(verden.folger)
        XCTAssertEqual(verden.sendt.last?.hva, "logg.endret")
        XCTAssertNil(t.sti)
        XCTAssertEqual(try hent(turer()).count, 7)
        XCTAssertEqual(try t.kall("logg.tilstand", den)["gaar"], .bool(false))
        _ = try t.kall("logg.slett", den)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: mappe.path), [])
        XCTAssertEqual(try t.kall("logg.tilstand", .objekt([])), .null)
        XCTAssertEqual(nei(t, "logg.punkter", den), "finnes-ikke")
    }

    func testDetSidenHuskerBlirMedTilDenErLastetPaaNytt() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        _ = try t.kall("logg.merk", .av(("id", .tekst(ID)), ("side", .av(("logger", .tekst("sti"))))))
        XCTAssertEqual(try turer().kall("logg.tilstand", .objekt([]))["side"]?["logger"], .tekst("sti"))
    }

    func testTelefonenSierFraEnGangNaarPosisjonenErBorteOgNaarDenErTilbake() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 3)
        for _ in 0..<30 { verden.klokke += 1000; t.tikk() }
        gaa(t, 2)
        XCTAssertEqual(verden.borte, [true, false])
        XCTAssertEqual(verden.sendt.filter { $0.hva == "logg.gps" }.map { $0.data["slag"] }, [.tekst("borte"), .tekst("god")])
    }

    func testDetSidenSenderKanVaereFeil() throws {
        let t = turer()
        for d in [data("../x"), data().med("sti", .tekst("//eksempel.no")), data().med("sti", .tekst("/rediger?k=1")), data().med("id", nil), data().med("hvem", .nr(3))] { XCTAssertEqual(nei(t, "logg.start", d), "ugyldig") }
        verden.stengtMed = "posisjon-nei"
        XCTAssertEqual(nei(t, "logg.start", data()), "posisjon-nei")
        XCTAssertNil(t.aktiv)
        XCTAssertFalse(FileManager.default.fileExists(atPath: mappe.path), "Ingenting er lagret")
        XCTAssertEqual(nei(t, "logg.finnesikke", den), "ukjent")
    }

    func testToStartErSomEnOgEnNyTurAvslutterDenForrige() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 5)
        XCTAssertEqual(try t.kall("logg.start", data())["antall"], .nr(5))
        _ = try t.kall("logg.start", data("8b1d6f0e-2a47-4c39-b0f8-5e6a9d3c7f12"))
        XCTAssertEqual(try t.kall("logg.tilstand", den)["gaar"], .bool(false))
    }

    func testEtGammeltSporBlirIkkeLiggende() throws {
        let t = turer()
        _ = try t.kall("logg.start", data())
        gaa(t, 5)
        t.stopp()
        verden.klokke += Turer.BEHOLD + 1000
        XCTAssertEqual(t.alle().count, 1)
        t.rydd() // appen har ligget i minnet hele tiden, og åpnes igjen
        XCTAssertEqual(t.alle().count, 0)
        _ = try t.kall("logg.start", data())
        gaa(t, 5)
        t.stopp()
        verden.klokke += Turer.BEHOLD + 1000
        XCTAssertEqual(turer().alle().count, 0)
    }

    /// Mappen skal være unntatt fra sikkerhetskopien før det første stedet skrives, også når en eldre utgave laget den.
    func testMappenBlirIkkeMedISikkerhetskopien() throws {
        var sagt: [(sted: URL, tom: Bool)] = []
        let mappe = self.mappe, si = { (m: URL) in sagt.append((m, ((try? FileManager.default.contentsOfDirectory(atPath: m.path)) ?? ["?"]).isEmpty)) }
        let t = Turer(mappe, verden, nyMappe: si)
        XCTAssertEqual(sagt.count, 0)
        _ = try t.kall("logg.start", data())
        XCTAssertEqual(sagt.map { $0.sted }, [mappe])
        XCTAssertEqual(sagt.first?.tom, true)
        _ = Turer(mappe, verden, nyMappe: si)
        XCTAssertEqual(sagt.count, 2)
    }

    /// Svarene skal ha de samme feltene som eksemplene nettsiden prøves mot.
    func testSvareneLignerEksempleneIAvtalen() throws {
        let alle = try XCTUnwrap(felles("bro/bro.json")["kall"]).liste.filter { $0.ordet("hva")!.hasPrefix("logg.") }, t = turer()
        XCTAssertEqual(alle.count, 7)
        XCTAssertEqual(Set(alle.map { $0.ordet("hva")! }), Set(Bro.LOGG))
        for (i, k) in alle.enumerated() {
            let hva = k.ordet("hva")!, svar = try t.kall(hva, k["send"]!["data"]!), skal = k["svar"]!["data"]!
            switch skal {
            case .objekt: XCTAssertEqual(Set(svar.navn), Set(skal.navn), hva)
            case .liste: XCTAssertEqual(svar.liste.first?.liste.count, skal.liste[0].liste.count, hva)
            default: XCTAssertEqual(svar, .null, hva)
            }
            if i == 0 { gaa(t, 12) }
        }
        XCTAssertEqual(verden.sendt.first { $0.hva == "logg.endret" }?.data.navn, ["id", "gaar"])
    }
}

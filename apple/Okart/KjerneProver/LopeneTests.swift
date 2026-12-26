import XCTest
@testable import Kjerne

/// De samme sakene som LopeneTest.kt i android/.
final class LopeneTests: LopProve {
    func testDetSomErGaltBlirAvvist() throws {
        nei("finnes-ikke") { try be("lop.spor") }
        nei("ugyldig") { try lopene.kall("lop.knapp", .objekt([])) }
        nei("ugyldig") { try start { $0.med("id", .tekst("../x")) } }
        nei("ugyldig") { try start { $0.med("sti", .tekst("//eksempel.no/")) } }
        nei("ugyldig") { try start { $0.med("hvem", .nr(7)) } }
        nei("ugyldig") { try start { $0.med("pakke", $0["pakke"]!.med("v", .nr(2))) } }
        nei("ugyldig") { try start { $0.med("pakke", $0["pakke"]!.med("r", $0["pakke"]!["r"]!.med("ring", nil))) } }
        nei("ukjent") { try be("lop.finnesikke") }
        verden.stengtMed = "posisjon-av"
        nei("posisjon-av") { try start() }
        verden.stengtMed = nil
        verden.gir = false
        nei("posisjon-nei") { try start() }
        XCTAssertEqual(filer, [], "Et løp som ikke kom i gang, blir ikke liggende")
        XCTAssertNil(lopene.sti())
    }

    func testDetSammeLopetStarterIkkeToGangerOgEtNyttAvslutterDetGamle() throws {
        try start()
        let t0 = verden.klokke
        verden.klokke += 5000
        XCTAssertEqual(try start()["tilstand"]?["start"]?.somHeltall, t0)
        XCTAssertEqual(try start { $0.med("id", .tekst(ID.replacingOccurrences(of: "3", with: "4"))) }["gaar"], .bool(true))
        let gammelt = try be("lop.tilstand")
        XCTAssertEqual(gammelt["gaar"], .bool(false))
        XCTAssertEqual(gammelt["tilstand"]?["slutt"]?.somHeltall, verden.klokke)
    }

    /// Spiller av et spor. stoppVed: etter så mange målinger stopper telefonen appen, og den er borte i pause sekunder mens løperen står stille.
    @discardableResult
    private func spill(_ nr: Int, stoppVed: Int = -1, pause: Int64 = 0) throws -> [String] {
        let lop = try XCTUnwrap(felles("spor/lop.json")["lop"]).liste[nr]
        try start()
        let t0 = verden.klokke
        var etter: Int64 = 0
        for (i, q) in lop["punkter"]!.liste.enumerated() {
            if i == stoppVed {
                nyApp()
                XCTAssertEqual(try be("lop.tilstand")["gaar"], .bool(false), "Ingen følger løpet før siden ber om det")
                XCTAssertEqual(lopene.sti(), "/vis?k=12&l=8b1d6f0e-2a47-4c39-b0f8-5e6a9d3c7f12")
                etter = pause * 1000
                verden.klokke += etter
                try be("lop.videre")
            }
            let p = q.liste
            verden.klokke = t0 + p[0].somHeltall! + etter
            lopene.sted(lon: p[1].somDesimal!, lat: p[2].somDesimal!, feil: p[3].somDesimal!, tid: verden.klokke)
            lopene.tikk()
        }
        return verden.hendelser
    }

    func testLopeneISporeneGirRiktigeSvarOgLydenTilHverAvDem() throws {
        XCTAssertEqual(try spill(0), ["post 1", "post 2", "post 3", "mål 4"])
        XCTAssertEqual(verden.signaler, ["start", "post", "post", "post", "mål"])
        XCTAssertEqual(verden.slutt, [true], "Løpet er slutt, og ikke bare avbrutt")
        XCTAssertNotNil(lopene.sti(), "Resultatet er ikke sett ennå")
        let t = try XCTUnwrap(try be("lop.tilstand")["tilstand"])
        XCTAssertEqual(t["tatt"]?.navn, ["1", "2", "3", "4"])
        XCTAssertNil(lopene.sti(), "Nå er det sett")
        XCTAssertGreaterThan(try be("lop.spor", ("fra", .nr(0))).liste.count, 100)
        XCTAssertEqual(try be("lop.spor", ("fra", .nr(5000))).liste.count, 0)
        XCTAssertEqual(verden.varsler, ["Post 1 er tatt / Neste: post 2 (32)", "Post 2 er tatt / Neste: post 3 (33)", "Post 3 er tatt / Løp til mål", verden.varsler.last!])
        XCTAssertTrue(verden.varsler.last!.hasPrefix("I mål på 1:"), verden.varsler.last!)
    }

    func testFeilPostGirEnDypToneOgPostenKanTasEtterpaa() throws {
        XCTAssertEqual(try spill(1), ["annen 2", "post 1", "post 2", "post 3", "mål 4"])
        XCTAssertEqual(verden.signaler, ["start", "feil", "post", "post", "post", "mål"])
        XCTAssertEqual(verden.varsler.first, "Dette er post 2 / Du skal til post 1")
    }

    func testLopetTaalerAtAppenStoppesNaarSomHelst() throws {
        try spill(0)
        let t = try XCTUnwrap(try be("lop.tilstand")["tilstand"]), maal = Int((try t.hentHeltall("slutt") - t.hentHeltall("start")) / 1000)
        XCTAssertGreaterThan(maal, 80)
        for i in stride(from: 1, to: maal, by: 3) {
            nyApp()
            try be("lop.slett")
            verden.sendt = []
            verden.klokke += 1_000_000
            XCTAssertEqual(try spill(0, stoppVed: i, pause: 30), ["post 1", "post 2", "post 3", "mål 4"], "stoppet etter \(i) målinger")
            let etter = try XCTUnwrap(try be("lop.tilstand")["tilstand"]), hull = etter["hull"]!.liste[0].liste
            let borte = hull[1].somHeltall! - hull[0].somHeltall!
            XCTAssertTrue((29_000...32_000).contains(borte), "Hullet er der appen var borte, og løpet er lagret hvert sekund: \(borte)")
            XCTAssertEqual(etter["tatt"]?.navn.count, 4)
        }
    }

    func testOdelagteFilerStopperIkkeAppenOgEnHalvLinjeISporetTasBort() throws {
        try start()
        lopene.stoppet()
        let spor = mappe.appendingPathComponent("\(ID).spor")
        try Data("1766660400000 1.0 2.0 5.0\n17666604".utf8).write(to: spor)
        try Data("{\"id\":".utf8).write(to: mappe.appendingPathComponent("4f0c8a52-7d1e-4b6f-9a55-2c1d0e8b7a64.lop"))
        nyApp()
        try be("lop.videre")
        XCTAssertEqual(try String(contentsOf: spor, encoding: .utf8), "1766660400000 1.0 2.0 5.0\n")
        lopene.stoppet()
        try Data("17666604".utf8).write(to: spor)
        nyApp()
        try be("lop.videre")
        XCTAssertEqual(try Data(contentsOf: spor).count, 0)
    }

    func testPosisjonenBlirBorteOgTelefonenRisterEnGang() throws {
        try start()
        lopene.sted(lon: -27.48, lat: 65.1175, feil: 5, tid: verden.klokke)
        XCTAssertEqual(try be("lop.tilstand")["gps"]?["slag"], .tekst("god"))
        lopene.sted(lon: -27.48, lat: 65.1175, feil: 60, tid: verden.klokke + 1000)
        XCTAssertEqual(try be("lop.tilstand")["gps"]?["slag"], .tekst("grov"))
        lopene.sted(lon: -27.48, lat: 65.1175, feil: -1, tid: verden.klokke + 2000) // slik iPhone sier at den ikke vet
        XCTAssertEqual(try be("lop.tilstand")["gps"]?["slag"], .tekst("grov"))
        XCTAssertEqual(try be("lop.tilstand")["gps"]?["feil"], .null)
        for _ in 0..<300 {
            verden.klokke += 1000
            lopene.tikk()
        }
        XCTAssertEqual(try be("lop.tilstand")["gps"]?["slag"], .tekst("borte"))
        XCTAssertEqual(verden.signaler.filter { $0 == "borte" }.count, 1)
        XCTAssertTrue(lopene.borte)
        XCTAssertEqual(verden.sendt.filter { $0.hva == "lop.gps" }.compactMap { $0.data["slag"]?.ord }, ["god", "grov", "borte"])
    }

    func testEtGammeltStedFraForLopetTellerIkke() throws {
        try start()
        lopene.sted(lon: -27.48, lat: 65.1175, feil: 5, tid: verden.klokke - 60_000)
        XCTAssertEqual(try be("lop.tilstand")["gps"]?["slag"], .tekst("borte"))
    }

    func testEtFersktStedFraRettForStartGjelderFraStart() throws {
        try start()
        lopene.sted(lon: -27.48, lat: 65.1175, feil: 5, tid: verden.klokke - 4000)
        let l = try be("lop.tilstand")
        XCTAssertEqual(l["gps"]?["slag"], .tekst("god"))
        XCTAssertEqual(try be("lop.spor", ("fra", .nr(0))).liste.first?.liste.first?.somHeltall, verden.klokke, "Sporet begynner ikke før løpet")
    }

    func testEtGlemtLopAvsluttesOgDeEldsteRyddesBort() throws {
        for i in 10...34 {
            verden.klokke += 10_000
            try start { $0.med("id", .tekst("\(i)" + ID.dropFirst(2))) }
        }
        XCTAssertEqual(try lopene.kall("lop.alle", .av(("hvem", .tekst("1-7")))).liste.count, Lager.BEHOLD)
        XCTAssertEqual(try lopene.kall("lop.alle", .av(("hvem", .tekst("1-8")))).liste.count, 0)
        XCTAssertEqual(try lopene.kall("lop.alle", .av(("hvem", .null))).liste.count, 0)
        verden.klokke += Lopene.LENGST + 1000
        lopene.tikk()
        XCTAssertNil(lopene.aktiv)
        XCTAssertNil(lopene.avbrutt(), "Etter så lang tid begynner ingen på nytt av seg selv")
    }

    func testAppenFortsetterAvSegSelvNaarTelefonenStarterDenIgjen() throws {
        try start()
        lopene.stoppet()
        nyApp()
        verden.klokke += 20_000
        let l = try XCTUnwrap(lopene.avbrutt())
        XCTAssertTrue(lopene.fortsett(l))
        XCTAssertEqual(lopene.aktiv?.tilstand.hull, [[verden.klokke - 20_000, verden.klokke]])
        XCTAssertNil(lopene.avbrutt())
        lopene.stoppet()
        verden.stengtMed = "posisjon-nei"
        nyApp()
        XCTAssertFalse(lopene.fortsett(try XCTUnwrap(lopene.avbrutt())))
    }

    func testSagtSluttEtterAtAppenVarStoppetGjelderTidenDenStoppet() throws {
        try start()
        let da = verden.klokke + 5000
        verden.klokke = da
        lopene.tikk()
        nyApp()
        verden.klokke += 8 * 3_600_000
        XCTAssertNil(lopene.avbrutt())
        XCTAssertEqual(try be("lop.avslutt", ("tid", .nr(da)))["tilstand"]?["slutt"]?.somHeltall, da)
    }

    func testPostplukkHarIkkeNummer() throws {
        try start { $0.med("pakke", $0["pakke"]!.med("rekke", .nr(0))) }
        try be("lop.knapp", ("i", .nr(2)))
        XCTAssertEqual(verden.varsler, ["Post 32 er tatt / 2 igjen"])
        try be("lop.hopp", ("i", .nr(1)))
        try be("lop.knapp", ("i", .nr(3)))
        XCTAssertEqual(verden.varsler.last, "Post 33 er tatt / Løp til mål")
        try be("lop.avslutt")
        XCTAssertEqual(verden.varsler.last, "Løpet er slutt / Trykk for å se resultatet.")
    }

    func testTid() {
        XCTAssertEqual([0, 65_000, 754_999, 3_753_000, -5].map { tid($0) }, ["0:00", "1:05", "12:34", "1:02:33", "0:00"])
    }
}

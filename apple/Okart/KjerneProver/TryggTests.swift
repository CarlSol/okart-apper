import XCTest
@testable import Kjerne

private let T0: Int64 = 1_766_660_400_000
private let BILLETT = "b7-0000prove0000prove0000pro0-00000000000000000000000000000abc"

private extension Json {
    func tall(_ navn: String) -> Int64 { self[navn]?.somHeltall ?? 0 }
}

/// En liksom-tjener som gjør det avtalen sier. Den har sin egen klokke, som alltid går riktig.
private final class Tjener {
    var naa: () -> Int64 = { 0 }
    var koblet = false, hvor = "ute", slutt: String?, folger = 1, sett = false
    var hjelp: Int64?
    var rop: [Int64] = [], ferdige: Set<Int64> = [], fikk: [Json] = []
    var steder: [Int64: Tryggsted] = [:] // tiden er rettet til klokka her
    private var numre: Set<Int64> = [], rett: Int64?

    var tider: [Int64] { steder.keys.sorted() }
    var hull: [Int64] { zip(tider.dropFirst(), tider).map { $0 - $1 } }

    func svar(_ sti: String, _ billett: String?, _ inn: Json) -> (Int, Json) {
        if sti == "ny" {
            guard inn.ordet("kode") == "135790" else { return (404, .av(("feil", .tekst("gal")))) }
            return (200, .av(("billett", .tekst(BILLETT)), ("svar", bilde(0, 0))))
        }
        guard billett == BILLETT else { return (401, .av(("feil", .tekst("falsk")))) }
        fikk.append(inn)
        let v = naa() - inn.tall("naa"), r = min(rett ?? v, v), h = inn.tall("h")
        rett = r
        if koblet, hvor == "ute", slutt == nil {
            if numre.insert(inn.tall("n")).inserted { for p in inn["p"]!.liste.compactMap({ try? Tryggsted($0) }) { steder[p.tid + r] = p } }
            if h != 0, !ferdige.contains(h), hjelp == nil {
                rop.append(h)
                hjelp = h
            }
        }
        return (200, bilde(inn.tall("n"), h))
    }

    func ferdigMedHjelpen() {
        if let hjelp { ferdige.insert(hjelp) }
        hjelp = nil
        sett = false
    }

    private func bilde(_ n: Int64, _ h: Int64) -> Json {
        if let slutt { return .av(("hva", .tekst("slutt")), ("grunn", .tekst(slutt)), ("fikk", .nr(n)), ("naa", .nr(naa()))) }
        let hva = !koblet ? "vent" : hvor == "ute" ? "send" : "hvil", (om, stille) = hva == "vent" ? (3, 3) : hva == "hvil" ? (20, 20) : hjelp != nil ? (10, 10) : (20, 45)
        let hj = hva == "send" ? hjelp.map { Json.av(("id", .nr(rop.contains(h) ? h : $0)), ("sett", sett ? .nr(naa()) : .null), ("navn", sett ? .tekst("Berit") : .null)) } : nil
        return .av(("hva", .tekst(hva)), ("fikk", .nr(n)), ("naa", .nr(naa())), ("om", .nr(om)), ("stille", .nr(stille)), ("navn", .tekst("Gul 3")), ("barn", koblet ? .tekst("Ulv") : .null), ("folger", .nr(folger)),
                   ("ser", .liste(hva == "send" ? [.tekst("Far")] : [])), ("hjelp", hj ?? .null), ("telefon", koblet ? .tekst("+47 000 00") : .null), ("kart", .bool(koblet)))
    }
}

/// Telefonen: klokkene, GPS-en og nettet.
private final class ProveTelefon: TryggVerden {
    var ekte = T0 // tiden slik den er
    var skjev: Int64 = 0 // så mye går klokka på telefonen feil
    var slaattPaa = T0 - 5_000_000
    var oppstart = "a"
    var stengtMed: String?
    var gir = true, harLov = true
    var nett = "ja" // «nei»: når ikke fram. «taus»: når fram, men svaret blir borte. «henger»: ingenting skjer. Ellers et tall: tjeneren svarer det
    let tjener = Tjener()
    var sendt: [Json] = []
    var svar: [() -> Void] = []
    var slutt: [String] = [], ristet: [String] = []
    var leter = Leting.av
    var trygg: Trygg!
    var fraEksempel: ((Int64, Json) -> (Int, Json))?

    init() { tjener.naa = { [unowned self] in ekte } }

    func klokke() -> Tryggklokke { Tryggklokke(vegg: { [unowned self] in ekte + skjev }, gaatt: { [unowned self] in ekte - slaattPaa }, oppstart: { [unowned self] in oppstart }) }

    func stengt() -> String? { stengtMed }
    func batteri() -> Int? { 71 }
    func folg() -> Bool { gir }
    func slipp(_ grunn: String) { slutt.append(grunn) }
    func leting(_ hva: Leting) -> Bool {
        if hva != .av, !harLov { return false }
        leter = hva
        return true
    }
    func siFra(_ navn: String) { ristet.append(navn) }
    func endret() {}
    func send(_ nr: Int64, _ sti: String, _ billett: String?, _ tekst: String) {
        let inn = Json(tekst)!
        if sti == "send" { sendt.append(inn) }
        let ut: (Int?, String?)
        if let fraEksempel {
            let s = fraEksempel(nr, inn)
            ut = (s.0, s.1.utskrift)
        } else {
            switch nett {
            case "ja":
                let s = tjener.svar(sti, billett, inn)
                ut = (s.0, s.1.utskrift)
            case "nei": ut = (nil, nil)
            case "taus":
                _ = tjener.svar(sti, billett, inn)
                ut = (nil, nil)
            case "hotell": ut = (200, "<html>Logg inn</html>")
            case "annet": ut = (200, "{}")
            case "henger": return
            default: ut = (Int(nett), #"{"feil":"x"}"#)
            }
        }
        svar.append { [unowned self] in trygg.svar(nr, ut.0, ut.1) }
    }
}

/// De samme sakene som TryggTest.kt i android/.
final class TryggTests: XCTestCase {
    private var v: ProveTelefon!
    private var klokka: Tryggklokke!
    private var mappe = URL(fileURLWithPath: "/")
    private var gaatt = 0.0 // meter barnet har gått

    override func setUp() {
        mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        v = ProveTelefon()
        begynn()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: mappe) }

    /// Appen starter, med bare det som ligger på telefonen.
    private func begynn() {
        v.svar = []
        v.leter = .av
        klokka = v.klokke()
        v.trygg = Trygg(Trygglager(mappe), klokka, v)
    }

    private func svarene() { while !v.svar.isEmpty { v.svar.removeFirst()() } }
    private func naa() -> Int64 { klokka.naa() }

    /// Så mange sekunder går. fart er meter i sekundet.
    private func gaa(_ sekunder: Int, fart: Double = 2, gps: Bool = true) {
        for _ in 0..<sekunder {
            v.ekte += 1000
            gaatt += fart
            if gps, v.leter != .av { v.trygg.sted(Tryggsted(tid: naa(), lat: 65.117 + gaatt / 111_195, lon: -27.479, feil: 8)) }
            v.trygg.tikk()
            svarene()
        }
    }

    private func bli(_ kode: String = "135790") -> String? {
        var ut: String? = "ingen svar"
        v.trygg.bli(kode) { ut = $0 }
        svarene()
        return ut
    }

    private func ute(line: UInt = #line) {
        XCTAssertNil(bli(), line: line)
        v.tjener.koblet = true
        gaa(5)
        XCTAssertEqual(stand("hva"), "send", line: line)
    }

    private func stand(_ felt: String) -> String? { v.trygg.tilstand().ordet(felt) }
    private func sann(_ felt: String) -> Bool { v.trygg.tilstand().erSann(felt) }
    private var venter: Int { Int(v.trygg.tilstand().tall("venter")) }
    private func feil(_ f: () throws -> Void) -> String? { do { try f(); return nil } catch { return (error as? Nei)?.feil } }

    private func filer(_ under: String = "") -> [String] {
        let m = under.isEmpty ? mappe : mappe.appendingPathComponent(under)
        return ((try? FileManager.default.subpathsOfDirectory(atPath: m.path)) ?? []).filter {
            var erMappe: ObjCBool = false
            return FileManager.default.fileExists(atPath: m.appendingPathComponent($0).path, isDirectory: &erMappe) && !erMappe.boolValue
        }.sorted()
    }

    private func innhold(_ fil: String) -> String { (try? String(contentsOf: mappe.appendingPathComponent(fil), encoding: .utf8)) ?? "" }

    private func form(_ eksempel: Json, _ svar: Json?, _ sted: String) {
        if eksempel == .null || svar == .null { return }
        switch (eksempel, svar) {
        case (.objekt(let f), .objekt?):
            XCTAssertEqual(Set(eksempel.navn), Set(svar!.navn), sted)
            for q in f { form(q.verdi, svar?[q.navn], "\(sted).\(q.navn)") }
        case (.liste, .liste?), (.tall, .tall?), (.tekst, .tekst?), (.bool, .bool?): break
        default: XCTFail("\(sted): \(svar?.utskrift ?? "borte")")
        }
    }

    // ---------- avtalen ----------
    func testMeldingeneOgSvareneHarSammeFormSomIAvtalen() throws {
        let kall = Dictionary(uniqueKeysWithValues: try XCTUnwrap(felles("trygg/tjener.json")["kall"]).liste.map { ($0.ordet("navn")!, $0) })
        // Kjører til appen er ved det samme nummeret, og gir den svaret fra eksemplet
        func send(_ navn: String) throws -> Json {
            let k = try XCTUnwrap(kall[navn]), inn = try XCTUnwrap(k["inn"])
            var svarte = false
            v.fraEksempel = { _, fikk in
                self.form(inn, fikk, navn)
                svarte = true
                return (Int(k.tall("status")), k["svar"]!)
            }
            let l = Trygglager(mappe)
            l.slettAlt(nil)
            try l.skrivOkt(.av(("billett", .tekst(BILLETT)), ("svar", kall["sender"]!["svar"]!), ("n", .nr(inn.tall("n") - 1)), ("h", .nr(inn.tall("h"))), ("kvittert", .bool(false)), ("sistSvar", .nr(T0)), ("hvilFra", .nr(0)), ("klokke", v.klokke().lagres)))
            begynn()
            v.trygg.tikk()
            svarene()
            XCTAssertTrue(svarte, navn)
            return v.trygg.tilstand()
        }
        XCTAssertEqual(try send("venter").ordet("hva"), "vent")
        XCTAssertEqual(try send("sender").ordet("barn"), "Ulv")
        XCTAssertEqual(try send("hjelp").ordet("hjelp"), "sendt")
        XCTAssertEqual(try send("en trener kommer").ordet("hjelp"), "kommer")
        XCTAssertNotEqual(try send("ferdig med hjelpen").ordet("hjelp"), "sendt", "Uten kvittering for vårt eget rop er det ikke sendt")
        XCTAssertEqual(try send("inne").ordet("hva"), "hvil")
        XCTAssertEqual(try send("slutt").ordet("grunn"), "nei")
        XCTAssertEqual(try send("ikke en ekte billett").ordet("grunn"), "gammel")
        v.trygg.lukk()
        for (navn, feil) in [("gal kode", "kode"), ("for mange koder", "mange"), ("delen er av", "stengt")] {
            let k = try XCTUnwrap(kall[navn])
            v.fraEksempel = { _, inn in
                self.form(k["inn"]!, inn, navn)
                return (Int(k.tall("status")), k["svar"]!)
            }
            XCTAssertEqual(bli(), feil)
            XCTAssertFalse(FileManager.default.fileExists(atPath: mappe.path), "Ingenting er lagret når \(navn)")
        }
    }

    func testSvareneTilSidenHarSammeFormSomIBroen() throws {
        let bro = try felles("trygg/bro.json"), ord = try XCTUnwrap(bro["ord"]), eksempel = try XCTUnwrap(bro["kall"]?.liste[1]["svar"]?["data"])
        func prov() {
            let t = v.trygg.tilstand()
            form(eksempel, t, "tilstand")
            for k in ord.navn { if let o = t.ordet(k) { XCTAssertTrue(ord[k]!.liste.contains(.tekst(o)), "\(k) \(o)") } }
        }
        prov()
        ute()
        prov()
        try v.trygg.hjelp()
        prov()
        v.tjener.slutt = "ferdig"
        gaa(12)
        prov()
        v.trygg.lukk()
        XCTAssertEqual(stand("hva"), "kode")
        XCTAssertTrue(Bro.KAN.contains("trygg"))
    }

    // ---------- det vanlige ----------
    func testFraKodeTilSendingOgIngenStederFoerTelefonenErKoblet() {
        for k in ["12345", "13579a", "1357901", "١٣٥٧٩٠", ""] { XCTAssertEqual(bli(k), "ugyldig") }
        XCTAssertEqual(bli("000000"), "kode")
        v.nett = "nei"
        XCTAssertEqual(bli(), "nett")
        v.nett = "ja"
        v.stengtMed = "posisjon-nei"
        XCTAssertEqual(bli(), "posisjon-nei")
        v.stengtMed = nil
        v.gir = false
        XCTAssertEqual(bli(), "posisjon-nei")
        XCTAssertEqual(filer(), [], "Får den ikke følge med, ligger ingenting igjen")
        v.gir = true
        XCTAssertNil(bli())
        XCTAssertEqual(bli(), "i-gang")
        gaa(20)
        XCTAssertTrue(v.sendt.count >= 5 && v.sendt.allSatisfy { $0["p"]!.liste.isEmpty })
        v.tjener.koblet = true
        gaa(5)
        XCTAssertEqual(v.tjener.steder.count, 1)
        XCTAssertTrue(sann("nytt"), "Det første stedet kommer med en gang")
        v.sendt = []
        gaa(60)
        XCTAssertEqual(v.sendt.count, 3)
        XCTAssertTrue(v.sendt.allSatisfy { (3...5).contains($0["p"]!.liste.count) })
        XCTAssertTrue(v.tjener.hull.allSatisfy { (5000...6000).contains($0) }, "Minst fem sekunder mellom stedene")
        XCTAssertEqual(v.tjener.fikk.map { $0.tall("n") }, Array(1...Int64(v.tjener.fikk.count)), "Numrene er 1, 2, 3 …")
    }

    func testStaarBarnetStilleSenderTelefonenSjeldnereOgAldriNaarDetTrengerHjelp() throws {
        ute()
        gaa(80, fart: 0)
        XCTAssertEqual(v.leter, .spar)
        v.sendt = []
        gaa(180, fart: 0)
        XCTAssertTrue((4...5).contains(v.sendt.count), "\(v.sendt.count)")
        XCTAssertEqual(stand("gps"), "god", "Et barn i ro ser ikke ut som en telefon uten GPS")
        XCTAssertTrue(sann("nytt"))
        gaa(45)
        XCTAssertEqual(v.leter, .full, "Full fart igjen når barnet går")
        gaa(80, fart: 0)
        XCTAssertEqual(v.leter, .spar)
        try v.trygg.hjelp()
        gaa(2, fart: 0)
        XCTAssertEqual(v.leter, .full)
    }

    // ---------- uten dekning ----------
    func testTiMinutterUtenDekningOgAppenDreptMidtI() {
        ute()
        gaa(30)
        v.nett = "nei"
        gaa(35)
        XCTAssertTrue(sann("kontakt"))
        gaa(30)
        XCTAssertFalse(sann("kontakt"), "Etter ett minutt sier skjermen fra")
        gaa(235)
        let ko = venter
        XCTAssertGreaterThanOrEqual(ko, 14)
        begynn()
        XCTAssertFalse(klokka.omstartet)
        XCTAssertEqual(venter, ko, "Køen er der når appen starter igjen")
        XCTAssertEqual(stand("hva"), "send")
        gaa(300)
        v.tjener.fikk = []
        let nyeste = v.sendt.last!.tall("n")
        v.nett = "ja"
        v.trygg.nettet()
        svarene()
        XCTAssertGreaterThanOrEqual(v.tjener.fikk[0].tall("n"), nyeste, "Den nyeste først")
        gaa(60)
        XCTAssertEqual(venter, 0)
        XCTAssertEqual(filer(), ["okt"], "Ingen filer ligger igjen i køen")
        let rest = v.tjener.fikk.dropFirst().map { $0.tall("n") }.filter { $0 < nyeste }
        XCTAssertEqual(rest, rest.sorted(), "Så resten fra den eldste")
        XCTAssertLessThanOrEqual(v.tjener.hull.max()!, 26_000, "Bare det som ikke var lagt i køen da appen ble drept, mangler")
        XCTAssertLessThanOrEqual(v.tjener.fikk.count, 70, "Tjeneren tar 120 i minuttet")
    }

    func testEtSvarSomBlirBorteGirIkkeStedetToGangerOgIkkeNoeTapt() {
        ute()
        v.nett = "taus"
        gaa(60)
        XCTAssertGreaterThanOrEqual(venter, 3)
        v.nett = "henger"
        gaa(30)
        v.nett = "ja"
        gaa(30)
        XCTAssertEqual(venter, 0)
        XCTAssertTrue(Dictionary(grouping: v.tjener.fikk) { $0.tall("n") }.values.contains { $0.count > 1 }, "Samme nummer er sendt flere ganger")
        XCTAssertTrue(v.tjener.hull.allSatisfy { (5000...6000).contains($0) })
    }

    func testEtHotellnettEnFeilHosTjenerenOgForMangeMeldingerErIkkeSvar() {
        ute()
        gaa(20)
        for nett in ["hotell", "annet", "302", "429", "500", "503", "404"] {
            v.nett = nett
            let foer = venter
            gaa(70)
            XCTAssertFalse(sann("kontakt"), nett)
            XCTAssertGreaterThan(venter, foer, nett)
            XCTAssertEqual(stand("hva"), "send", "Ingenting stopper av at tjeneren er nede")
        }
        v.nett = "ja"
        gaa(60)
        XCTAssertEqual(venter, 0)
    }

    func testEnForStorMeldingDelesOgEnSomIkkeKanLesesKastes() {
        ute()
        gaa(30)
        v.nett = "413"
        gaa(20)
        XCTAssertTrue(v.sendt.suffix(3).contains { $0["p"]!.liste.count < 4 })
        v.nett = "400"
        gaa(60)
        XCTAssertEqual(venter, 0)
        v.nett = "ja"
        gaa(25)
        XCTAssertTrue(sann("kontakt"))
    }

    func testKoenHolderToTimerOgAldriLenger() {
        ute()
        v.nett = "nei"
        gaa(7100)
        XCTAssertEqual(filer("ko").compactMap { Int64($0) }.min()! - v.tjener.fikk.map { $0.tall("n") }.max()!, 1, "Alt fra de to første timene er der")
        gaa(1200)
        XCTAssertTrue(filer("ko").allSatisfy { naa() - Json(innhold("ko/\($0)"))!.tall("laget") <= Trygg.KO_VARER })
    }

    /// Nummeret må ligge på telefonen før meldingen sendes. Drepes appen rett etterpå, kan det ellers brukes om igjen, og da tror tjeneren at den nye er den samme.
    func testNummeretErLagretFoerDetBrukes() {
        ute()
        v.fraEksempel = { _, inn in
            XCTAssertGreaterThanOrEqual(Json(self.innhold("okt"))!.tall("n"), inn.tall("n"))
            return (500, .null)
        }
        gaa(100)
        v.fraEksempel = nil
        let brukt = v.sendt.map { $0.tall("n") }.max()!
        begynn()
        v.sendt = []
        gaa(25)
        XCTAssertGreaterThan(v.sendt.map { $0.tall("n") }.max()!, brukt)
    }

    // ---------- hjelp ----------
    func testHjelpErAldriSendtFoerTjenerenHarSvart() throws {
        ute()
        gaa(25)
        for nett in ["nei", "taus", "hotell", "annet", "429", "500", "503", "henger", "400"] {
            v.nett = nett
            try v.trygg.hjelp()
            if nett == "henger" { XCTAssertEqual(stand("hjelp"), "sender") }
            for _ in 0..<40 {
                gaa(1)
                XCTAssertTrue(["sender", "ikke"].contains(stand("hjelp")), nett)
            }
            XCTAssertEqual(stand("hjelp"), "ikke", nett)
            begynn()
            v.trygg.tikk()
            XCTAssertEqual(stand("hjelp"), "ikke", "Ropet er der når appen starter igjen")
            v.nett = "ja"
            gaa(nett == "henger" ? 10 : 6)
            XCTAssertEqual(stand("hjelp"), "sendt", nett)
            v.tjener.sett = true
            gaa(11)
            XCTAssertEqual(stand("hjelp"), "kommer")
            v.tjener.ferdigMedHjelpen()
            gaa(12)
            XCTAssertNil(stand("hjelp"), "Treneren er ferdig")
            gaa(30)
            XCTAssertNil(v.tjener.hjelp, "Den kommer ikke tilbake av seg selv")
        }
        XCTAssertEqual(v.tjener.rop.count, 9)
        XCTAssertEqual(v.ristet, Array(repeating: ["ikke", "sendt", "kommer"], count: 9).flatMap { $0 }, "Hver lyd kommer én gang for hvert rop, også når appen har vært stoppet")
    }

    func testHjelpenGaarForanDetSomErPaaVeiOgProvesHvertFemteSekundUtenDekning() throws {
        ute()
        v.nett = "henger"
        gaa(22)
        v.nett = "ja"
        try v.trygg.hjelp()
        svarene()
        XCTAssertEqual(stand("hjelp"), "sendt", "Den ventet ikke på meldingen som hang")
        v.tjener.ferdigMedHjelpen()
        gaa(12)
        v.nett = "nei"
        gaa(20)
        v.sendt = []
        try v.trygg.hjelp()
        gaa(30, gps: false)
        XCTAssertGreaterThanOrEqual(v.sendt.count, 6)
        XCTAssertTrue(v.sendt.allSatisfy { $0.tall("h") != 0 }, "Det er alltid den nyeste som prøves")
    }

    func testEtSvarPaaEtAnnetRopErIkkeEtSvarPaaDette() throws {
        ute()
        v.tjener.hjelp = 5
        try v.trygg.hjelp()
        svarene()
        gaa(2)
        XCTAssertNotEqual(stand("hjelp"), "sendt")
        gaa(10)
        XCTAssertEqual(stand("hjelp"), "ikke")
    }

    func testHjelpUtenPosisjonOgBareNaarTelefonenErKobletTilBarnet() throws {
        XCTAssertEqual(feil { try v.trygg.hjelp() }, "finnes-ikke")
        XCTAssertNil(bli())
        XCTAssertEqual(feil { try v.trygg.hjelp() }, "ugyldig")
        v.tjener.koblet = true
        v.harLov = false
        gaa(5, gps: false)
        v.trygg.nektet = true
        try v.trygg.hjelp()
        svarene()
        XCTAssertEqual(stand("hjelp"), "sendt")
        XCTAssertEqual(v.sendt.last?.ordet("g"), "av")
    }

    func testTrykkerTrenerenInneVedEnFeilErRopetIkkeGlemt() throws {
        ute()
        v.nett = "nei"
        try v.trygg.hjelp()
        gaa(10)
        v.tjener.hvor = "inne"
        v.nett = "ja"
        gaa(15)
        XCTAssertNil(stand("hjelp"), "Skjermen sier at barnet er inne")
        XCTAssertEqual(stand("hva"), "hvil")
        v.tjener.hvor = "ute"
        gaa(12)
        XCTAssertEqual(stand("hjelp"), "sendt")
    }

    // ---------- når det er slutt ----------
    func testInneAngreOgSlutt() {
        ute()
        gaa(30)
        v.nett = "nei"
        gaa(60)
        v.tjener.hvor = "inne"
        v.nett = "ja"
        gaa(6)
        XCTAssertEqual(stand("hva"), "hvil")
        XCTAssertEqual(v.leter, .av)
        XCTAssertFalse(filer("ko").contains { innhold("ko/\($0)").contains("65.1") }, "Stedene i køen er slettet")
        v.sendt = []
        gaa(60)
        XCTAssertTrue((2...4).contains(v.sendt.count) && v.sendt.allSatisfy { $0["p"]!.liste.isEmpty })
        v.tjener.hvor = "ute"
        gaa(25)
        XCTAssertEqual(stand("hva"), "send")
        XCTAssertEqual(v.leter, .full)
        v.tjener.hvor = "inne"
        gaa(25)
        v.nett = "nei"
        gaa(11 * 60 + 5)
        XCTAssertEqual(stand("hva"), "slutt", "Uten nett slutter den av seg selv når barnet er inne")
        XCTAssertEqual(v.slutt, ["ferdig"])
        XCTAssertNil(stand("telefon"), "Nummeret til treneren er slettet når treningen er slutt")
    }

    func testNeiFraForesatteMidtIStopperSendingenInnenEttMinuttOgSletterAlt() {
        ute()
        gaa(80, fart: 0)
        v.tjener.slutt = "nei"
        var s = 0
        while stand("hva") != "slutt", s < 100 {
            gaa(1, fart: 0)
            s += 1
        }
        XCTAssertLessThanOrEqual(s, 60)
        XCTAssertEqual(stand("grunn"), "nei")
        XCTAssertEqual(filer(), ["slutt"], "Bare hvorfor det sluttet, er igjen")
        XCTAssertNil(innhold("slutt").range(of: "Ulv|Far|Gul|65\\.|b7-|\\+47", options: .regularExpression))
        XCTAssertEqual(v.leter, .av)
        for felt in ["barn", "billett", "navn"] { XCTAssertNil(stand(felt)) }
        XCTAssertNotNil(stand("telefon"), "Barnet må kunne ringe treneren rett etter et nei")
        v.sendt = []
        gaa(120)
        XCTAssertEqual(v.sendt.count, 0, "Ingenting sendes etterpå")
        begynn()
        XCTAssertEqual(stand("hva"), "slutt")
        XCTAssertNil(stand("telefon"), "Nummeret ligger aldri på telefonen etterpå")
        v.ekte += 11 * 60_000
        v.trygg.tikk()
        XCTAssertEqual(stand("hva"), "kode")
        XCTAssertFalse(FileManager.default.fileExists(atPath: mappe.path))
    }

    func testEnUtloptTreningOgEnTelefonSomAldriFaarSvar() throws {
        ute()
        v.nett = "401"
        gaa(25)
        XCTAssertEqual(stand("grunn"), "gammel")
        v.trygg.lukk()
        v.nett = "ja"
        ute()
        v.ekte += 24 * 3_600_000 + 60_000
        begynn()
        v.trygg.tikk()
        XCTAssertEqual(stand("grunn"), "gammel")
        XCTAssertEqual(filer(), ["slutt"])
        v.trygg.lukk()
        ute()
        v.nett = "nei"
        try v.trygg.hjelp()
        v.ekte += 25 * 3_600_000
        begynn()
        v.trygg.tikk()
        XCTAssertEqual(stand("hjelp"), "ikke", "Et barn som har ropt om hjelp, gir den aldri opp")
    }

    // ---------- klokka og omstart ----------
    /// Alle stedene hos tjeneren skal ha en tid som er riktig, uansett hva telefonen trodde.
    private func riktigeTider(line: UInt = #line) {
        XCTAssertFalse(v.tjener.steder.isEmpty, line: line)
        XCTAssertTrue(v.tjener.tider.allSatisfy { $0 <= v.ekte + 1000 }, line: line)
        XCTAssertTrue(v.tjener.hull.allSatisfy { $0 >= 4000 }, "\(v.tjener.hull)", line: line)
    }

    func testNoenStillerKlokkaMidtI() {
        v.skjev = -3 * 3_600_000
        ute()
        gaa(40)
        v.nett = "nei"
        gaa(60)
        v.skjev = 5 * 3_600_000
        gaa(60)
        v.nett = "ja"
        gaa(30)
        riktigeTider()
        XCTAssertTrue(v.tjener.hull.allSatisfy { (5000...6000).contains($0) }, "Ingen hull og ingen hopp")
        XCTAssertTrue(sann("nytt"))
    }

    func testTelefonenSlaasAvOgPaaUtenDekningOgKlokkaHarGlemtAaret() {
        for (nr, skjev) in [0, 7_200_000, -T0].enumerated() {
            v.tjener.steder = [:]
            v.trygg.lukk()
            v.skjev = 0
            ute()
            v.nett = "nei"
            gaa(60)
            let ko = venter
            v.ekte += 90_000
            v.slaattPaa = v.ekte - 20_000
            if nr != 1 { v.oppstart += "x" } // i den andre runden sier ikke telefonen at den er slått på igjen, men tiden siden da er kortere enn før
            v.skjev = skjev
            begynn()
            XCTAssertTrue(klokka.omstartet)
            XCTAssertEqual(venter, ko)
            v.sendt = []
            gaa(40)
            XCTAssertTrue(v.sendt.allSatisfy { $0.tall("naa") > 1_750_000_000_000 }, "Tjeneren tar ikke imot en tid fra før 2001")
            v.nett = "ja"
            gaa(30)
            XCTAssertEqual(venter, 0)
            XCTAssertTrue(v.tjener.tider.allSatisfy { $0 <= v.ekte + 1000 }, "Et sted blir aldri nyere enn det er")
            if skjev == 0 { riktigeTider() }
            v.tjener.slutt = "ferdig"
            gaa(25)
            XCTAssertEqual(stand("hva"), "slutt")
            v.tjener.slutt = nil
        }
    }

    func testEnNyAppUtenLovTilPosisjonenSierDetTilTreneren() {
        ute()
        gaa(20)
        begynn()
        v.harLov = false
        v.sendt = []
        gaa(25, gps: false)
        XCTAssertEqual(v.sendt.last?.ordet("g"), "av")
        XCTAssertEqual(stand("gps"), "av")
        v.harLov = true
        gaa(30)
        XCTAssertEqual(stand("gps"), "god")
    }

    func testOdelagteFilerStopperIkkeAppen() throws {
        ute()
        v.nett = "nei"
        gaa(60)
        try "{\"n\":".write(to: mappe.appendingPathComponent("ko/7"), atomically: false, encoding: .utf8)
        try "x".write(to: mappe.appendingPathComponent("ko/99.ny"), atomically: false, encoding: .utf8)
        begynn()
        v.nett = "ja"
        gaa(30)
        XCTAssertEqual(stand("hva"), "send")
        for tekst in ["{\"billett\":\"b7\"}", "", "x"] {
            try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
            try tekst.write(to: mappe.appendingPathComponent("okt"), atomically: false, encoding: .utf8)
            begynn()
            XCTAssertEqual(stand("hva"), "kode")
        }
    }

    // ---------- hjelpeknappen ----------
    /// Holder fingeren nede så lenge. Appen ser etter hvert 30. millisekund, unntatt i oppholdene [fra, til]. Et slipp i et opphold blir først lest 50 ms etter at appen går igjen, med tiden det egentlig skjedde.
    private func holder(_ sekunder: Double, _ opphold: [(Double, Double)] = []) -> Bool {
        var t = 0.0, h = Hold(100, 100)
        while t < 40 {
            t += 0.03
            var lest = sekunder
            for (fra, til) in opphold {
                if t > fra, t < til { t = til }
                if sekunder >= fra, sekunder <= til { lest = til + 0.05 }
            }
            if t >= lest { return h.slapp(100 + sekunder) }
            if h.gaar(100 + t) { return true }
        }
        return false
    }

    func testEtKortTrykkErAldriEtRopOmHjelp() {
        XCTAssertTrue(holder(10.01))
        XCTAssertTrue(holder(12))
        for slapp in stride(from: 0.05, to: 9.99, by: 0.13) {
            XCTAssertFalse(holder(slapp), "\(slapp)")
            for stille in [0.2, 0.5, 2, 8, 15] {
                for foer in [0.0, 0.03, 0.1, 0.5, 3] { XCTAssertFalse(holder(slapp, [(max(0, slapp - foer), slapp + stille)]), "Slapp etter \(slapp) s, mens appen sto stille i \(stille) s") }
            }
        }
        for opphold in [(0.5, 3.0), (9.9, 12.0), (3.0, 11.0), (0.0, 15.0)] {
            XCTAssertTrue(holder(20, [opphold]), "Den som fortsatt holder, får hjelp")
            XCTAssertTrue(holder(10.2, [opphold]), "Et langt nok trykk går aldri tapt")
        }
    }

    func testNedtellingen() {
        var h = Hold(100, 100), sett = [h.igjen]
        for i in 1...399 {
            XCTAssertFalse(h.gaar(100 + Double(i) * 0.025))
            if h.igjen != sett.last { sett.append(h.igjen) }
        }
        XCTAssertEqual(sett, Array((1...10).reversed()))
        XCTAssertGreaterThan(h.del, 0.99)
    }

    /// De samme tallene som på nettsiden og Android.
    func testHjelpeknappenErSomAvtalt() throws {
        let j = try felles("lyd/hjelp.json"), hold = try XCTUnwrap(Varsling.HJELP["hold"]), s = { (n: String, f: String) in j[n]?[f]?.somDesimal ?? -1 }
        XCTAssertEqual([Double(Hold.SEKUNDER), Hold.UTENFOR, Hold.KO * 1000, Hold.STAAR * 1000], ["sekunder", "utenfor", "ko", "staar"].map { j[$0]?.somDesimal ?? -1 })
        // Pipene, regnet ut fra tallene i filen
        var ventet: [[Double]] = [], t = 0.0
        while t < s2(j, "sekunder") * 1000 {
            let slag = s2(j, "sekunder") * 1000 - t <= s("slutt", "sekunder") * 1000 ? "slutt" : "pip"
            ventet.append([t] + (j[slag]?["toner"]?.liste.first?.liste.compactMap(\.somDesimal) ?? []))
            t += s(slag, "hver")
        }
        var fikk: [[Double]] = [], ved = 0
        for q in hold.toner {
            if q.hz > 0 { fikk.append([Double(ved), q.hz, Double(q.ms)]) }
            ved += q.ms
        }
        XCTAssertEqual(fikk, ventet)
        XCTAssertEqual(ved, Hold.SEKUNDER * 1000)
        XCTAssertEqual(hold.rist.map { [Double($0.fra), Double($0.ms)] }, ventet.map { [$0[0], j["pip"]?["rist"]?.liste.first?.somDesimal ?? -1] })
        for navn in ["sendt", "ikke"] {
            let v = try XCTUnwrap(Varsling.HJELP[navn]), rist = try XCTUnwrap(j[navn]?["rist"]).liste.compactMap(\.somDesimal)
            XCTAssertEqual(v.toner.map { [$0.hz, Double($0.ms)] }, j[navn]?["toner"]?.liste.map { $0.liste.compactMap(\.somDesimal) })
            XCTAssertEqual(v.rist.map { Double($0.ms) }, stride(from: 0, to: rist.count, by: 2).map { rist[$0] })
            XCTAssertEqual(v.rist.map { Double($0.fra) }, stride(from: 0, to: rist.count, by: 2).map { rist[..<$0].reduce(0, +) })
            XCTAssertEqual(v.styrke, j["styrke"]?.somDesimal)
        }
        XCTAssertEqual(hold.styrke, j["styrke"]?.somDesimal)
    }

    private func s2(_ j: Json, _ navn: String) -> Double { j[navn]?.somDesimal ?? -1 }

    // ---------- ordene ----------
    /// Orienteringsløpere i Norge bruker ikke fløyte.
    func testIngenTekstNevnerFloyte() throws {
        XCTAssertNil(try lesTekst("felles/tekster/nb.json").range(of: "fløyt|blås", options: [.regularExpression, .caseInsensitive]))
    }

    func testSkjermenOgVarseletSierBareDetViVet() throws {
        let ord = Ord(try lesTekst("felles/tekster/nb.json"))
        func tittel() -> String { ord.trygg(v.trygg.tilstand()).tittel }
        func tekst(_ skjermen: Bool = false) -> String { ord.trygg(v.trygg.tilstand(), skjermen: skjermen).tekst }
        XCTAssertNil(bli())
        gaa(1)
        XCTAssertEqual(tittel(), "Denne telefonen heter Gul 3")
        v.tjener.koblet = true
        gaa(5)
        XCTAssertEqual(tittel(), "Treneren ser hvor du er")
        XCTAssertEqual(tekst(), "Foresatte også. Slutter når du er inne.", "Navn står ikke på en låst skjerm")
        XCTAssertEqual(tekst(true), "Far også. Slutter når du er inne.")
        v.tjener.folger = 0
        gaa(25)
        XCTAssertEqual(tittel(), "Telefonen sender hvor du er")
        v.tjener.folger = 1
        gaa(120, gps: false)
        XCTAssertEqual(tittel(), "Telefonen leter etter stedet")
        gaa(25)
        v.nett = "nei"
        gaa(61)
        XCTAssertEqual(tittel(), "Ikke kontakt")
        try v.trygg.hjelp()
        svarene()
        XCTAssertEqual([tittel(), tekst(true)], ["Ikke sendt", "Bli der du er. Ring treneren."])
        XCTAssertEqual(tekst(), "Bli der du er.", "Knappen er ikke på låst skjerm")
        XCTAssertEqual(ord.trygg(v.trygg.tilstand().byttet("telefon", .null), skjermen: true).tekst, "Bli der du er.", "Uten et nummer kan ikke barnet ringe")
        v.nett = "ja"
        gaa(6)
        XCTAssertEqual([tittel(), tekst()], ["Sendt", "Bli der du er."])
        v.tjener.hvor = "inne"
        gaa(11)
        XCTAssertEqual(tittel(), "Du er inne")
        for grunn in ["ferdig", "nei", "fjernet", "gammel"] {
            let t = ord.trygg(v.trygg.tilstand().byttet("hva", .tekst("slutt")).byttet("grunn", .tekst(grunn)))
            XCTAssertFalse(t.tittel.isEmpty || t.tekst.isEmpty)
        }
    }
}

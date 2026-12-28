import XCTest
@testable import Kjerne

private final class ProveSkjerm: Skjermen {
    var gjort: [String] = []
    var venter: [(Bool) -> Void] = [] // lyder som ikke er ferdige
    var haandLyd = false
    var svarPosisjon: ((String) -> Void)?

    func nySide() { gjort.append("ny side") }
    func bePosisjon(_ svar: @escaping (String) -> Void) { svarPosisjon = svar }
    func folgPosisjon(_ paa: Bool) { gjort.append("følg \(paa)") }
    func beVarsler(_ svar: @escaping (String) -> Void) { svar("ja") }
    func klar(_ svar: @escaping (Klar) -> Void) { svar(Klar(posisjon: "ja", varsler: "ikke-spurt", volum: 80, sparing: false)) }
    func provLyd(_ navn: String, _ svar: @escaping (Bool) -> Void) { if haandLyd { venter.append(svar) } else { svar(true) } }
    func apneInnstillinger(_ hva: String) { gjort.append("innstillinger \(hva)") }
    func lagre(navn: String, type: String, tekst: String) { gjort.append("lagre \(navn) \(type) \(tekst)") }
    func apneUt(_ url: String) { gjort.append("ut \(url)") }
    var turene: Turer?
    func logg(_ hva: String, _ data: Json, _ svar: @escaping (Result<Json, Nei>) -> Void) {
        do { svar(.success(try turene!.kall(hva, data))) } catch { svar(.failure(error as! Nei)) }
    }
    func stille(_ ms: Int) { gjort.append("stille \(ms)") }
    func trygg(_ hva: String, _ kode: String, _ svar: @escaping (Result<Json, Nei>) -> Void) {
        gjort.append("\(hva) \(kode)")
        svar(hva == "trygg.hjelp" ? .failure(Nei(feil: "ugyldig")) : .success(.av(("hva", .tekst("kode")))))
    }
}

final class BroTests: LopProve {
    private let skjerm = ProveSkjerm()
    private var svarene: [Json] = []
    private var broen: Bro!

    override func setUpWithError() throws {
        try super.setUpWithError()
        svarene = []
        broen = Bro(lopene, skjerm, utgave: "1.0.7")
    }

    private func send(_ j: Json) -> Json? {
        let foer = svarene.count
        broen.ta(j.utskrift) { self.svarene.append(Json($0)!) }
        return svarene.count == foer + 1 ? svarene.last : nil
    }

    /// Hele avtalen: teksten i «send» gir et svar med samme id og samme form som «svar». Løpet startes først, og slettes sist.
    func testHvertKallIBroenSvarerSomEksemplet() throws {
        let alle = try XCTUnwrap(bro["kall"]).liste
        let rekkefolge = alle.filter { $0["hva"]?.ord != "lop.slett" } + alle.filter { $0["hva"]?.ord == "lop.slett" }
        XCTAssertGreaterThanOrEqual(rekkefolge.count, 28)
        let turverden = Turprove()
        skjerm.turene = Turer(mappe.appendingPathComponent("tur"), turverden)
        for k in rekkefolge {
            let hva = k["hva"]!.ord!
            var svar = send(k["send"]!)
            if hva == "logg.start" {
                turverden.klokke += 1000
                skjerm.turene?.sted(lon: -27.48, lat: 65.1172, feil: 5, tid: turverden.klokke)
            }
            if hva == "posisjon.be" {
                XCTAssertNil(svar, "Løperen må svare først")
                skjerm.svarPosisjon?("ja")
                svar = svarene.last
            }
            XCTAssertEqual(svar?["v"], k["svar"]?["v"], hva)
            XCTAssertEqual(svar?["id"], k["svar"]?["id"], hva)
            XCTAssertEqual(svar?["ok"], .bool(true), "\(hva): \(svar?.utskrift ?? "ikke noe svar")")
            if hva == "lop.tilstand", k["send"]?["data"]?["id"] == nil { // eksemplet er uten et løp, men her går det et
                XCTAssertEqual(svar?["data"]?["side"]?.utskrift, try startData["side"]?.utskrift, "side kommer tilbake helt likt")
            } else {
                lik(k["svar"]!["data"]!, svar?["data"], hva)
            }
        }
        XCTAssertEqual(filer, ["tur"], "Løpet er slettet for godt")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: mappe.appendingPathComponent("tur").path), [], "Turen også")
        XCTAssertNotNil(send(.av(("v", .nr(1)), ("id", .nr(1)), ("hva", .tekst("lop.tilstand")), ("data", .objekt([]))))?["data"])
        XCTAssertEqual(skjerm.gjort, ["ny side", "følg true", "følg false", "innstillinger posisjon", "lagre Prøveløypa 2025-12-25.gpx application/gpx+xml Innholdet i filen, som tekst", "ut https://omap.stromberg.no/vis?k=12#samle"])
    }

    func testHvertNeiErEtOrdIAvtalen() throws {
        let ord = try XCTUnwrap(bro["ord"]?["feil"]).liste.compactMap(\.ord)
        func feil(_ hva: String, _ data: Json) -> String? {
            let s = send(.av(("v", .nr(1)), ("id", .nr(9)), ("hva", .tekst(hva)), ("data", data)))
            XCTAssertEqual(s?["ok"], .bool(false), hva)
            XCTAssertTrue(ord.contains(s?["feil"]?.ord ?? ""))
            return s?["feil"]?.ord
        }
        XCTAssertEqual(feil("finnes.ikke", .objekt([])), "ukjent")
        XCTAssertEqual(feil("lop.finnesikke", .objekt([])), "ukjent")
        XCTAssertEqual(feil("lop.knapp", .av(("id", .tekst(ID)), ("i", .nr(1)))), "finnes-ikke")
        XCTAssertEqual(feil("lenke.ut", .av(("url", .tekst("http://eksempel.no/")))), "ugyldig")
        XCTAssertEqual(feil("lenke.ut", .av(("url", .tekst("tel:113")))), "ugyldig")
        XCTAssertEqual(feil("lenke.ut", .objekt([])), "ugyldig")
        XCTAssertEqual(feil("lyd.prov", .av(("hva", .tekst("borte")))), "ugyldig")
        XCTAssertEqual(feil("innstillinger.apne", .av(("hva", .tekst("alt")))), "ugyldig")
        XCTAssertEqual(feil("fil.lagre", .av(("navn", .tekst("../x")), ("type", .tekst("text/plain")), ("data", .tekst("")))), "ugyldig")
        verden.stengtMed = "posisjon-nei"
        XCTAssertEqual(feil("lop.start", try startData), "posisjon-nei")
        XCTAssertEqual(skjerm.gjort, [])
    }

    func testAlleInnstillingeneIAvtalenKanAapnes() throws {
        let ord = try XCTUnwrap(bro["ord"]?["innstillinger"]).liste.compactMap(\.ord)
        for navn in Set(ord + ["lyd"]).sorted() {
            XCTAssertEqual(send(.av(("v", .nr(1)), ("id", .nr(5)), ("hva", .tekst("innstillinger.apne")), ("data", .av(("hva", .tekst(navn))))))?["ok"], .bool(true), navn)
            XCTAssertEqual(skjerm.gjort.last, "innstillinger \(navn)")
        }
    }

    func testDetSomIkkeErEnMeldingFaarIkkeSvar() throws {
        for t in ["", "hei", "[]", "{}", #"{"v":1,"hva":"app.hei"}"#, #"{"v":1,"id":"1","hva":"app.hei"}"#, #"{"v":1,"id":1}"#, #"{"v":2,"id":1,"hva":"app.hei"}"#, #"{"id":1,"hva":"app.hei"}"#] {
            broen.ta(t) { _ in XCTFail("Svarte på \(t)") }
        }
        XCTAssertEqual(send(try XCTUnwrap(Json(#"{"v":1,"id":3,"hva":"app.hei","data":7,"nytt":true}"#)))?["ok"], .bool(true), "Ukjente felter overses")
    }

    func testSvareneKommerIRekkefolgenOgSporsmaalHolderIkkeIgjenResten() throws {
        skjerm.haandLyd = true
        let send = { (id: Int, hva: String, d: Json) in self.broen.ta(Json.av(("v", .nr(1)), ("id", .nr(id)), ("hva", .tekst(hva)), ("data", d)).utskrift) { self.svarene.append(Json($0)!) } }
        send(1, "posisjon.be", .objekt([]))
        send(2, "lyd.prov", .av(("hva", .tekst("mål"))))
        send(3, "lop.klar", .objekt([]))
        send(4, "finnes.ikke", .objekt([]))
        XCTAssertEqual(svarene.count, 0)
        skjerm.venter.removeFirst()(true)
        XCTAssertEqual(svarene.compactMap { $0["id"]?.somHeltall }, [2, 3, 4])
        skjerm.svarPosisjon?("aldri")
        XCTAssertEqual(svarene.last?.utskrift, #"{"v":1,"id":1,"ok":true,"data":"aldri"}"#)
    }

    func testAppenSierAtDenKanAltIEksemplet() throws {
        XCTAssertEqual(try XCTUnwrap(kall("app.hei")["svar"]?["data"]?["kan"]).navn.sorted(), Bro.KAN.filter { $0 != "trygg" }.sorted(), "trygg står i felles/trygg/bro.json")
        XCTAssertEqual(try XCTUnwrap(bro["ord"]?["lyd"]).liste.compactMap(\.ord), Bro.LYDER)
        XCTAssertEqual(send(try XCTUnwrap(kall("app.hei")["send"]))?["data"]?["app"], .tekst("iphone"))
    }

    func testKalleneTilTryggTreningGaarForbiKoen() throws {
        skjerm.haandLyd = true
        broen.ta(#"{"v":1,"id":1,"hva":"lyd.prov","data":{"hva":"post"}}"#) { _ in }
        XCTAssertEqual(try felles("trygg/bro.json")["kall"]?.liste.compactMap { $0["hva"]?.ord }.filter { !Bro.TRYGG.contains($0) }, ["trygg.stille"])
        XCTAssertEqual(send(try XCTUnwrap(Json(#"{"v":1,"id":2,"hva":"trygg.bli","data":{"kode":"135790"}}"#)))?.utskrift, #"{"v":1,"id":2,"ok":true,"data":{"hva":"kode"}}"#)
        XCTAssertEqual(send(try XCTUnwrap(Json(#"{"v":1,"id":3,"hva":"trygg.hjelp"}"#)))?.utskrift, #"{"v":1,"id":3,"ok":false,"feil":"ugyldig"}"#)
        XCTAssertEqual(skjerm.gjort, ["trygg.bli 135790", "trygg.hjelp "])
    }

    func testStilleGaarForbiKoenOgTarBareDetAvtaltTallet() throws {
        skjerm.haandLyd = true
        broen.ta(#"{"v":1,"id":1,"hva":"lyd.prov","data":{"hva":"post"}}"#) { _ in } // henger
        let k = try XCTUnwrap(felles("trygg/bro.json")["kall"]?.liste.first { $0["hva"]?.ord == "trygg.stille" })
        XCTAssertEqual(send(try XCTUnwrap(k["send"]))?.utskrift, k["svar"]?.utskrift)
        for ms in ["0", "1250", "15000", "12.0"] { XCTAssertEqual(send(try XCTUnwrap(Json(#"{"v":1,"id":2,"hva":"trygg.stille","data":{"ms":\#(ms)}}"#)))?.utskrift, #"{"v":1,"id":2,"ok":true,"data":null}"#, ms) }
        for data in ["{}", #"{"ms":-1}"#, #"{"ms":15001}"#, #"{"ms":1.5}"#, #"{"ms":"5"}"#, #"{"ms":null}"#, #"{"ms":1e30}"#, "7"] { XCTAssertEqual(send(try XCTUnwrap(Json(#"{"v":1,"id":3,"hva":"trygg.stille","data":\#(data)}"#)))?["feil"], .tekst("ugyldig"), data) }
        XCTAssertEqual(skjerm.gjort, ["stille 12100", "stille 0", "stille 1250", "stille 15000", "stille 12"])
    }

    func testStillheten() {
        var s = Stillhet()
        XCTAssertFalse(s.gjelder(5))
        s.be(12_100, 10)
        XCTAssertTrue(s.gjelder(22))
        XCTAssertFalse(s.gjelder(22.2), "Den går ut av seg selv")
        s.be(12_100, 10)
        s.be(1250, 11)
        XCTAssertFalse(s.gjelder(13), "Det siste gjelder, også når det er kortere")
        s.be(12_100, 20)
        s.be(0, 21)
        XCTAssertFalse(s.gjelder(21))
    }

    /// Beskjedene appen sender av seg selv, har samme form som i «fra». posisjon.ny lages i Motor, og prøves i simulatoren.
    func testVinkeneHarRiktigForm() throws {
        try start()
        lopene.sted(lon: -27.48, lat: 65.1175, feil: 5, tid: verden.klokke)
        try be("lop.knapp", ("i", .nr(1)))
        for hva in ["lop.hendelse", "lop.gps"] {
            let eksempel = try XCTUnwrap(bro["fra"]?.liste.first { $0["hva"]?.ord == hva }?["data"]), mitt = try XCTUnwrap(verden.sendt.first { $0.hva == hva }).data
            XCTAssertEqual(mitt.navn, eksempel.navn)
            lik(eksempel, mitt, hva)
        }
    }
}

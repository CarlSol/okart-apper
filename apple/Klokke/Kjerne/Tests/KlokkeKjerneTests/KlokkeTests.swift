import Foundation
import XCTest
@testable import KlokkeKjerne
@testable import OkartRegler

/// Hele appen uten skjermen: henting, løpet, og det som skjer når noe går galt.
@MainActor
final class KlokkeTests: XCTestCase {
    private func tomKlokke(_ v: Proveverden) -> (Klokke, Lager) {
        let lager = Lager(FileManager.default.temporaryDirectory.appendingPathComponent("okart-\(UUID().uuidString)"))
        return (Klokke(v, lager, bredde: 324, hoyde: 394), lager)
    }

    // ---------- hente løypa ----------
    func testLoypaHentesMedFireSifreOgLiggerPaKlokkaEtterpa() async throws {
        let v = Proveverden(), q = try okk(), (k, lager) = tomKlokke(v)
        XCTAssertEqual(k.skjerm, .meny)
        v.json(#"{"kode":"4719","lapp":"abc","sek":600}"#)
        k.hentTall()
        var ok = await ventTil { k.skjerm == .tall }
        XCTAssertTrue(ok)
        XCTAssertEqual(k.tall, "4719")
        v.json(#"{"venter":1}"#)
        v.naa += 4000
        k.tikk()
        ok = await ventTil { v.svar.isEmpty }
        XCTAssertEqual(k.skjerm, .tall)
        _ = await ventTil { false } // svaret skal rekke fram
        v.svar.append(nil) // nettet er borte et øyeblikk
        v.naa += 4000
        k.tikk()
        ok = await ventTil { k.borte }
        XCTAssertTrue(ok)
        v.svar.append(Nettsvar(status: 200, data: try endret(q.json) { $0["bill"] = "b1" }))
        v.naa += 4000
        k.tikk()
        ok = await ventTil { k.skjerm == .faatt }
        XCTAssertTrue(ok)
        XCTAssertTrue(v.gpsPaa) // GPS-en får tid til å våkne mens løperen leser
        v.svar += [Nettsvar(status: 500, data: Data()), Nettsvar(status: 200, data: q.alt)]
        k.taImot()
        XCTAssertEqual(k.skjerm, .henter)
        ok = await ventTil { k.skjerm == .sedeg }
        XCTAssertTrue(ok)
        XCTAssertFalse(k.manglerKart)
        XCTAssertEqual(v.spurte, ["/k/ny", "/k/v/abc", "/k/v/abc", "/k/v/abc", "/k/b/b1/alt", "/k/b/b1/alt"])
        k.lest()
        XCTAssertEqual(k.skjerm, .klar)
        k.lukk()
        XCTAssertFalse(v.gpsPaa)
        XCTAssertEqual(k.loyper.map { $0.navn }, ["Løype 2"])
        // etterpå trengs det ikke noe nett
        k.apne(k.loyper[0].id)
        XCTAssertEqual(k.skjerm, .sedeg)
        XCTAssertFalse(k.manglerKart)
        XCTAssertEqual(v.spurte.count, 6)
        XCTAssertNotNil(lager.kart(k.loyper[0].id))
    }

    func testLoperenFarViteHvaHunSkalGjoreNarNoeGarGalt() async throws {
        let v = Proveverden(), q = try okk(), (k, _) = tomKlokke(v)
        k.hentTall() // uten nett
        var ok = await ventTil { k.skjerm == .stopp }
        XCTAssertTrue(ok)
        XCTAssertTrue(k.tekst.contains("uten nett"))
        XCTAssertEqual(k.igjen, .tall)
        func medTall() async {
            v.json(#"{"kode":"0042","lapp":"abc","sek":600}"#)
            k.hentTall()
            _ = await ventTil { k.skjerm == .tall }
            v.naa += 4000
        }
        let bill = try endret(q.json) { $0["bill"] = "b" }
        let prover: [(Nettsvar, String, Igjen)] = [
            (Nettsvar(status: 404, data: Data(#"{"feil":"Fra tjeneren."}"#.utf8)), "Fra tjeneren.", .tall),
            (Nettsvar(status: 200, data: try endret(bill) { $0["g"] = [1] }), "Løypa kom ikke helt fram. Send den på nytt.", .tall),
            (Nettsvar(status: 200, data: q.json), "Løypa kom ikke helt fram. Send den på nytt.", .tall), // uten billett
            (Nettsvar(status: 200, data: try endret(bill) { $0["v"] = 2 }), "O-kart på klokka er for gammel. Oppdater appen.", .meny),
        ]
        for (svar, venter, igjen) in prover {
            await medTall()
            v.svar.append(svar)
            k.tikk()
            ok = await ventTil { k.skjerm == .stopp }
            XCTAssertTrue(ok)
            XCTAssertEqual(k.tekst, venter)
            XCTAssertEqual(k.igjen, igjen)
        }
        k.proevIgjen()
        XCTAssertEqual(k.skjerm, .meny)
        await medTall()
        v.naa += 600_000
        k.tikk()
        XCTAssertEqual(k.tekst, "Tallet gjelder ikke lenger.")
        XCTAssertEqual(Klokke.hvorfor(Nettsvar(status: 429, data: Data()), "x"), "For mange har spurt herfra. Vent ti minutter.")
        XCTAssertEqual(Klokke.hvorfor(Nettsvar(status: 418, data: Data()), "x"), "x")
    }

    func testKartetSomIkkeKomKanHentesIgjen() async throws {
        let q = try okk(), l = try await Proveloper(q.json) // løypa ligger på klokka, men kartet mangler
        var ok = await ventTil { !l.klokke.henterKart }
        XCTAssertTrue(ok)
        XCTAssertTrue(l.klokke.manglerKart)
        XCTAssertFalse(l.klokke.kartBorte)
        XCTAssertTrue(l.klokke.kartStopp.contains("uten nett"))
        l.verden.svar = [Nettsvar(status: 200, data: Data("tull".utf8)), Nettsvar(status: 200, data: q.alt)]
        l.klokke.hentKart()
        ok = await ventTil { !l.klokke.manglerKart }
        XCTAssertTrue(ok)
        let m = try await Proveloper(q.json)
        _ = await ventTil { !m.klokke.henterKart }
        m.verden.json(#"{"feil":"x"}"#, 404)
        m.klokke.hentKart()
        ok = await ventTil { m.klokke.kartBorte }
        XCTAssertTrue(ok)
        m.start() // løypa kan løpes likevel
        XCTAssertEqual(m.klokke.skjerm, .lop)
    }

    func testFemLoyperPaKlokkaOgDenSjetteTarPlassenTilDenEldste() throws {
        let v = Proveverden(), q = try okk(), (k, lager) = tomKlokke(v)
        for i in 0..<7 {
            let json = try endret(q.json) { $0["id"] = "prove\(i == 6 ? 5 : i)"; $0["navn"] = "nummer \(i)" }
            XCTAssertTrue(lager.legg(json, try Pakke(json: json), "b\(i)"))
        }
        XCTAssertEqual(k.loyper.map { $0.navn }, ["nummer 6", "nummer 4", "nummer 3", "nummer 2", "nummer 1"])
        XCTAssertNil(lager.loype("prove0"))
        k.slettLoype("prove3")
        XCTAssertEqual(k.loyper.count, 4)
        XCTAssertNil(lager.loype("prove3"))
        k.apne("finnes ikke")
        XCTAssertEqual(k.tekst, "Løypa er borte. Hent den på nytt.")
        XCTAssertNil(lager.kart("../../noe")) // navnet fra nettet kan ikke peke ut av mappen
    }

    // ---------- løpet ----------
    func testEtHeltLop() async throws {
        let l = try await Proveloper(), k = l.klokke
        XCTAssertEqual(k.skjerm, .klar)
        k.begynn() // ingen GPS ennå
        XCTAssertEqual(k.skjerm, .klar)
        l.start()
        XCTAssertEqual(k.skjerm, .lop)
        XCTAssertEqual(l.verden.okter, ["start"])
        var saa: Set<Skjerm> = []
        k.endret = { saa.insert(k.skjerm) }
        for i in 1..<l.p.steder.count {
            saa = []
            l.gaa((l.p.steder[i].x, l.p.steder[i].y))
            if l.p.steder[i].slag == .post {
                l.staa(6)
                XCTAssertTrue(saa.contains(.tatt), "post \(i)")
                XCTAssertFalse(saa.contains(.feilpost), "post \(i)")
                XCTAssertEqual(k.post, i)
                XCTAssertEqual(k.skjerm, .lop)
                XCTAssertEqual(k.tatte, i)
            }
        }
        l.staa(3)
        XCTAssertEqual(k.skjerm, .resultat)
        XCTAssertTrue(k.iMaal)
        XCTAssertEqual(l.verden.varsler, [.start] + Array(repeating: .post, count: 9) + [.maal])
        XCTAssertEqual(k.rader.count, 10)
        XCTAssertTrue(k.rader.allSatisfy { $0.tatt })
        XCTAssertEqual(k.rader.last?.navn, "Mål")
        XCTAssertEqual(k.merknader, [])
        XCTAssertEqual(l.verden.turer.count, 0) // ingenting lagres uten et ja
        k.ferdigLest()
        k.lagreTuren()
        let ok = await ventTil { k.skjerm == .lagret }
        XCTAssertTrue(ok)
        let t = try XCTUnwrap(l.verden.turer.first)
        XCTAssertEqual(t.poster.count, 10)
        XCTAssertGreaterThan(t.spor.count, 900)
        XCTAssertTrue(zip(t.spor, t.spor.dropFirst()).allSatisfy { $0.punkt.tid < $1.punkt.tid })
        k.meny()
        XCTAssertFalse(l.verden.gpsPaa)
        l.omstart(etter: 1000)
        XCTAssertEqual(l.klokke.skjerm, .meny) // løpet er lagret og glemt
    }

    func testSierLoperenNeiBlirTurenBorte() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        l.gaa(til: 1)
        l.staa(6)
        k.aapneValg()
        k.velg(.avslutt)
        k.ja() // et dobbelt trykk avgjør ingenting
        XCTAssertEqual(k.skjerm, .bekreft)
        l.verden.naa += 800
        k.ja()
        XCTAssertEqual(k.skjerm, .resultat)
        XCTAssertFalse(k.iMaal)
        XCTAssertEqual(k.rader[1].tid, "mangler")
        k.ferdigLest()
        k.ikkeLagre()
        k.nei()
        XCTAssertEqual(k.skjerm, .lagre)
        k.ikkeLagre()
        l.verden.naa += 800
        k.ja()
        XCTAssertEqual(k.skjerm, .meny)
        XCTAssertEqual(l.verden.okter, ["start", "kast"])
        XCTAssertEqual(l.verden.turer.count, 0)
        l.omstart(etter: 1000)
        XCTAssertEqual(l.klokke.skjerm, .meny)
    }

    // ---------- Helse svarer ikke alltid ----------
    /// Venter til skjermen er der, og ser at tidene og postene alltid synes.
    private func venter(_ l: Proveloper, _ s: Skjerm, _ linje: UInt = #line) async {
        let ok = await ventTil { l.klokke.skjerm == s }
        XCTAssertTrue(ok, "\(l.klokke.skjerm), ikke \(s)", line: linje)
        XCTAssertEqual(l.klokke.tatte, 1, line: linje)
        XCTAssertGreaterThan(l.klokke.tid, 0, line: linje)
        XCTAssertFalse(l.klokke.rader.isEmpty, line: linje)
    }

    private func ro() async { for _ in 0..<50 { await Task.yield() } }

    func testHelseFeilerOgLoperenProverIgjen() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.lopOgLagre("feil")
        XCTAssertEqual(k.skjerm, .lagrer)
        await venter(l, .ikkeLagret)
        l.verden.helse = "ikkeLov"
        k.lagreTuren()
        await venter(l, .ikkeLagret)
        XCTAssertTrue(k.ikkeLov)
        XCTAssertFalse(k.slaaAvOgPaa)
        l.verden.helse = "ja"
        k.lagreTuren()
        await venter(l, .lagret)
        XCTAssertFalse(k.ikkeLov)
        XCTAssertEqual(l.verden.iTrening.count, 1)
        XCTAssertEqual(Set(l.verden.turer.map { $0.id } + l.verden.merker).count, 1)
        k.lagreLopet() // appen legges bort mens «Lagret» vises
        l.omstart(etter: 1000)
        XCTAssertEqual(l.klokke.skjerm, .meny)
    }

    func testKlokkaProverSelvEnGangTilForDenSpor() async throws {
        let l = try await Proveloper(), k = l.klokke
        var saa: Set<Skjerm> = []
        k.endret = { saa.insert(k.skjerm) }
        l.lopOgLagre("feil1")
        await venter(l, .lagret)
        XCTAssertFalse(saa.contains(.ikkeLagret))
        XCTAssertEqual(l.verden.turer.count, 2)
        XCTAssertEqual(l.verden.iTrening.count, 1)
    }

    func testHelseSvarerAldri() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.lopOgLagre("aldri")
        await ro()
        await venter(l, .lagrer)
        l.verden.fristUte()
        await venter(l, .ikkeLagret)
        k.lagreTuren()
        await ro()
        l.verden.fristUte()
        await venter(l, .ikkeLagret)
        XCTAssertEqual(l.verden.turer.count, 1) // aldri et nytt forsøk mens det første kan komme fram
        XCTAssertFalse(k.slaaAvOgPaa)
        k.lagreTuren()
        await ro()
        l.verden.fristUte()
        await venter(l, .ikkeLagret)
        XCTAssertTrue(k.slaaAvOgPaa)
        l.verden.helse = "ja"
        l.omstart(etter: 60_000) // turen ligger på klokka fortsatt
        await venter(l, .lagret)
        XCTAssertEqual(l.verden.iTrening.count, 1)
        l.verden.svar("ja")
    }

    func testHelseSvarerEtterFristen() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.lopOgLagre("sen")
        await ro()
        l.verden.fristUte()
        await venter(l, .ikkeLagret)
        k.ikkeLagre()
        XCTAssertEqual(k.skjerm, .bekreft)
        l.verden.svar("ja")
        await venter(l, .lagret)
        l.verden.naa += 5000
        k.ja() // spørsmålet gjelder ikke lenger
        XCTAssertEqual(k.skjerm, .lagret)
        k.lagreTuren()
        await ro()
        XCTAssertEqual(l.verden.iTrening.count, 1)
        XCTAssertEqual(l.verden.turer.count, 1)
    }

    func testTurenLiggerDerAltNarAppenStarterIgjen() async throws {
        let l = try await Proveloper()
        l.lopOgLagre("sen")
        await ro()
        l.verden.helse = "ja"
        l.omstart(etter: 5000)
        await venter(l, .lagret)
        XCTAssertEqual(l.verden.iTrening.count, 1)
        XCTAssertEqual(l.verden.turer.count, 1)
        l.verden.svar("ja")
    }

    func testVetIkkeKlokkaOmTurenLiggerDerSkriverDenIkke() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.lopOgLagre("feil")
        await venter(l, .ikkeLagret)
        l.verden.helse = "blind"
        k.lagreTuren()
        await venter(l, .ikkeLagret)
        XCTAssertEqual(l.verden.turer.count, 2) // de to fra før klokka mistet svaret
    }

    func testHopperLoperenOverErTurenBorteOgNesteTurLagres() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.lopOgLagre("aldri")
        await ro()
        l.verden.fristUte()
        await venter(l, .ikkeLagret)
        k.tilbake()
        k.lukk()
        XCTAssertEqual(k.skjerm, .resultat)
        k.ferdigLest()
        XCTAssertEqual(k.skjerm, .ikkeLagret)
        k.ikkeLagre()
        k.nei()
        XCTAssertEqual(k.skjerm, .ikkeLagret)
        k.ikkeLagre()
        l.verden.naa += 800
        k.ja()
        XCTAssertEqual(k.skjerm, .meny)
        l.verden.helse = "ja"
        k.apne(l.p.id)
        k.lest()
        l.x = l.p.steder[0].x
        l.y = l.p.steder[0].y
        l.lopOgLagre("ja")
        await venter(l, .lagret)
        l.verden.svar("ja") // svaret om den første kommer til slutt, og rører ikke den nye
        await ro()
        XCTAssertEqual(k.skjerm, .lagret)
        k.meny()
        XCTAssertEqual(k.skjerm, .meny)
    }

    func testFristenGjelderOgsaNarSvaretAldriKommer() async throws {
        do {
            try await innen(0.05) { try await Task.sleep(nanoseconds: 3_000_000_000) }
            XCTFail("Skulle ha gitt opp")
        } catch { XCTAssertTrue(error is Treg) }
        let svar = try await innen(5) { 7 }
        XCTAssertEqual(svar, 7)
    }

    func testFeilPostSierFraOgLopetGarVidere() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        l.gaa((l.p.steder[2].x, l.p.steder[2].y))
        if k.skjerm == .lop { l.staa(4) }
        XCTAssertEqual(k.skjerm, .feilpost)
        XCTAssertEqual(k.post, 2)
        XCTAssertEqual(l.verden.varsler, [.start, .feil])
        l.staa(9)
        XCTAssertEqual(k.skjerm, .lop)
        XCTAssertEqual(k.tatte, 0)
        l.gaa(til: 1)
        XCTAssertEqual(k.tatte, 1)
    }

    func testKlokkaSierFraEnGangNarGpsenErBorte() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        l.staa(20)
        l.staa(40, gps: false)
        XCTAssertTrue(k.gpsBorte)
        XCTAssertEqual(l.verden.varsler, [.start, .borte])
        l.staa(2)
        XCTAssertFalse(k.gpsBorte)
        XCTAssertFalse(l.verden.braak) // stille når den er tilbake
        l.feil = 60 // en måling som er for dårlig, hjelper ikke
        l.staa(30)
        XCTAssertTrue(k.gpsBorte)
        XCTAssertEqual(l.verden.varsler, [.start, .borte]) // høyst én gang i minuttet
        l.feil = 5
        l.staa(40)
        XCTAssertFalse(k.gpsBorte)
        l.feil = 60
        l.staa(30)
        XCTAssertEqual(l.verden.varsler, [.start, .borte, .borte])
        l.feil = -1 // slik klokka sier at den ikke vet
        l.staa(3)
        XCTAssertNil(k.fersk)
    }

    func testJegErVedPostenOgHoppOver() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        XCTAssertEqual(k.valgene, [.seKart, .tilbake, .ved, .her, .hopp, .avslutt])
        k.aapneValg()
        k.velg(.ved)
        XCTAssertEqual(k.sporsmaal?.tittel, "Er du ved 1\u{A0}(31)?")
        XCTAssertTrue(k.sporsmaal?.tekst.hasPrefix("Klokka tror du er et annet sted.") ?? false)
        k.nei()
        XCTAssertEqual(k.skjerm, .lop)
        XCTAssertEqual(k.tatte, 0)
        k.aapneValg()
        k.velg(.ved)
        k.ja()
        XCTAssertEqual(k.skjerm, .tatt)
        XCTAssertEqual(k.rader[0].tid.suffix(2), " *")
        l.staa(6)
        k.aapneValg()
        k.velg(.hopp)
        k.ja()
        XCTAssertEqual(k.lop?.neste, 3)
        XCTAssertEqual(k.rader[1].tid, "hoppet over")
        XCTAssertEqual(k.tatte, 1)
        k.aapneValg()
        l.staa(31)
        XCTAssertEqual(k.skjerm, .lop) // ingen løper videre uten kart
        XCTAssertEqual(k.merknader, ["* med knappen"])
    }

    func testPostplukk() async throws {
        let q = try okk().json
        let l = try await Proveloper(try endret(q) { $0["rekke"] = 0; $0["km"] = nil }), k = l.klokke
        _ = await ventTil { !k.henterKart }
        l.start()
        XCTAssertEqual(k.visninger, [.hele, .tall, .tider, .snitt, .imaal, .siste, .lengde])
        XCTAssertNil(k.tider?.meterIgjen)
        XCTAssertEqual(k.nesteTekst, "0 av 9")
        l.gaa((l.p.steder[1].x, l.p.steder[1].y))
        l.staa(8)
        XCTAssertEqual(k.tatte, 1)
        k.aapneValg()
        k.velg(.ved)
        XCTAssertEqual(k.skjerm, .hvilken)
        XCTAssertEqual(k.hvilke.first, 2)
        k.vedPost(9)
        k.ja()
        XCTAssertEqual(k.tatte, 2)
        XCTAssertEqual(k.rader.prefix(2).map { $0.navn }, ["31", "39"]) // i den rekkefølgen de ble tatt
    }

    // ---------- lyd og risting ----------
    func testVarseletGarTilLoperenHarMerketDetEllerErPaVeiVidere() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        let post = l.p.steder[1]
        while k.skjerm != .tatt { l.gaa((l.x + (post.x - l.x) * 0.1, l.y + (post.y - l.y) * 0.1)) }
        XCTAssertTrue(k.varsler && l.verden.braak && l.verden.kraftig)
        l.staa(3)
        XCTAssertFalse(k.varsler) // under tre sekunder
        l.staa(2)
        XCTAssertTrue(k.varsler) // står løperen fortsatt der, kommer det én gang til
        XCTAssertEqual(l.verden.gjentatt, [.post])
        l.staa(1)
        XCTAssertEqual(k.skjerm, .lop)
        k.stille() // et trykk
        XCTAssertFalse(k.varsler || l.verden.braak)
        l.staa(1)
        l.gaa(til: 2)
        l.gaa((l.x + 40, l.y)) // videre til neste
        XCTAssertFalse(l.verden.braak)
        k.rolig = true
        l.gaa(til: 3)
        XCTAssertFalse(l.verden.kraftig)
        XCTAssertEqual(l.verden.varsler, [.start, .post, .post, .post])
        l.omstart(etter: 1000)
        XCTAssertTrue(l.klokke.rolig) // valget blir husket
    }

    /// Eieren hørte pipene 50 meter etter posten. Nå er varselet ferdig innen 15, uansett fart.
    func testVarseletErFerdigInnenFemtenMeterOgKommerBareEnGangTil() async throws {
        for fart in [3.0, 4, 5, 6] {
            let l = try await Proveloper(), k = l.klokke
            l.start()
            let post = l.p.steder[1]
            while k.skjerm != .tatt { l.gaa((l.x + (post.x - l.x) * 0.1, l.y + (post.y - l.y) * 0.1)) }
            let x = l.x, bit = Varselplan.av(.post, kraftig: true).ms
            // varselet begynner i det løperen snur og løper videre. GPS-en kommer hvert sekund, og klokka spør før hver bit
            var biter = 1, gaatt = 0.0, sist = 0
            while biter < 3 {
                for ms in stride(from: biter * bit - bit + 100, through: biter * bit, by: 100) {
                    l.verden.naa += 100
                    gaatt = fart * Double(ms) / 1000
                    if ms / 1000 > sist {
                        sist = ms / 1000
                        let q = grader(l.g, x + gaatt, l.y)
                        k.maaling(lon: q.lon, lat: q.lat, feil: 8, tid: l.verden.naa)
                    }
                }
                if !l.verden.fortsett() { break }
                biter += 1
            }
            XCTAssertLessThanOrEqual(fart * Double(biter * bit) / 1000, 16.5, "\(fart) m/s: \(biter) biter")
            l.x = x + gaatt
            for _ in 0..<12 { l.x += fart; l.sekund() }
            XCTAssertEqual(l.verden.gjentatt, [], "\(fart) m/s")
        }
        let l = try await Proveloper()
        l.start()
        l.gaa(til: 1)
        l.staa(60)
        XCTAssertEqual(l.verden.gjentatt, [.post]) // aldri tredje gang
    }

    func testHeleVeienTilbakePaaKartet() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        l.gaa(til: 1)
        l.gaa((l.x + 200, l.y - 150))
        l.gaa((l.x + 100, l.y + 40))
        k.visHeleVeien(true)
        XCTAssertFalse(k.heleVeien) // bare på veien tilbake
        k.tilbake()
        k.folgTilbake(k.tilbakevalg.first { $0.maal == .start }!)
        XCTAssertNotNil(k.pil)
        k.visHeleVeien(true)
        let u = try XCTUnwrap(k.utsnitt)
        XCTAssertNil(k.pil) // løperen er en prikk
        XCTAssertEqual(u.vinkel, 0)
        for q in k.vei!.linje {
            let s = u.punkt(q)
            XCTAssertTrue(s.x > 0 && s.x < k.bredde && s.y > k.hoyde * 0.1 && s.y < k.hoyde * 0.9, "\(s)")
        }
        XCTAssertGreaterThan(k.gaatt.count, 20)
        XCTAssertLessThan(k.gaatt.count, k.spor.count / 2)
        k.visHeleVeien(false)
        XCTAssertNotNil(k.pil)
    }

    func testVarsleneErKraftigeOgForskjellige() {
        var hort: [String] = []
        for v in Varsel.allCases {
            let q = Varselplan.av(v, kraftig: true), rolig = Varselplan.av(v, kraftig: false)
            XCTAssertLessThanOrEqual(q.varer, v == .post ? 3000 : 5000, v.rawValue)
            XCTAssertEqual(rolig.runder, 1)
            XCTAssertLessThanOrEqual(q.toner.reduce(0) { $0 + $1.ms }, q.ms, v.rawValue)
            XCTAssertTrue(zip(q.rist, q.rist.dropFirst()).allSatisfy { $1.ms - $0.ms >= 400 }) // tettere kommer de oppå hverandre, og da blir de borte
            let w = q.wav()
            XCTAssertEqual(w.count, 44 + 2 * (q.toner.map { $0.ms } + [q.ms - q.toner.reduce(0) { $0 + $1.ms }]).reduce(0) { $0 + Int(Double($1) * 44.1) }, v.rawValue)
            var topp = 0
            for i in stride(from: 44, to: w.count, by: 2) { topp = max(topp, abs(Int(Int16(bitPattern: UInt16(w[i]) | UInt16(w[i + 1]) << 8)))) }
            XCTAssertGreaterThan(topp, 32_000)
            hort.append("\(q.toner)")
        }
        XCTAssertEqual(Set(hort).count, Varsel.allCases.count)
    }

    // ---------- sidene med tider ----------
    func testTideneUnderveis() async throws {
        let l = try await Proveloper(), k = l.klokke, p = l.p
        func luft(_ a: Int, _ b: Int) -> Double { return hypot(p.steder[b].x - p.steder[a].x, p.steder[b].y - p.steder[a].y) }
        l.start()
        var t = try XCTUnwrap(k.tider)
        XCTAssertNil(t.perKm)
        XCTAssertNil(t.naaPerKm)
        XCTAssertNil(t.perPost)
        XCTAssertNil(t.maal)
        XCTAssertEqual(Tider.tekst(t.perKm), "–")
        XCTAssertEqual(t.posterIgjen, 9)
        XCTAssertEqual(try XCTUnwrap(t.meterIgjen), (1..<p.steder.count).reduce(0) { $0 + luft($1 - 1, $1) }, accuracy: 0.1)
        l.gaa((l.x - 200, l.y)) // 3 meter i sekundet er 5:33 per kilometer
        t = try XCTUnwrap(k.tider)
        XCTAssertEqual(t.lengde, 200, accuracy: 12)
        XCTAssertEqual(Double(try XCTUnwrap(t.perKm)), 333_000, accuracy: 25_000)
        XCTAssertEqual(Double(try XCTUnwrap(t.naaPerKm)), 333_000, accuracy: 40_000)
        l.staa(60) // å stå stille gir ingen meter
        t = try XCTUnwrap(k.tider)
        XCTAssertEqual(t.lengde, 200, accuracy: 12)
        XCTAssertNil(t.naaPerKm)
        l.gaa(til: 1)
        XCTAssertNil(k.tider?.maal) // én post er for lite
        l.gaa(til: 2)
        t = try XCTUnwrap(k.tider)
        let start = try XCTUnwrap(k.lop?.tilstand.start), ved2 = try XCTUnwrap(k.lop?.tilstand.tatt[2]?.tid)
        XCTAssertEqual(t.perPost, (ved2 - start) / 2)
        XCTAssertEqual(t.siste.map { $0.navn }, ["2", "1"])
        XCTAssertEqual(t.posterIgjen, 7)
        XCTAssertLessThan(t.strekket, 10_000)
        let gjort = luft(0, 1) + luft(1, 2), rest = try XCTUnwrap(t.meterIgjen)
        XCTAssertEqual(rest, (3..<p.steder.count).reduce(0) { $0 + luft($1 - 1, $1) }, accuracy: 0.1)
        XCTAssertEqual(Double(try XCTUnwrap(t.maal)), Double(ved2 - start) * (1 + rest / gjort), accuracy: 2000)
        let foer = try XCTUnwrap(t.maal)
        l.staa(900) // står hun lenge, kommer hun senere i mål
        XCTAssertGreaterThan(try XCTUnwrap(k.tider?.maal), foer)
        l.omstart(etter: 5000)
        XCTAssertEqual(try XCTUnwrap(l.klokke.tider).lengde, k.tider!.lengde, accuracy: 0.001) // også etter at appen har stoppet
        XCTAssertEqual(try XCTUnwrap(l.klokke.tider).strekketPerKm == nil, k.tider!.strekketPerKm == nil)
    }

    /// De samme eksemplene som på Garmin.
    func testTideneErLikePaAlleKlokkene() throws {
        struct Eks: Decodable {
            let navn: String, rekke: Int, p: [Sted], tatt: [[Int64]], hoppet: [[Int64]]?, kl: [[Int]]?, naa: Int64, svar: [String: Double]
        }
        let alle = try ["tider", "tider-knekk"].flatMap { try JSONDecoder().decode([Eks].self, from: felles("tider/\($0).json")) }
        XCTAssertGreaterThanOrEqual(alle.count, 11)
        for e in alle {
            var s = Tilstand()
            s.start = 0
            for t in e.tatt { s.tatt[Int(t[0])] = Tatt(tid: t[1], hvordan: .gps, m: nil, feil: nil) }
            for t in e.hoppet ?? [] { s.tatt[Int(t[0])] = Tatt(tid: t[1], hvordan: .hoppet, m: nil, feil: nil) }
            let t = Tider(e.p, e.rekke == 1, Dictionary(uniqueKeysWithValues: (e.kl ?? []).map { ($0[0], Double($0[1])) }), s, Lengde(), [], e.naa)
            let svar: [String: Double] = ["strekktid": Double(t.strekket), "perPost": Double(t.perPost ?? -1), "igjen": Double(t.posterIgjen), "luftIgjen": t.meterIgjen ?? -1, "antatt": Double(t.maal ?? -1), "forsinket": Double(t.forsinket)]
            for (navn, v) in e.svar { XCTAssertEqual(try XCTUnwrap(svar[navn]), v, accuracy: 1, "\(e.navn): \(navn)") }
        }
    }

    func testLoperenVelgerHvilkeSiderSomErMed() async throws {
        let l = try await Proveloper(), k = l.klokke
        XCTAssertEqual(k.visninger, [.strekket, .posten, .hele, .tall, .tider, .snitt, .imaal, .siste, .lengde])
        k.sider()
        XCTAssertEqual(k.skjerm, .sider)
        k.setMed(.snitt, false)
        k.setMed(.hele, false)
        k.setMed(.strekket, false) // kartet er alltid med
        k.lukk()
        XCTAssertEqual(k.skjerm, .klar)
        l.start()
        k.bla(til: .snitt)
        XCTAssertEqual(k.visning, .strekket)
        k.bla(til: .tider)
        XCTAssertNil(k.utsnitt)
        l.omstart(etter: 1000)
        XCTAssertEqual(l.klokke.visning, .tider)
        XCTAssertEqual(l.klokke.visninger, [.strekket, .posten, .tall, .tider, .imaal, .siste, .lengde])
        l.klokke.setMed(.snitt, true)
        XCTAssertTrue(l.klokke.erMed(.snitt))
        XCTAssertNil(l.klokke.pulsNaa) // pulsen er av til løperen ber om den
        XCTAssertFalse(l.verden.spurtePuls)
        l.klokke.puls = true
        let ok = await ventTil { l.verden.spurtePuls }
        XCTAssertTrue(ok)
        XCTAssertEqual(l.klokke.pulsNaa, 151)
    }

    func testTallSkrivesKort() {
        XCTAssertEqual(Tider.langt(43), "40\u{A0}m")
        XCTAssertEqual(Tider.langt(1249), "1,2\u{A0}km")
        XCTAssertEqual(Tider.langt(996), "1,0\u{A0}km")
        XCTAssertEqual(Tider.omtrent(29 * 60_000 + 40_000), "30\u{A0}min")
        XCTAssertEqual(Tider.omtrent(75 * 60_000), "1\u{A0}t 15\u{A0}min")
    }

    // ---------- når løperen lurer på hvor hun er ----------
    func testSeKartetKanZoomesOgFlyttes() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        let foer = try XCTUnwrap(k.utsnitt)
        k.zoom(til: 3)
        k.flytt(50, 0)
        XCTAssertEqual(k.utsnitt, foer) // ikke mens løperen løper
        k.aapneValg()
        k.velg(.seKart)
        XCTAssertEqual(k.skjerm, .kart)
        XCTAssertEqual(k.utsnitt, foer) // begynner der løperen var
        k.zoom(til: 3)
        XCTAssertEqual(k.utsnitt?.skala, 3)
        k.flytt(50, 30)
        XCTAssertNotEqual(k.utsnitt?.x, foer.x)
        l.staa(60)
        XCTAssertEqual(k.skjerm, .kart) // blir til løperen er ferdig
        l.gaa(til: 1)
        XCTAssertEqual(k.tatte, 1) // posten blir tatt likevel
        XCTAssertNotEqual(k.skjerm, .kart)
        XCTAssertEqual(k.merknader, []) // kartet viser ikke hvor hun er, så det er ikke hjelp
    }

    func testDenSomLagerLoypaKanSperreKartetMenAldriVeienTilbake() async throws {
        let q = try okk()
        let l = try await Proveloper(try endret(q.json) { $0["se"] = 0 }), k = l.klokke
        _ = await ventTil { !k.henterKart }
        l.start()
        XCTAssertEqual(k.valgene, [.tilbake, .ved, .her, .hopp, .avslutt])
        XCTAssertEqual(k.slaattAv, "«Se på kartet» er slått av i denne løypa. «Vis veien tilbake» virker alltid.")
        k.aapneValg()
        k.velg(.seKart)
        XCTAssertEqual(k.skjerm, .valg)
        k.velg(.her)
        k.ja()
        XCTAssertEqual(k.skjerm, .her)
        let v = k.utsnitt
        XCTAssertNotNil(v)
        k.zoom(til: 4)
        k.flytt(90, 90)
        XCTAssertEqual(k.utsnitt, v)
        XCTAssertEqual(k.merknader, ["Du så hvor du var"])
        l.staa(16)
        XCTAssertEqual(k.skjerm, .lop)
        l.gaa((l.x + 100, l.y))
        k.aapneValg()
        k.velg(.tilbake)
        XCTAssertEqual(k.skjerm, .hvorTil)
        XCTAssertTrue(k.tilbakevalg.contains { $0.maal == .start })
    }

    func testVeienTilbakeTilSistePost() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        k.aapneValg()
        k.velg(.tilbake)
        XCTAssertEqual(k.skjerm, .hvorTil) // ikke gått noe ennå
        XCTAssertTrue(k.tilbakevalg.isEmpty)
        k.lukk()
        l.gaa(til: 1)
        let post = (l.x, l.y)
        l.staa(4)
        l.gaa((post.0 - 60, post.1 - 200))
        l.gaa((l.x - 150, l.y))
        k.aapneValg()
        k.velg(.tilbake)
        XCTAssertEqual(k.skjerm, .hvorTil)
        XCTAssertEqual(k.tilbakevalg.last?.maal, .start) // det korteste først
        let til = try XCTUnwrap(k.tilbakevalg.first { $0.maal == .post(1) })
        XCTAssertEqual(til.meter, 359, accuracy: 30)
        k.folgTilbake(til)
        XCTAssertEqual(k.veinavn, "post 1\u{A0}(31)")
        let spor = k.spor.map { $0.punkt }
        XCTAssertTrue(try XCTUnwrap(k.vei).linje.allSatisfy { spor.contains($0) })
        l.gaa((post.0 - 60, post.1 - 200))
        XCTAssertEqual(k.skjerm, .tilbake)
        XCTAssertNotNil(k.pil)
        XCTAssertLessThan(try XCTUnwrap(k.vei).igjen, 235)
        l.gaa(post)
        XCTAssertEqual(k.skjerm, .framme)
        XCTAssertNil(k.vei)
        l.staa(11)
        XCTAssertEqual(k.skjerm, .lop)
        XCTAssertEqual(k.lop?.neste, 2)
        XCTAssertEqual(k.merknader, ["Du fikk vist veien"])
        XCTAssertEqual(l.verden.varsler.last, .framme)
    }

    func testPilaPekerDitLoperenSkal() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        l.gaa((l.x + 200, l.y)) // rett øst
        k.aapneValg()
        k.velg(.tilbake)
        if k.skjerm == .hvorTil { k.folgTilbake(k.tilbakevalg.last!) }
        XCTAssertEqual(k.veiTil, .start)
        XCTAssertEqual(abs(try XCTUnwrap(k.pil)), .pi, accuracy: 0.05) // hun gikk østover, så veien er rett bak henne
        k.kompass = -.pi / 2 // nå ser hun mot vest
        XCTAssertEqual(try XCTUnwrap(k.pil), 0, accuracy: 0.05)
        k.kompass = 0
        XCTAssertEqual(try XCTUnwrap(k.pil), -.pi / 2, accuracy: 0.05) // hun ser mot nord, og veien er til venstre
        l.staa(20, gps: false)
        XCTAssertNil(k.pil) // uten GPS vet ikke klokka hvor hun er
    }

    func testVeienTilbakeEtterAtLopetErAvsluttet() async throws {
        let l = try await Proveloper(), k = l.klokke
        l.start()
        let start = (l.x, l.y)
        l.gaa((l.x + 5, l.y + 150))
        k.aapneValg()
        k.velg(.avslutt)
        l.verden.naa += 800
        k.ja()
        XCTAssertFalse(l.verden.gpsPaa)
        let slutt = k.tid
        k.tilbake()
        if k.skjerm == .hvorTil { k.folgTilbake(k.tilbakevalg.last!) }
        XCTAssertEqual(k.skjerm, .tilbake)
        XCTAssertTrue(l.verden.gpsPaa)
        l.gaa(start)
        XCTAssertEqual(k.skjerm, .framme)
        k.lukk()
        XCTAssertEqual(k.skjerm, .resultat)
        XCTAssertEqual(k.tid, slutt) // tiden sto stille
        k.ferdigLest()
        k.lagreTuren()
        let ok = await ventTil { k.skjerm == .lagret }
        XCTAssertTrue(ok)
        let t = l.verden.turer[0]
        XCTAssertTrue(t.spor.allSatisfy { $0.punkt.tid <= t.slutt }) // hjemveien er ikke en del av løpet
    }

    // ---------- når appen stopper ----------
    func testLopetOgSporetGarVidereNarAppenHarStoppet() async throws {
        let l = try await Proveloper()
        l.start()
        l.gaa(til: 1)
        l.staa(6)
        l.gaa((l.x, l.y - 100))
        let spor = l.klokke.spor, tid = l.klokke.tid
        l.klokke.bla(til: .hele)
        l.omstart(etter: 60_000)
        let k = l.klokke
        XCTAssertEqual(k.skjerm, .videre)
        XCTAssertEqual(l.verden.okter, ["start", "videre"])
        XCTAssertEqual(k.tid, tid + 60_000)
        XCTAssertEqual(k.tatte, 1)
        XCTAssertEqual(k.visning, .hele)
        XCTAssertFalse(k.manglerKart)
        XCTAssertEqual(k.spor, spor)
        l.staa(6)
        XCTAssertEqual(k.skjerm, .lop)
        XCTAssertTrue(try XCTUnwrap(k.spor.first { $0.punkt.tid > spor.last!.punkt.tid }).punkt.hull) // veien mellom er ukjent
        k.aapneValg()
        k.velg(.tilbake)
        XCTAssertTrue(k.tilbakevalg.contains { $0.maal == .post(1) })
        k.lukk()
        l.gaa(til: 2)
        XCTAssertEqual(k.tatte, 2)
    }

    func testEtGlemtLopBlirEtResultat() async throws {
        let l = try await Proveloper()
        l.start()
        l.gaa(til: 1)
        l.omstart(etter: 7 * 3_600_000)
        XCTAssertEqual(l.klokke.skjerm, .resultat)
        XCTAssertLessThan(l.klokke.tid, 600_000)
        l.omstart(etter: 1000)
        XCTAssertEqual(l.klokke.skjerm, .resultat) // til løperen har valgt
        XCTAssertEqual(l.klokke.tatte, 1)
    }

    func testKlokkaSporrForstBareNarDenMa() async throws {
        let l = try await Proveloper(), k = l.klokke
        k.lukk()
        l.verden.maaSpoerre = true
        k.apne(k.loyper[0].id)
        k.lest()
        XCTAssertEqual(k.skjerm, .lov)
        k.spoer()
        let ok = await ventTil { k.skjerm == .klar }
        XCTAssertTrue(ok)
        k.lukk()
        k.omKartet()
        XCTAssertFalse(l.verden.gpsPaa)
        k.lest()
        XCTAssertEqual(k.skjerm, .meny)
    }

    func testTidenSkrivesSomPaTelefonen() {
        XCTAssertEqual(Klokke.klokke(247_900), "4:07")
        XCTAssertEqual(Klokke.klokke(3_753_000), "1:02:33")
        XCTAssertEqual(Klokke.klokke(-5), "0:00")
        XCTAssertEqual(Klokke.poster(1), "1\u{A0}post")
        XCTAssertEqual(Klokke.poster(9), "9\u{A0}poster")
    }
}

#if DEBUG
import CoreLocation
import Foundation
import KlokkeKjerne
import OkartRegler

/// Bare i prøveutgaven: en egen O-kart-tjener, og skjermer som kan vises uten å løpe. Ingenting av dette er med i den ekte appen.
///   -tjener http://127.0.0.1:9141   hvor løypa hentes
///   -nullstill                       som om appen nettopp er lagt inn
///   -helse aldri|sen|feil|henger|dobbelt    slik svarer Helse de første gangene turen lagres
///   -tell                            teller turene i Trening
///   -langt ja                        den første turen som lagres, får et spor på 8000 steder, som et løp på 22 km
///   -vis <skjerm> -okk <fil>         viser én skjerm med en oppdiktet løper, og står stille der
@MainActor
final class Prove {
    var framover: Int64 = 0
    var stille = false
    private(set) var hva = "" // skjermen som skal vises etter lagringen
    private var fil: URL?
    private let valg = UserDefaults.standard

    var tjener: String? { return valg.string(forKey: "tjener") }

    func forStart(_ mappe: URL) {
        if CommandLine.arguments.contains("-nullstill") {
            for f in (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
        }
        fil = mappe.deletingLastPathComponent().appendingPathComponent("prove.txt")
        si("appen starter")
    }

    /// Skriver til en fil prøvene kan lese.
    func si(_ tekst: String) {
        guard let fil else { return }
        let d = Data("\(Int(Date().timeIntervalSince1970)) \(tekst)\n".utf8)
        if let f = try? FileHandle(forWritingTo: fil) {
            _ = try? f.seekToEnd()
            try? f.write(contentsOf: d)
            try? f.close()
        } else {
            try? d.write(to: fil)
        }
    }

    /// Så lenge brukte hver tegning av kartet, i millisekunder.
    nonisolated(unsafe) static var tegnet: [Double] = []

    private let langt = UserDefaults.standard.string(forKey: "langt") != nil
    private var forlenget = "" // turen som får det lange sporet. Et nytt forsøk på den får det også
    func medLangtSpor(_ t: Tur) -> Tur {
        guard langt, forlenget.isEmpty || forlenget == t.id, let a = t.spor.first else { return t }
        forlenget = t.id
        var spor: [Gaatt] = []
        for i in 0..<8000 {
            let tid: Int64 = t.start + (t.slutt - t.start) * Int64(i) / 8000
            let lat: Double = a.lat + Double(i % 400) * 0.00002
            let lon: Double = a.lon + Double(i / 400) * 0.0004
            spor.append(Gaatt(punkt: Sporpunkt(x: a.punkt.x, y: a.punkt.y, tid: tid), lat: lat, lon: lon, feil: 5))
        }
        return Tur(id: t.id, start: t.start, slutt: t.slutt, poster: t.poster, spor: spor)
    }

    // ---------- når Helse ikke svarer som den skal ----------
    private static var brukt = 0
    /// Den første økten lar seg ikke avslutte, og kallene som kaster den, blir stående.
    nonisolated static var henger: Bool { return UserDefaults.standard.string(forKey: "helse") == "henger" }
    static var hengt = false
    var dobbelt: Bool { return valg.string(forKey: "helse") == "dobbelt" }

    /// Bare første gang etter at appen har startet, og to ganger når den feiler, for klokka prøver selv én gang til. Etterpå svarer Helse som vanlig.
    static func helse<T>(_ ekte: () async throws -> T) async throws -> T {
        let valgt = UserDefaults.standard.string(forKey: "helse") ?? "", hvordan = brukt < (valgt == "feil" ? 2 : 1) ? valgt : ""
        brukt += 1
        switch hvordan {
        case "aldri": try await Task.sleep(for: .seconds(3600))
        case "sen": // turen er lagret, men svaret kommer etter fristen
            let svar = try await ekte()
            try await Task.sleep(for: .seconds(27))
            return svar
        case "feil": throw CocoaError(.featureUnsupported)
        default: break
        }
        return try await ekte()
    }

    // ---------- skjermer uten å løpe ----------
    private var g: [Double] = []
    private var x = 0.0, y = 0.0
    private var k: Klokke!

    func vis(_ m: Motor) -> Bool {
        guard let navn = valg.string(forKey: "vis"), let okk = valg.string(forKey: "okk"), let d = FileManager.default.contents(atPath: okk) else { return false }
        stille = true
        k = m.klokke
        let n = d[4..<8].reduce(0) { $0 * 256 + Int($1) }, json = d.subdata(in: 8..<(8 + n))
        struct G: Decodable { let g: [Double] }
        g = (try? JSONDecoder().decode(G.self, from: json))?.g ?? []
        guard k.provLeggInn(json, d, plukk: navn.hasPrefix("plukk"), laast: navn.hasPrefix("laast"), verst: navn.hasPrefix("verst-strek")) else { return false }
        let p = k.pakke!
        x = p.steder[0].x
        y = p.steder[0].y
        func til(_ i: Int) { gaa(p.steder[i].x, p.steder[i].y); staa(5) }
        func valgt(_ v: Valg) { k.aapneValg(); k.velg(v) }
        func ja() { framover += 1000; k.ja() }
        if navn.hasSuffix("sedeg") { return true }
        k.lest()
        if navn == "klar-uten" { return true }
        staa(3)
        if navn == "klar" { return true }
        if navn == "varsling" { k.varsling(); return true }
        if navn == "sider" { k.sider(); return true }
        k.begynn()
        switch navn {
        case "knekk-1", "poeng-hele": staa(4) // eksemplene i felles/pakke/eksempler
        case "knekk-3": til(1); til(2); staa(4)
        case "knekk-3-stille": // varselet går til bildet er tatt
            til(1); til(2); staa(4)
            let klokke = k!
            Task { @MainActor in
                for _ in 0..<300 {
                    if !klokke.varsler { klokke.proevVarsel() }
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        case "knekk-3-kart": til(1); til(2); staa(4); valgt(.seKart); k.zoom(til: 0.8)
        case "knekk-3-posten": til(1); til(2); staa(4); k.bla(til: .posten)
        case "knekk-hele": staa(4); k.bla(til: .hele)
        case "knekk-tall": staa(4); k.bla(til: .tall)
        case "poeng-hvilken": staa(4); gaa(x + 60, y); valgt(.ved)
        case "verst-plukk", "verst-strek": // 60 poster, og så mange knekker som en løype kan ha. Kartet dras rundt, som med en finger
            staa(4); valgt(.seKart)
            maal(navn) { i in
                let dx: Double = i % 20 < 10 ? 9 : -9, dy: Double = i % 14 < 7 ? 7 : -7
                self.k.flytt(dx, dy)
            }
        case "verst-tilbake", "verst-tilbake-hele": // 22 km fram og tilbake på kartet
            staa(4)
            for i in 0..<16 { gaa(i % 2 == 0 ? 950 : 2350, 900 + Double(i) * 14); gaa(x, 914 + Double(i) * 14) }
            valgt(.tilbake)
            guard let v = k.tilbakevalg.first(where: { $0.maal == .start }) else { si("FEIL: \(navn) har ingen vei til start"); return true }
            k.folgTilbake(v)
            k.visHeleVeien(navn.hasSuffix("hele"))
            si("\(navn): \(k.spor.count) steder, \(Int(v.meter)) meter")
            let bakover = k.spor.suffix(200).reversed().map { $0.punkt }
            maal(navn) { i in self.x = bakover[i + 1].x; self.y = bakover[i + 1].y; self.sekund(true) }
        case "strekket": til(1); til(2); til(3); staa(4)
        case "posten": til(1); staa(4); k.bla(til: .posten)
        case "hele", "plukk-hele": til(1); til(2); staa(4); k.bla(til: .hele)
        case "tall": til(1); staa(30); k.bla(til: .tall)
        case "tider", "snitt", "imaal", "siste", "lengde":
            for i in 1...5 { til(i); staa(6) }
            gaa(x + 60, y + 50)
            k.puls = navn == "lengde"
            k.bla(til: ["tider": .tider, "snitt": .snitt, "imaal": .imaal, "siste": .siste, "lengde": .lengde][navn]!)
        case "borte": til(1); staa(4); staa(40, gps: false)
        case "valg": til(1); staa(4); k.aapneValg()
        case "laast-valg": til(1); staa(4); k.aapneValg()
        case "tatt": til(1); til(2); staa(4); gaa(p.steder[3].x, p.steder[3].y, stoppVed: .tatt)
        case "feilpost": gaa(p.steder[2].x, p.steder[2].y, stoppVed: .feilpost)
        case "bekreft": valgt(.avslutt)
        case "kart": til(1); til(2); staa(4); valgt(.seKart)
        case "kart-ut": til(1); til(2); staa(4); valgt(.seKart); k.zoom(til: 0.3)
        case "kart-inn": til(1); til(2); staa(4); valgt(.seKart); k.zoom(til: 3.5); k.flytt(-60, 80)
        case "her": til(1); staa(4); gaa(x - 60, y - 90); valgt(.her); ja()
        case "hvortil": til(1); til(2); staa(4); gaa(x + 90, y - 80); gaa(x + 60, y + 10); valgt(.tilbake)
        case "tilbake", "tilbake-hele", "tilbake-feil", "framme", "tilbake-hull":
            til(1); staa(4)
            let post = (x, y)
            gaa(x - 40, y - 130)
            if navn == "tilbake-hull" { staa(30, gps: false); x -= 60; y -= 20; staa(2) }
            gaa(x - 80, y + 30); valgt(.tilbake)
            if k.skjerm == .hvorTil, let v = k.tilbakevalg.first(where: { $0.maal == .post(1) }) { k.folgTilbake(v) }
            if navn == "tilbake-hele" { gaa(post.0 - 40, post.1 - 130); k.visHeleVeien(true) }
            if navn == "tilbake" { gaa(post.0 - 40, post.1 - 130); gaa(post.0 - 36, post.1 - 110) }
            if navn == "tilbake-hull" { gaa(post.0 - 98, post.1 - 150) }
            if navn == "tilbake-feil" { gaa(x - 60, y - 40) }
            if navn == "framme" { gaa(post.0 - 40, post.1 - 130); gaa(post.0, post.1, stoppVed: .framme) }
        case "resultat", "lagre", "lagrer", "lagret", "ikkeLagret", "slett":
            for i in 1..<p.steder.count where i != 4 {
                if i == 5 { valgt(.hopp); ja() }
                til(i); staa(4)
            }
            if navn != "resultat" { k.ferdigLest() }
            if navn == "slett" { k.ikkeLagre() }
            if navn.lowercased().contains("lagre") && navn != "lagre" { hva = navn; k.lagreTuren() }
        default: break
        }
        si("viser \(navn): \(k.skjerm.rawValue)")
        return true
    }

    /// Gjør det samme 100 ganger mens kartet tegnes, og skriver hvor lang tid hver tegning tok.
    private func maal(_ navn: String, _ gjor: @escaping @MainActor (Int) -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            Prove.tegnet = []
            for i in 0..<100 {
                gjor(i)
                try? await Task.sleep(for: .milliseconds(60))
            }
            let t = Prove.tegnet.sorted()
            let midt: Double = t.isEmpty ? 0 : t[t.count / 2], verst: Double = t.last ?? 0
            let vanligMs = Int(midt.rounded(.up)), verstMs = Int(verst.rounded(.up))
            si("TEGNET \(navn): \(t.count) ganger, vanlig \(vanligMs) ms, verst \(verstMs) ms")
        }
    }

    private func sekund(_ gps: Bool) {
        framover += 1000
        if gps {
            let q = grader(x, y)
            k.maaling(lon: q.0, lat: q.1, feil: 5, tid: Int64(Date().timeIntervalSince1970 * 1000) + framover)
        }
        k.tikk()
    }

    private func staa(_ s: Int, gps: Bool = true) { for _ in 0..<s { sekund(gps) } }

    private func gaa(_ tx: Double, _ ty: Double, stoppVed: Skjerm? = nil) {
        while hypot(tx - x, ty - y) > 0.5 {
            let d = hypot(tx - x, ty - y), f = min(1, 3 / d)
            x += (tx - x) * f
            y += (ty - y) * f
            sekund(true)
            if k.skjerm == stoppVed { return }
        }
        if stoppVed != nil { for _ in 0..<10 where k.skjerm != stoppVed { sekund(true) } }
    }

    /// Fra meter i utsnittet til grader: gjett, se hvor mye det bommer, og rett.
    private func grader(_ x: Double, _ y: Double) -> (Double, Double) {
        guard let p = Plass(g) else { return (0, 0) }
        var lon = g[0] / 1e7, lat = g[1] / 1e7
        for _ in 0..<6 {
            let m = p.maaling(lon: lon, lat: lat, feil: 0, tid: 0), o = p.maaling(lon: lon + 1e-5, lat: lat, feil: 0, tid: 0), a = p.maaling(lon: lon, lat: lat + 1e-5, feil: 0, tid: 0)
            let ox = (o.x - m.x) / 1e-5, oy = (o.y - m.y) / 1e-5, ax = (a.x - m.x) / 1e-5, ay = (a.y - m.y) / 1e-5, n = ox * ay - ax * oy
            lon += ((x - m.x) * ay - (y - m.y) * ax) / n
            lat += ((y - m.y) * ox - (x - m.x) * oy) / n
        }
        return (lon, lat)
    }
}
#endif

import Foundation
import OkartRegler

/// Hvorfor løypa ikke kan brukes.
public enum PakkeFeil: Error, Equatable {
    case nyere // laget for en nyere app. Løperen må oppdatere O-kart på klokka
    case ikkeHel // ikke en løype, eller noe mangler. Løperen må sende den på nytt
}

/// Kartet i én størrelse. p er punkter per 100 meter, og l er hvor mange byte hver rute er, rad for rad. 0 betyr at ruten ikke er med.
public struct Bilde: Decodable, Equatable, Sendable {
    public let p: Int
    public let kol: Int
    public let rad: Int
    public let l: [Int]
}

/// Et punkt der streken knekker, i meter i utsnittet.
public struct Knekkpunkt: Punkt, Equatable, Sendable {
    public let x: Double
    public let y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    init(_ p: some Punkt) { self.init(p.x, p.y) }
}

/// Løypa slik telefonen sender den. Feltene er forklart i felles/pakke/format.md.
public struct Pakke: Sendable {
    public let id: String
    public let navn: String
    public let kart: String
    public let km: Double?
    public let loype: Loype
    public let tekst: [String] // beskrivelsen av hvert sted
    public let plass: Plass
    public let bredde: Double // utsnittet, i meter
    public let hoyde: Double
    public let rute: Int // så mange punkter er en kartrute, begge veier
    public let bilder: [Bilde]
    public let lilla: Int // fargen til løypa, 0xRRGGBB
    public let svart: Int // fargen der det ikke er kart
    public let synfart: Bool
    public let pass: String
    public let om: [String]
    public let kanSeKart: Bool // «Se på kartet» er lov. Den som lager løypa, kan slå det av. «Vis veien tilbake» kan ingen slå av
    public let kanSeSeg: Bool // og «Her er jeg»
    /// Punktene mellom postene på strekket fram til sted i, når streken er knekt. Bare til å tegne og å måle med, aldri til å avgjøre om en post er tatt.
    public let knekk: [Int: [Knekkpunkt]]
    let lengder: [Int: Double] // meter på strekk som går gjennom et passeringssted. Ellers gjelder luftlinja
    public let poeng: [Int] // ett tall per sted i postplukk, eller ingen
    private let deler: [(a: Knekkpunkt, z: Knekkpunkt)] // alle strekene i løypa, regnet ut én gang

    public var steder: [Sted] { return loype.steder }
    public var rekke: Bool { return loype.rekke }
    public var antallPoster: Int { return steder.filter { $0.slag == .post }.count }
    public var kreditering: String {
        let t = om.first ?? ""
        return t.hasSuffix(".") ? String(t.dropLast()) : t
    }

    /// Streken fram til sted i, fra stedet før.
    func streken(_ i: Int) -> [Knekkpunkt] {
        return [Knekkpunkt(steder[i - 1])] + (knekk[i] ?? []) + [Knekkpunkt(steder[i])]
    }

    /// Meter fra q til den nærmeste streken i løypa.
    func bort(_ q: some Punkt) -> Double {
        var minst = Double.infinity
        for d in deler { minst = min(minst, fraStreken(q, d.a, d.z)) }
        return minst
    }

    /// Sier før start hvilke strekk som knekker. nil når ingen gjør det.
    public var omKnekk: String? {
        let til = knekk.keys.sorted().map { steder[$0].slag == .maal ? "mål" : "post \($0)" }
        guard let siste = til.last else { return nil }
        return "Streken knekker på vei til \(til.count == 1 ? siste : til.dropLast().joined(separator: ", ") + " og " + siste). Følg streken, ikke rett fram."
    }

    public init(json: Data) throws {
        guard let utgave = try? JSONDecoder().decode(Utgave.self, from: json) else { throw PakkeFeil.ikkeHel }
        if utgave.v > 1 { throw PakkeFeil.nyere }
        guard let r = try? JSONDecoder().decode(Raa.self, from: json),
              let loype = Loype(rekke: r.rekke == 1, steder: r.p.map { $0.sted }, regler: r.r),
              let plass = Plass(r.g),
              r.s.count == 2, r.rute > 0,
              r.b.allSatisfy({ $0.p > 0 && $0.kol > 0 && $0.rad > 0 && $0.l.count == $0.kol * $0.rad && $0.l.allSatisfy { $0 >= 0 } }),
              r.b.isEmpty || r.fe.count == 14,
              let knekk = Pakke.knekk(r), let lengder = Pakke.lengder(r), let poeng = Pakke.poeng(r)
        else { throw PakkeFeil.ikkeHel }
        self.knekk = knekk
        self.lengder = lengder
        self.poeng = poeng
        deler = loype.steder.indices.dropFirst().flatMap { i in
            let s = [Knekkpunkt(loype.steder[i - 1])] + (knekk[i] ?? []) + [Knekkpunkt(loype.steder[i])]
            return zip(s, s.dropFirst()).map { (a: $0, z: $1) }
        }
        id = r.id
        navn = r.navn
        kart = r.kart
        km = r.km
        self.loype = loype
        self.plass = plass
        tekst = r.p.map { $0.tekst }
        bredde = r.s[0] / 10
        hoyde = r.s[1] / 10
        rute = r.rute
        bilder = r.b
        lilla = r.fe.count == 14 ? r.fe[13] : 0xB000A8
        svart = r.fe.count == 14 ? r.fe[1] : 0x1A1819
        synfart = r.synfart == 1
        pass = r.pass
        om = r.om
        kanSeKart = r.se != 0 // bare tallet 0 slår av. Mangler feltet, er pakken laget før det fantes
        kanSeSeg = r.her != 0
    }

    // Henger feltene ikke sammen, brukes ikke løypa. En rett strek der arket har en knekk, kan gå gjennom noe farlig.

    /// Hvert strekk står i linjer som begynner med nummeret på stedet det går til, i stigende rekkefølge. Bare når postene tas i rekkefølge.
    private static func iRekke(_ r: Raa, _ linjer: [[Int]]) -> Bool {
        return linjer.isEmpty || r.rekke == 1 && linjer.allSatisfy { ($0.first ?? 0) >= 1 && $0[0] < r.p.count } && zip(linjer, linjer.dropFirst()).allSatisfy { $0[0] < $1[0] }
    }

    private static func knekk(_ r: Raa) -> [Int: [Knekkpunkt]]? {
        let k = r.k ?? []
        guard iRekke(r, k), k.allSatisfy({ $0.count >= 3 && $0.count % 2 == 1 && $0.count <= 17 }), k.reduce(0, { $0 + $1.count / 2 }) <= 200 else { return nil }
        var ut: [Int: [Knekkpunkt]] = [:]
        for l in k {
            let p = stride(from: 1, to: l.count, by: 2).map { (Double(l[$0]), Double(l[$0 + 1])) }
            guard p.allSatisfy({ $0.0 >= 0 && $0.1 >= 0 && $0.0 <= r.s[0] && $0.1 <= r.s[1] }) else { return nil }
            ut[l[0]] = p.map { Knekkpunkt($0.0 / 10, $0.1 / 10) }
        }
        return ut
    }

    private static func lengder(_ r: Raa) -> [Int: Double]? {
        let kl = r.kl ?? []
        guard iRekke(r, kl), kl.allSatisfy({ $0.count == 2 && $0[1] > 0 }) else { return nil }
        return Dictionary(uniqueKeysWithValues: kl.map { ($0[0], Double($0[1])) })
    }

    private static func poeng(_ r: Raa) -> [Int]? {
        guard let po = r.po else { return [] }
        guard r.rekke != 1, po.count == r.p.count, zip(po, r.p).allSatisfy({ $1.sted.slag == .post ? (1...999).contains($0) : $0 == 0 }) else { return nil }
        return po
    }

    private struct Utgave: Decodable {
        let v: Int
    }

    private struct Linje: Decodable {
        let sted: Sted
        let tekst: String

        init(from decoder: Decoder) throws {
            sted = try Sted(from: decoder)
            var liste = try decoder.unkeyedContainer()
            for _ in 0..<4 { _ = try liste.decode(Double.self) }
            tekst = try liste.decode(String.self)
        }
    }

    private struct Raa: Decodable {
        let id: String
        let navn: String
        let kart: String
        let rekke: Int
        let km: Double?
        let s: [Double]
        let g: [Double]
        let p: [Linje]
        let r: Regler
        let rute: Int
        let b: [Bilde]
        let fe: [Int]
        let synfart: Int
        let pass: String
        let om: [String]
        let se: Int?
        let her: Int?
        let k: [[Int]]?
        let kl: [[Int]]?
        let po: [Int]?
    }
}

/// Filen klokka henter: «OKK1», lengden på løypa, løypa som JSON, og så kartrutene etter hverandre.
public struct Kartfil: Sendable {
    public let data: Data
    private let steder: [[Range<Int>?]] // hvor hver rute ligger i filen, for hvert bilde

    /// Gir nil når filen ikke er hel, eller hører til en annen løype.
    public init?(_ data: Data, _ pakke: Pakke) {
        let d = data.startIndex == 0 ? data : Data(data)
        guard d.count > 8, d.prefix(4).elementsEqual("OKK1".utf8) else { return nil }
        let lengde = d[4..<8].reduce(0) { $0 * 256 + Int64($1) }
        guard lengde <= Int64(d.count - 8) else { return nil }
        var i = 8 + Int(lengde)
        guard let q = try? Pakke(json: d.subdata(in: 8..<i)), q.id == pakke.id, q.bilder == pakke.bilder else { return nil }
        var steder: [[Range<Int>?]] = []
        for b in pakke.bilder {
            var ruter: [Range<Int>?] = []
            for n in b.l {
                guard n <= d.count - i else { return nil }
                ruter.append(n == 0 ? nil : i..<(i + n))
                i += n
            }
            steder.append(ruter)
        }
        self.data = d
        self.steder = steder
    }

    /// Rute i i bilde k, som PNG.
    public func rute(_ k: Int, _ i: Int) -> Data? {
        guard steder.indices.contains(k), steder[k].indices.contains(i), let r = steder[k][i] else { return nil }
        return data.subdata(in: r)
    }
}

#if DEBUG
extension Pakke {
    /// Bare i prøvene: et postplukk gjort om til en løype i rekkefølge, med så mange knekker som formatet tillater.
    static func verst(_ plukk: [String: Any]) -> [String: Any] {
        var d = plukk
        d["po"] = nil
        d["rekke"] = 1
        guard let p = d["p"] as? [[Any]] else { return d }
        func tall(_ v: Any) -> Double { return (v as? NSNumber)?.doubleValue ?? 0 }
        var k: [[Int]] = [], igjen = 200
        for i in 1..<p.count where igjen > 0 {
            let n = min(4, igjen), ax = tall(p[i - 1][2]), ay = tall(p[i - 1][3]), zx = tall(p[i][2]), zy = tall(p[i][3])
            var linje = [i]
            for j in 1...n {
                let t = Double(j) / Double(n + 1), ut: Double = j % 2 == 0 ? 90 : -90
                linje.append(Int(ax + (zx - ax) * t + ut))
                linje.append(Int(ay + (zy - ay) * t - ut))
            }
            k.append(linje)
            igjen -= n
        }
        d["k"] = k
        return d
    }
}
#endif

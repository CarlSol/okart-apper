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

    public var steder: [Sted] { return loype.steder }
    public var rekke: Bool { return loype.rekke }
    public var antallPoster: Int { return steder.filter { $0.slag == .post }.count }
    public var kreditering: String {
        let t = om.first ?? ""
        return t.hasSuffix(".") ? String(t.dropLast()) : t
    }

    public init(json: Data) throws {
        guard let utgave = try? JSONDecoder().decode(Utgave.self, from: json) else { throw PakkeFeil.ikkeHel }
        if utgave.v > 1 { throw PakkeFeil.nyere }
        guard let r = try? JSONDecoder().decode(Raa.self, from: json),
              let loype = Loype(rekke: r.rekke == 1, steder: r.p.map { $0.sted }, regler: r.r),
              let plass = Plass(r.g),
              r.s.count == 2, r.rute > 0,
              r.b.allSatisfy({ $0.p > 0 && $0.kol > 0 && $0.rad > 0 && $0.l.count == $0.kol * $0.rad && $0.l.allSatisfy { $0 >= 0 } }),
              r.b.isEmpty || r.fe.count == 14
        else { throw PakkeFeil.ikkeHel }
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

import Foundation

/// En melding eller en fil med JSON. Rekkefølgen på feltene og sifrene i tallene blir slik de var, så det siden sendte, kommer tilbake helt likt.
enum Json: Equatable {
    struct Felt: Equatable {
        let navn: String
        var verdi: Json
    }

    case null
    case bool(Bool)
    case tall(String) // sifrene slik de sto
    case tekst(String)
    case liste([Json])
    case objekt([Felt])

    static func nr(_ v: Int64) -> Json { .tall(String(v)) }
    static func nr(_ v: Int) -> Json { .tall(String(v)) }
    static func nr(_ v: Double) -> Json { v.isFinite ? .tall(String(v)) : .null }

    subscript(_ navn: String) -> Json? {
        guard case .objekt(let felt) = self else { return nil }
        return felt.last { $0.navn == navn }?.verdi
    }

    // ---------- å lese felter ----------
    /// Feltet, eller nil når det mangler eller er null.
    func valgfri(_ navn: String) -> Json? {
        guard let v = self[navn], v != .null else { return nil }
        return v
    }

    func hent(_ navn: String) throws -> Json {
        guard let v = valgfri(navn) else { throw UgyldigJson() }
        return v
    }

    func hentTekst(_ navn: String) throws -> String {
        guard case .tekst(let t) = try hent(navn) else { throw UgyldigJson() }
        return t
    }

    func hentHeltall(_ navn: String) throws -> Int64 {
        guard let v = try hent(navn).somHeltall else { throw UgyldigJson() }
        return v
    }

    func hentPlass(_ navn: String) throws -> Int {
        guard let v = Int(exactly: try hentHeltall(navn)) else { throw UgyldigJson() }
        return v
    }

    /// Som over, men nil når feltet mangler eller er null.
    func valgfriTekst(_ navn: String) throws -> String? { try valgfri(navn).map { _ in try hentTekst(navn) } }
    func valgfrittHeltall(_ navn: String) throws -> Int64? { try valgfri(navn).map { _ in try hentHeltall(navn) } }

    /// 12 og 12.0 er det samme hele tallet.
    var somHeltall: Int64? {
        guard case .tall(let t) = self else { return nil }
        return Int64(t) ?? Double(t).flatMap { Int64(exactly: $0) }
    }

    var somDesimal: Double? {
        guard case .tall(let t) = self else { return nil }
        return Double(t)
    }

    var somListe: [Json]? {
        guard case .liste(let l) = self else { return nil }
        return l
    }

    // ---------- til tekst ----------
    var utskrift: String {
        var ut = ""
        skriv(&ut)
        return ut
    }

    private func skriv(_ ut: inout String) {
        switch self {
        case .null: ut += "null"
        case .bool(let b): ut += b ? "true" : "false"
        case .tall(let t): ut += t
        case .tekst(let t): Json.skriv(t, &ut)
        case .liste(let l):
            ut += "["
            for (nr, v) in l.enumerated() {
                if nr > 0 { ut += "," }
                v.skriv(&ut)
            }
            ut += "]"
        case .objekt(let felt):
            ut += "{"
            for (nr, f) in felt.enumerated() {
                if nr > 0 { ut += "," }
                Json.skriv(f.navn, &ut)
                ut += ":"
                f.verdi.skriv(&ut)
            }
            ut += "}"
        }
    }

    private static func skriv(_ t: String, _ ut: inout String) {
        ut += "\""
        for s in t.unicodeScalars {
            switch s {
            case "\"": ut += "\\\""
            case "\\": ut += "\\\\"
            case _ where s.value < 0x20 || s.value == 0x2028 || s.value == 0x2029: // de to siste er linjeskift i JavaScript
                let hex = String(s.value, radix: 16)
                ut += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: ut.unicodeScalars.append(s)
            }
        }
        ut += "\""
    }

    // ---------- fra tekst ----------
    /// nil når teksten ikke er riktig JSON.
    init?(_ tekst: String) {
        var leser = Leser(b: Array(tekst.utf8))
        guard let v = try? leser.hele() else { return nil }
        self = v
    }
}

struct UgyldigJson: Error {}

/// Leser JSON slik standarden sier, og ikke noe mer. Meldingene kommer fra en nettside, så alt som er rart, blir et nei.
private struct Leser {
    let b: [UInt8]
    var i = 0
    static let DYPEST = 100

    mutating func hele() throws -> Json {
        let v = try verdi(0)
        mellomrom()
        guard i == b.count else { throw UgyldigJson() }
        return v
    }

    private mutating func mellomrom() {
        while i < b.count, [0x20, 0x0a, 0x0d, 0x09].contains(b[i]) { i += 1 }
    }

    private mutating func ta(_ tegn: Unicode.Scalar) -> Bool {
        guard i < b.count, b[i] == UInt8(ascii: tegn) else { return false }
        i += 1
        return true
    }

    private mutating func ord(_ o: String, _ v: Json) throws -> Json {
        let bytes = Array(o.utf8)
        guard i + bytes.count <= b.count, Array(b[i..<i + bytes.count]) == bytes else { throw UgyldigJson() }
        i += bytes.count
        return v
    }

    private mutating func verdi(_ dypt: Int) throws -> Json {
        mellomrom()
        guard i < b.count, dypt < Leser.DYPEST else { throw UgyldigJson() }
        switch b[i] {
        case UInt8(ascii: "{"): return try objekt(dypt)
        case UInt8(ascii: "["): return try liste(dypt)
        case UInt8(ascii: "\""): return .tekst(try tekst())
        case UInt8(ascii: "t"): return try ord("true", .bool(true))
        case UInt8(ascii: "f"): return try ord("false", .bool(false))
        case UInt8(ascii: "n"): return try ord("null", .null)
        default: return try tall()
        }
    }

    private mutating func objekt(_ dypt: Int) throws -> Json {
        i += 1
        var ut: [Json.Felt] = []
        mellomrom()
        if ta("}") { return .objekt(ut) }
        repeat {
            mellomrom()
            guard i < b.count, b[i] == UInt8(ascii: "\"") else { throw UgyldigJson() }
            let navn = try tekst()
            mellomrom()
            guard ta(":") else { throw UgyldigJson() }
            ut.append(Json.Felt(navn: navn, verdi: try verdi(dypt + 1)))
            mellomrom()
        } while ta(",")
        guard ta("}") else { throw UgyldigJson() }
        return .objekt(ut)
    }

    private mutating func liste(_ dypt: Int) throws -> Json {
        i += 1
        var ut: [Json] = []
        mellomrom()
        if ta("]") { return .liste(ut) }
        repeat {
            ut.append(try verdi(dypt + 1))
            mellomrom()
        } while ta(",")
        guard ta("]") else { throw UgyldigJson() }
        return .liste(ut)
    }

    private mutating func sifre() throws {
        let fra = i
        while i < b.count, (0x30...0x39).contains(b[i]) { i += 1 }
        if i == fra { throw UgyldigJson() }
    }

    private mutating func tall() throws -> Json {
        let fra = i
        _ = ta("-")
        if !ta("0") { try sifre() } // et tall begynner ikke med null uten at det er alene foran kommaet
        if ta(".") { try sifre() }
        if ta("e") || ta("E") {
            if !ta("+") { _ = ta("-") }
            try sifre()
        }
        return .tall(String(decoding: b[fra..<i], as: UTF8.self))
    }

    private mutating func tekst() throws -> String {
        i += 1
        var ut: [UInt8] = []
        while i < b.count {
            let c = b[i]
            i += 1
            if c == UInt8(ascii: "\"") { return String(decoding: ut, as: UTF8.self) }
            if c < 0x20 { throw UgyldigJson() }
            if c != UInt8(ascii: "\\") {
                ut.append(c)
                continue
            }
            guard i < b.count else { throw UgyldigJson() }
            let e = b[i]
            i += 1
            switch e {
            case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): ut.append(e)
            case UInt8(ascii: "b"): ut.append(0x08)
            case UInt8(ascii: "f"): ut.append(0x0c)
            case UInt8(ascii: "n"): ut.append(0x0a)
            case UInt8(ascii: "r"): ut.append(0x0d)
            case UInt8(ascii: "t"): ut.append(0x09)
            case UInt8(ascii: "u"): ut += Array(String(Character(try tegn())).utf8)
            default: throw UgyldigJson()
            }
        }
        throw UgyldigJson()
    }

    private mutating func fire() throws -> UInt32 {
        guard i + 4 <= b.count, b[i..<i + 4].allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x46).contains($0) || (0x61...0x66).contains($0) }),
              let v = UInt32(String(decoding: b[i..<i + 4], as: UTF8.self), radix: 16) else { throw UgyldigJson() }
        i += 4
        return v
    }

    /// Tegnet etter \u. Emojier er delt i to. En halv blir et spørsmålstegn i en rute, slik nettlesere gjør det.
    private mutating func tegn() throws -> Unicode.Scalar {
        let a = try fire()
        if (0xd800..<0xdc00).contains(a), i + 1 < b.count, b[i] == UInt8(ascii: "\\"), b[i + 1] == UInt8(ascii: "u") {
            let foer = i
            i += 2
            let c = try fire()
            if (0xdc00..<0xe000).contains(c) { return Unicode.Scalar(0x10000 + (a - 0xd800) << 10 + (c - 0xdc00)) ?? "\u{fffd}" }
            i = foer
        }
        return Unicode.Scalar(a) ?? "\u{fffd}"
    }
}

import Foundation
@testable import OkartRegler

/// Et trykk på en knapp i et løp fra fasiten: [ms, hva, i]. hva er «knapp» eller «hopp».
struct Trykk: Decodable {
    let tid: Int64
    let hva: String
    let i: Int

    init(from decoder: Decoder) throws {
        var liste = try decoder.unkeyedContainer()
        tid = try liste.decode(Int64.self)
        hva = try liste.decode(String.self)
        i = try liste.decode(Int.self)
    }
}

/// Et løp fra fasiten. Feltene er forklart i felles/fasit/les-meg.md.
struct Lop: Decodable {
    struct Stedene: Decodable {
        let rekke: Int
        let p: [Sted]
    }

    let navn: String
    let loype: Stedene
    let r: Regler
    let punkter: [[Double]]
    let trykk: [Trykk]?
    let svar: [Trykk] // samme form som et trykk

    /// Løpet når løperen har trykket Start.
    func begynt(_ tid: Int64 = 0) throws -> Postlop {
        guard let l = Loype(rekke: loype.rekke == 1, steder: loype.p, regler: r) else {
            throw Feil(om: "\(navn): løypa kan ikke brukes")
        }
        var lop = Postlop(l)
        lop.begynn(tid)
        return lop
    }

    var maalinger: [Maaling] {
        return punkter.map { Maaling(x: $0[1] / 10.0, y: $0[2] / 10.0, feil: $0[3], tid: Int64($0[0])) }
    }

    var rett: [String] {
        return svar.map { "\($0.tid) \($0.hva) \($0.i)" }
    }
}

struct Fasit: Decodable {
    let lop: [Lop]
    let medtrykk: [Lop]
}

struct Feil: Error, CustomStringConvertible {
    let om: String

    var description: String {
        return om
    }
}

/// Leser en fil fra mappen felles/, fem mapper over denne filen.
func les<T: Decodable>(_ type: T.Type, _ fil: String) throws -> T {
    var mappe = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 {
        mappe.deleteLastPathComponent()
    }
    let innhold = try Data(contentsOf: mappe.appendingPathComponent("felles/" + fil))
    return try JSONDecoder().decode(type, from: innhold)
}

/// Spiller av et løp som er i gang, og svarer slik fasiten gjør: «22006 post 1». Et trykk skjer før den første målingen på samme tid eller senere.
func spill(_ lop: inout Postlop, _ punkter: [Maaling], _ trykk: [Trykk] = []) throws -> [String] {
    var hendt: [Hendelse] = []
    var neste = 0
    for m in punkter {
        while neste < trykk.count && trykk[neste].tid <= m.tid {
            let t = trykk[neste]
            neste += 1
            if t.hva == "hopp" {
                lop.hoppOver(t.i, t.tid)
            } else if let h = lop.knapp(t.i, t.tid, m) {
                hendt.append(h)
            } else {
                throw Feil(om: "Trykket på \(t.i) ble ikke tatt imot")
            }
        }
        hendt.append(contentsOf: lop.maaling(m))
    }
    if neste != trykk.count {
        throw Feil(om: "Et trykk kom etter den siste målingen")
    }
    return hendt.map { "\($0.tid) \($0.hva.rawValue) \($0.i)" }
}

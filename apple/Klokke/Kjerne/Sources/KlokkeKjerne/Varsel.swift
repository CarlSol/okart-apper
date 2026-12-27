import Foundation

/// Hva klokka sier fra om. Hvert varsel har sin egen risting og sine egne pip, så løperen vet hva det er uten å se.
public enum Varsel: String, CaseIterable, Sendable {
    case start
    case post
    case maal
    case feil // feil post
    case borte // GPS-en
    case feilVei // på veien tilbake
    case framme
}

/// Hvor hardt klokka rister. En app kan ikke stille styrken, bare velge mellom Apples ferdige rist og hvor tett de kommer.
public enum Rist: Sendable { case lett, opp, dunk, lang }

/// Ett varsel: en runde med toner og rist, og hvor mange ganger den gjentas.
public struct Varselplan: Sendable {
    public let toner: [(hz: Double, ms: Int)] // 0 hertz er stille
    public let rist: [(ms: Int, rist: Rist)]
    public let ms: Int // en hel runde
    public let runder: Int
    public var pip = 99 // så mange av rundene har lyd

    /// Tallene følger felles/lyd/varsler.md, så langt Apples ferdige rist rekker. Riktig post er tre biter på 0,9 sekunder, og klokka ser før hver bit om løperen er på vei videre.
    public static func av(_ v: Varsel, kraftig: Bool) -> Varselplan {
        let q: Varselplan
        switch v {
        case .start: q = Varselplan(toner: [(1400, 500)], rist: [(0, .dunk)], ms: 600, runder: 1)
        case .post: // glad og stigende: kort–lang
            q = Varselplan(toner: [(2500, 150), (3100, 350)], rist: [(0, .dunk), (450, .dunk)], ms: 900, runder: 3, pip: 2)
        case .feil: // hard og fallende, uten pause
            q = Varselplan(toner: [(900, 700), (600, 900)], rist: [(0, .lang), (600, .lang), (1200, .lang)], ms: 1800, runder: 1)
        case .maal: // en fanfare
            q = Varselplan(toner: [(1500, 150), (0, 40), (1900, 150), (0, 40), (2300, 150), (0, 40), (3000, 1100)], rist: [(0, .opp), (450, .opp), (900, .dunk), (1350, .dunk)], ms: 2400, runder: 2)
        case .borte: // tre korte, og så en lang pause
            q = Varselplan(toner: [(1300, 130), (0, 270), (1300, 130), (0, 270), (1300, 130)], rist: [(0, .lett), (400, .lett), (800, .lett)], ms: 1500, runder: 1)
        case .feilVei: q = Varselplan(toner: [(900, 300), (0, 60), (600, 500)], rist: [(0, .lang), (520, .lang)], ms: 1200, runder: 2)
        case .framme: q = Varselplan(toner: [(1900, 160), (0, 40), (2500, 160), (0, 40), (3100, 500)], rist: [(0, .dunk), (450, .dunk)], ms: 1300, runder: 2)
        }
        return kraftig ? q : Varselplan(toner: q.toner, rist: Array(q.rist.prefix(2)), ms: q.ms, runder: 1)
    }

    public var varer: Int64 { return Int64(ms * runder) }

    /// Én runde som WAV. Firkantbølge på full styrke: den er det sterkeste høyttaleren kan gi, og høres godt gjennom skog og vind. Kantene er myke, så det ikke knepper.
    public func wav(styrke: Double = 0.98) -> Data {
        let rate = 44_100.0
        var lyd: [Int16] = []
        for (hz, ms) in toner + [(0, max(0, ms - toner.reduce(0) { $0 + $1.ms }))] {
            let n = Int(Double(ms) * rate / 1000)
            for k in 0..<n {
                let kant = min(1, Double(min(k, n - k)) / (rate * 0.004))
                let bolge: Double = hz == 0 ? 0 : (sin(2 * .pi * hz * Double(k) / rate) >= 0 ? 1 : -1)
                lyd.append(Int16(bolge * kant * styrke * Double(Int16.max)))
            }
        }
        var d = Data()
        func tall<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let byte = UInt32(lyd.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); tall(36 + byte); d.append(contentsOf: Array("WAVEfmt ".utf8))
        tall(UInt32(16)); tall(UInt16(1)); tall(UInt16(1)); tall(UInt32(rate)); tall(UInt32(rate) * 2); tall(UInt16(2)); tall(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); tall(byte)
        lyd.forEach { tall($0) }
        return d
    }
}

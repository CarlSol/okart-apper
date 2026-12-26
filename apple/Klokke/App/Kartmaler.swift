import CoreGraphics
import Foundation
import ImageIO
import KlokkeKjerne

/// Setter kartrutene sammen til ett bilde, utenfor hovedtråden. Da trengs det bare minne til skjermen og noen få ruter, uansett hvor stort kartet er.
actor Kartmaler {
    static let delt = Kartmaler()
    private var ruter: [Int: CGImage] = [:]
    private var rekke: [Int] = [] // den som er brukt sist, står sist
    private var id = ""
    private static let mange = 40 // 100 kB hver

    /// Bildet av utsnittet u, med u.b x u.h punkter. Steder uten kart er svarte, aldri grå. Grått er bart fjell.
    func tegn(_ p: Pakke, _ k: Kartfil, _ u: Utsnitt) -> CGImage? {
        if id != p.id { ruter = [:]; rekke = []; id = p.id }
        guard let c = CGContext(data: nil, width: Int(u.b), height: Int(u.h), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let svart = deler(p.svart)
        c.setFillColor(red: svart.r, green: svart.g, blue: svart.b, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: u.b, height: u.h))
        c.interpolationQuality = .medium
        c.translateBy(x: 0, y: u.h) // y går nedover, som i pakken
        c.scaleBy(x: 1, y: -1)
        c.concatenate(u.transform)
        for nr in Set([0, u.bilde]).sorted() where p.bilder.indices.contains(nr) { // oversikten ligger under, for det fine kartet er bare der løypa går
            let b = p.bilder[nr], m = Double(p.rute) * 100 / Double(b.p), luft = 0.4 / u.skala // litt overlapp, så det ikke blir sprekker mellom rutene
            for i in Visning.synlige(p, u, nr) {
                guard let r = rute(k, nr, i) else { continue }
                c.saveGState()
                c.translateBy(x: Double(i % b.kol) * m - luft, y: Double(i / b.kol + 1) * m + luft)
                c.scaleBy(x: 1, y: -1)
                c.draw(r, in: CGRect(x: 0, y: 0, width: m + 2 * luft, height: m + 2 * luft))
                c.restoreGState()
            }
        }
        return c.makeImage()
    }

    private func rute(_ k: Kartfil, _ nr: Int, _ i: Int) -> CGImage? {
        let n = nr * 100_000 + i
        if let r = ruter[n] {
            rekke.removeAll { $0 == n }
            rekke.append(n)
            return r
        }
        guard let d = k.rute(nr, i), let kilde = CGImageSourceCreateWithData(d as CFData, nil),
              let r = CGImageSourceCreateImageAtIndex(kilde, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        ruter[n] = r
        rekke.append(n)
        if rekke.count > Kartmaler.mange { ruter[rekke.removeFirst()] = nil }
        return r
    }
}

/// Rødt, grønt og blått i 0xRRGGBB, fra 0 til 1.
func deler(_ rgb: Int) -> (r: Double, g: Double, b: Double) {
    return (Double(rgb >> 16 & 255) / 255, Double(rgb >> 8 & 255) / 255, Double(rgb & 255) / 255)
}

extension Utsnitt {
    /// Fra meter i pakken til punkt på skjermen, som punkt().
    var transform: CGAffineTransform {
        let co = cos(vinkel) * skala, si = sin(vinkel) * skala
        return CGAffineTransform(a: co, b: -si, c: si, d: co, tx: b / 2 - x * co - y * si, ty: h / 2 + x * si - y * co)
    }

    /// Hele kartet i pakken på et lite bilde.
    static func alt(_ p: Pakke) -> Utsnitt? {
        guard let q = p.bilder.first else { return nil }
        let m = Double(p.rute) * 100 / Double(q.p), b = Double(q.kol) * m, h = Double(q.rad) * m, skala = min(1, 700 / max(b, h))
        return Utsnitt(x: b / 2, y: h / 2, vinkel: 0, skala: skala, bilde: 0, b: (b * skala).rounded(.up), h: (h * skala).rounded(.up))
    }

    /// Det samme stedet på et større bilde.
    func utvidet(_ nyB: Double, _ nyH: Double) -> Utsnitt {
        return Utsnitt(x: x, y: y, vinkel: vinkel, skala: skala, bilde: bilde, b: nyB, h: nyH)
    }

    /// Dekker et bilde av dette utsnittet hele skjermen til u, og er det skarpt nok?
    func dekker(_ u: Utsnitt) -> Bool {
        guard skala / u.skala > 0.7, skala / u.skala < 1.5, bilde == u.bilde else { return false }
        let t = u.transform.inverted().concatenating(transform)
        return [(0, 0), (u.b, 0), (0, u.h), (u.b, u.h)].allSatisfy { p in
            let q = CGPoint(x: p.0, y: p.1).applying(t)
            return q.x >= -1 && q.y >= -1 && q.x <= b + 1 && q.y <= h + 1
        }
    }
}

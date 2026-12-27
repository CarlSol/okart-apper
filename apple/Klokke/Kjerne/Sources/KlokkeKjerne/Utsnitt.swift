import Foundation
import OkartRegler

/// Et sted på skjermen, i skjermpunkter fra hjørnet øverst til venstre.
public struct Skjermpunkt: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Hvilken del av kartet skjermen viser. De samme reglene som siden bruker når den velger hvilke ruter klokka får med seg.
/// Steder er meter i utsnittet til pakken, og y går nedover.
public struct Utsnitt: Equatable, Sendable {
    public var x: Double // midten av skjermen
    public var y: Double
    public var vinkel: Double // fra nord til det som peker rett opp på skjermen, med klokka
    public var skala: Double // skjermpunkter per meter
    public var bilde: Int // nummeret i pakke.bilder, eller -1 når det ikke er noe kart
    public let b: Double // skjermen, i ekte skjermpunkter
    public let h: Double

    public init(x: Double, y: Double, vinkel: Double, skala: Double, bilde: Int, b: Double, h: Double) {
        self.x = x
        self.y = y
        self.vinkel = vinkel
        self.skala = skala
        self.bilde = bilde
        self.b = b
        self.h = h
    }

    /// Fra midten til det ytterste som synes, i meter.
    public var radius: Double { return (b * b + h * h).squareRoot() / 2 / skala }

    public func punkt(_ px: Double, _ py: Double) -> Skjermpunkt {
        let dx = (px - x) * skala, dy = (py - y) * skala, co = cos(vinkel), si = sin(vinkel)
        return Skjermpunkt(x: b / 2 + dx * co + dy * si, y: h / 2 - dx * si + dy * co)
    }

    public func punkt(_ p: some Punkt) -> Skjermpunkt {
        return punkt(p.x, p.y)
    }
}

public enum Visning {
    static let fyll = 0.74 // strekket med 30 meter luft i hver ende fyller så mye av høyden
    static let luft = 60.0
    static let naermest = 2.2 // skjermpunkter per meter på det meste. På et kort strekk er det mer hjelp i å se rundt seg
    static let naermestHele = 1.6
    static let rundt = 150.0 // så mange meter fra løypa er det alltid kart
    static let grovtStrekk = 0.3 // under dette brukes oversikten
    static let grovtHele = 0.375
    static let tettest = 4.0 // så nært kan løperen zoome

    /// Strekket fram til sted i, med det øverst.
    public static func strekk(_ p: Pakke, _ i: Int, _ b: Double, _ h: Double) -> Utsnitt {
        let a = p.steder[i - 1], c = p.steder[i]
        let dx = c.x - a.x, dy = c.y - a.y, langt = (dx * dx + dy * dy).squareRoot()
        let skala = min(h * fyll / (langt + luft), naermest)
        return Utsnitt(x: (a.x + c.x) / 2, y: (a.y + c.y) / 2, vinkel: langt < 1 ? 0 : atan2(dx, -dy), skala: skala, bilde: bilde(p, skala, grovtStrekk), b: b, h: h)
    }

    /// Sted i med det som er rundt. Strekket peker fortsatt rett opp.
    public static func posten(_ p: Pakke, _ i: Int, _ b: Double, _ h: Double) -> Utsnitt {
        return rundt(p, strekk(p, i, b, h), p.steder[i].x, p.steder[i].y)
    }

    /// Som v, men så stort at alt som synes rundt (x, y), er innenfor der det er kart.
    static func rundt(_ p: Pakke, _ v: Utsnitt, _ x: Double, _ y: Double) -> Utsnitt {
        var u = v
        u.x = x
        u.y = y
        u.skala = max(v.skala, (v.b * v.b + v.h * v.h).squareRoot() / 2 / rundt)
        u.bilde = bilde(p, u.skala, grovtStrekk)
        return u
    }

    /// Hele løypa med nord opp.
    public static func hele(_ p: Pakke, _ b: Double, _ h: Double) -> Utsnitt {
        let xs = p.steder.map { $0.x }, ys = p.steder.map { $0.y }
        let x0 = xs.min() ?? 0, x1 = xs.max() ?? 0, y0 = ys.min() ?? 0, y1 = ys.max() ?? 0
        let x = (x0 + x1) / 2, y = (y0 + y1) / 2
        let midt = Sted(slag: .post, kode: 0, x: x, y: y)
        let r: Double = p.steder.map { meter($0, midt) }.max() ?? 0
        let bredt: Double = b / 2 * 0.88 / (r + luft / 2), hoyt: Double = h * fyll / (y1 - y0 + luft)
        let skala: Double = min(bredt, hoyt, naermestHele)
        return Utsnitt(x: x, y: y, vinkel: 0, skala: skala, bilde: bilde(p, skala, grovtHele), b: b, h: h)
    }

    /// Oversikten når alt er smått, ellers det fine kartet.
    static func bilde(_ p: Pakke, _ skala: Double, _ grense: Double) -> Int {
        return p.bilder.isEmpty ? -1 : (skala < grense ? 0 : p.bilder.count - 1)
    }

    /// Rutene i bilde k som synes, og som finnes i pakken.
    public static func synlige(_ p: Pakke, _ v: Utsnitt, _ k: Int) -> [Int] {
        guard p.bilder.indices.contains(k) else { return [] }
        let q = p.bilder[k], m = Double(p.rute) * 100 / Double(q.p), r = v.radius // m er meter langs en rute
        func innenfor(_ a: Double, _ antall: Int) -> Int { return max(0, min(antall - 1, Int(max(-1, min(1e6, a.rounded(.down)))))) }
        func utenfor(_ a: Double) -> Double { return a > 0 ? a : (a + m < 0 ? -(a + m) : 0) } // hvor langt 0 er fra ruten som begynner i a
        var ut: [Int] = []
        for j in innenfor((v.y - r) / m, q.rad)...innenfor((v.y + r) / m, q.rad) {
            for i in innenfor((v.x - r) / m, q.kol)...innenfor((v.x + r) / m, q.kol) where q.l[j * q.kol + i] != 0 {
                let dx = utenfor(Double(i) * m - v.x), dy = utenfor(Double(j) * m - v.y)
                if dx * dx + dy * dy <= r * r { ut.append(j * q.kol + i) }
            }
        }
        return ut
    }

    // ---------- når løperen zoomer og flytter ----------
    /// Så langt ut og så nært kan løperen zoome.
    public static func grenser(_ p: Pakke, _ b: Double, _ h: Double) -> ClosedRange<Double> {
        let ut = min(hele(p, b, h).skala * 0.8, 1)
        return ut...tettest
    }

    /// Alle stedene med nord opp, og litt luft rundt.
    static func heleVeien(_ p: Pakke, _ alle: [Sporpunkt], _ b: Double, _ h: Double) -> Utsnitt {
        let xs = alle.map { $0.x }, ys = alle.map { $0.y }
        let x0 = xs.min() ?? 0, x1 = xs.max() ?? 0, y0 = ys.min() ?? 0, y1 = ys.max() ?? 0
        let bredt: Double = b * 0.8 / max(80, x1 - x0), hoyt: Double = h * 0.6 / max(80, y1 - y0), skala: Double = min(bredt, hoyt)
        return Utsnitt(x: (x0 + x1) / 2, y: (y0 + y1) / 2, vinkel: 0, skala: skala, bilde: bilde(p, skala, grovtHele), b: b, h: h)
    }

    static func zoom(_ p: Pakke, _ v: Utsnitt, _ skala: Double) -> Utsnitt {
        let g = grenser(p, v.b, v.h)
        var u = v
        u.skala = max(g.lowerBound, min(g.upperBound, skala))
        u.bilde = bilde(p, u.skala, grovtStrekk)
        return u
    }

    /// Fingeren flyttet kartet så mange skjermpunkter. Midten blir alltid på kartet.
    static func flytt(_ p: Pakke, _ v: Utsnitt, _ dx: Double, _ dy: Double) -> Utsnitt {
        let co = cos(v.vinkel), si = sin(v.vinkel)
        var u = v
        u.x = max(0, min(p.bredde, v.x - (dx * co - dy * si) / v.skala))
        u.y = max(0, min(p.hoyde, v.y - (dx * si + dy * co) / v.skala))
        return u
    }
}

/// Meter fra q til streken mellom a og c.
func fraStreken(_ q: some Punkt, _ a: some Punkt, _ c: some Punkt) -> Double {
    let dx = c.x - a.x, dy = c.y - a.y, l = dx * dx + dy * dy
    let t = l > 0 ? max(0, min(1, ((q.x - a.x) * dx + (q.y - a.y) * dy) / l)) : 0
    let ex = a.x + t * dx - q.x, ey = a.y + t * dy - q.y
    return (ex * ex + ey * ey).squareRoot()
}

func meter(_ a: some Punkt, _ b: some Punkt) -> Double {
    let dx = b.x - a.x, dy = b.y - a.y
    return (dx * dx + dy * dy).squareRoot()
}

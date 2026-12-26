import KlokkeKjerne
import OkartRegler
import SwiftUI

/// Alt som skal tegnes oppå kartet. Er det likt som sist, tegnes ingenting på nytt, så klokka sparer strøm.
struct Kartinnhold: Equatable {
    var u: Utsnitt
    var id: String
    var harKart: Bool
    var naa: Int // stedet løperen skal til, eller det siste
    var hele: Bool // alle postene, ikke bare de rundt strekket
    var streker: Bool
    var plukk: Bool
    var tatt: Set<Int>
    var meg: Maaling?
    var vei: [Sporpunkt] = []
    var pil: Double?
    var stor: Bool // bildet er større enn skjermen, fordi løperen kan flytte på det
}

/// Kartet med løypa. Fyller hele skjermen, også bak kantene.
struct Kart: View, Equatable {
    let p: Pakke
    let k: Kartfil?
    let q: Kartinnhold
    @State private var klar: Ferdig?

    private struct Ferdig { let u: Utsnitt; let bilde: Image }

    static func == (a: Kart, b: Kart) -> Bool { return a.q == b.q }

    var body: some View {
        Canvas { c, plass in
            c.scaleBy(x: plass.width / q.u.b, y: plass.height / q.u.h) // fra ekte skjermpunkter
            grunn(&c)
            loype(&c)
        }
        .background(q.harKart ? Color(rgb: p.svart) : .white)
        .ignoresSafeArea()
        .task(id: Oppgave(u: q.u, harKart: q.harKart, stor: q.stor)) { await mal() }
        .accessibilityElement()
        .accessibilityLabel("Kart")
        .accessibilityIdentifier(klar == nil && q.harKart ? "kart-tegnes" : "kart")
    }

    private struct Oppgave: Equatable { let u: Utsnitt; let harKart: Bool; let stor: Bool }

    private func mal() async {
        guard q.harKart, let k else { return }
        let u = q.u
        if let f = klar, f.u.dekker(u) {
            if !q.stor && f.u == u { return }
            try? await Task.sleep(for: .milliseconds(250)) // bildet vi har, holder mens fingeren er i gang
            if Task.isCancelled { return }
        }
        let langt = (u.b * u.b + u.h * u.h).squareRoot() * 1.15
        let vil = q.stor ? u.utvidet(langt.rounded(), langt.rounded()) : u
        if let b = await Kartmaler.delt.tegn(p, k, vil) { klar = Ferdig(u: vil, bilde: Image(decorative: b, scale: 1)) }
    }

    private func grunn(_ c: inout GraphicsContext) {
        guard q.harKart, let f = klar else { return }
        var d = c
        d.concatenate(f.u.transform.inverted().concatenating(q.u.transform))
        d.draw(f.bilde, in: CGRect(x: 0, y: 0, width: f.u.b, height: f.u.h))
    }

    // ---------- løypa ----------
    private func loype(_ c: inout GraphicsContext) {
        let u = q.u, b = u.b, r = max(b * 0.033, 30 * u.skala), strek = max(2, b / 145) // ringen er 30 meter ute i terrenget, men aldri så liten at den ikke synes
        let lilla = Color(rgb: p.lilla), steder = p.steder.map { u.punkt($0).cg }
        func farge(_ i: Int) -> Color { return q.plukk && q.tatt.contains(i) ? Color(white: 0.33) : lilla }
        func med(_ i: Int) -> Bool { return q.hele || abs(i - q.naa) <= 1 }
        if q.streker && !q.plukk {
            for i in 1..<steder.count where q.hele || i == q.naa {
                let a = steder[i - 1], z = steder[i], langt = hypot(z.x - a.x, z.y - a.y)
                if langt <= 2 * r { continue }
                let dx = (z.x - a.x) / langt * r, dy = (z.y - a.y) / langt * r
                var s = Path()
                s.move(to: CGPoint(x: a.x + dx, y: a.y + dy))
                s.addLine(to: CGPoint(x: z.x - dx, y: z.y - dy))
                let w = q.hele && i == q.naa ? strek * 1.9 : strek
                c.stroke(s, with: .color(.white), lineWidth: w + strek * 0.9)
                c.stroke(s, with: .color(lilla), lineWidth: w)
            }
        }
        for i in steder.indices where med(i) {
            let s = form(p.steder[i].slag, steder[i], r, !q.plukk && i + 1 < steder.count ? steder[i + 1] : nil)
            c.stroke(s, with: .color(.white), lineWidth: strek * 1.9)
            c.stroke(s, with: .color(farge(i)), lineWidth: strek)
        }
        veien(&c)
        numre(&c, steder, r, farge, med)
        if let m = q.meg { meg(&c, m, strek) }
        if u.vinkel != 0 { nord(&c, r) }
    }

    /// Trekant for start, ring for post og to ringer for mål.
    private func form(_ slag: Slag, _ s: CGPoint, _ r: Double, _ neste: CGPoint?) -> Path {
        var p = Path()
        if slag == .start {
            let a = neste.map { atan2($0.y - s.y, $0.x - s.x) } ?? -.pi / 2
            for k in 0..<3 {
                let v = a + Double(k) * 2 * .pi / 3, q = CGPoint(x: s.x + r * cos(v), y: s.y + r * sin(v))
                if k == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
            p.closeSubpath()
            return p
        }
        p.addEllipse(in: CGRect(x: s.x - r, y: s.y - r, width: 2 * r, height: 2 * r))
        if slag == .maal { p.addEllipse(in: CGRect(x: s.x - 0.68 * r, y: s.y - 0.68 * r, width: 1.36 * r, height: 1.36 * r)) }
        return p
    }

    /// Tallene ved ringene, der de dekker minst: ikke oppå en annen ring, streken eller et annet tall.
    private func numre(_ c: inout GraphicsContext, _ steder: [CGPoint], _ r: Double, _ farge: (Int) -> Color, _ med: (Int) -> Bool) {
        let u = q.u, b = u.b, h = u.h, s = b * (q.hele && u.skala < 0.8 ? 0.075 : 0.1), felt = h * 0.125
        var brukt: [CGRect] = []
        for i in steder.indices where med(i) && p.steder[i].slag == .post {
            let t = steder[i]
            guard t.x > -r, t.y > -r, t.x < b + r, t.y < h + r else { continue }
            let ord = Text(q.plukk ? "\(p.steder[i].kode)" : "\(i)").font(.system(size: s, weight: .heavy))
            let w = c.resolve(ord).measure(in: CGSize(width: b, height: h)).width / 2, hh = s * 0.38
            var best = Double.infinity, sted = CGPoint.zero
            for k in 0..<16 {
                let a = -Double.pi / 4 + Double(k) * .pi / 8, ux = cos(a), uy = sin(a)
                let langt = r + s * 0.12 + min(w / max(1e-6, abs(ux)), hh / max(1e-6, abs(uy)))
                let m = CGPoint(x: t.x + ux * langt, y: t.y + uy * langt), boks = CGRect(x: m.x - w, y: m.y - hh, width: 2 * w, height: 2 * hh)
                var pris = Double(min(k, 16 - k)) * 0.1
                if boks.minY < felt || boks.maxY > h - felt || boks.minX < b * 0.02 || boks.maxX > b * 0.98 { pris += 20 }
                for o in steder where hypot(max(0, abs(o.x - m.x) - w), max(0, abs(o.y - m.y) - hh)) < r { pris += 6 }
                for o in brukt where o.intersects(boks) { pris += 10 }
                if q.streker && !q.plukk {
                    for j in 1..<steder.count where q.hele || j == q.naa {
                        let f = nermest(m, steder[j - 1], steder[j])
                        if abs(f.x - m.x) < w && abs(f.y - m.y) < hh { pris += 4 }
                    }
                }
                if pris < best { best = pris; sted = m }
            }
            brukt.append(CGRect(x: sted.x - w, y: sted.y - hh, width: 2 * w, height: 2 * hh))
            let kant = b * 0.007
            for (dx, dy) in [(-1.0, -1.0), (0, -1.4), (1, -1), (-1.4, 0), (1.4, 0), (-1, 1), (0, 1.4), (1, 1)] {
                c.draw(ord.foregroundColor(.white), at: CGPoint(x: sted.x + dx * kant, y: sted.y + dy * kant))
            }
            c.draw(ord.foregroundColor(farge(i)), at: sted)
        }
    }

    private func nermest(_ m: CGPoint, _ a: CGPoint, _ z: CGPoint) -> CGPoint {
        let dx = z.x - a.x, dy = z.y - a.y, l = dx * dx + dy * dy
        let t = l > 0 ? max(0, min(1, ((m.x - a.x) * dx + (m.y - a.y) * dy) / l)) : 0
        return CGPoint(x: a.x + t * dx, y: a.y + t * dy)
    }

    // ---------- løperen og veien tilbake ----------
    /// Sporet løperen skal følge tilbake. Prikkete der GPS-en var borte.
    private func veien(_ c: inout GraphicsContext) {
        guard q.vei.count > 1 else { return }
        var hel = Path(), prikket = Path()
        let s = q.vei.map { q.u.punkt($0).cg }
        for i in 1..<s.count {
            if q.vei[i - 1].hull && i > 1 {
                prikket.move(to: s[i - 1])
                prikket.addLine(to: s[i])
            } else {
                hel.move(to: s[i - 1])
                hel.addLine(to: s[i])
            }
        }
        let w = q.u.b * 0.02
        for (farge, bred) in [(Color.white, w * 1.9), (Color.blaa, w)] {
            c.stroke(hel, with: .color(farge), style: StrokeStyle(lineWidth: bred, lineCap: .round, lineJoin: .round))
            c.stroke(prikket, with: .color(farge), style: StrokeStyle(lineWidth: bred, lineCap: .round, dash: [1, w * 2.2]))
        }
        if let m = s.last {
            let r = q.u.b * 0.045
            c.fill(Path(ellipseIn: CGRect(x: m.x - r, y: m.y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
            c.fill(Path(ellipseIn: CGRect(x: m.x - r * 0.75, y: m.y - r * 0.75, width: 1.5 * r, height: 1.5 * r)), with: .color(.groenn))
        }
    }

    /// Løperen: en blå prikk med ring så stor som GPS-en kan bomme. Er hun utenfor skjermen, står prikken i kanten på den siden hun er.
    private func meg(_ c: inout GraphicsContext, _ m: Maaling, _ strek: Double) {
        let u = q.u, b = u.b, h = u.h
        var s = u.punkt(m).cg
        let dx = s.x - b / 2, dy = s.y - h / 2, ut = max(abs(dx) / (b * 0.42), abs(dy) / (h * 0.32))
        if ut > 1 { s = CGPoint(x: b / 2 + dx / ut, y: h / 2 + dy / ut) }
        if let pil = q.pil { // en stor pil: dit skal du
            var d = c
            d.translateBy(x: s.x, y: s.y)
            d.rotate(by: .radians(pil))
            let l = b * 0.13
            var f = Path()
            f.move(to: CGPoint(x: 0, y: -l * 1.25))
            f.addLine(to: CGPoint(x: l * 0.85, y: l * 0.75))
            f.addLine(to: CGPoint(x: 0, y: l * 0.35))
            f.addLine(to: CGPoint(x: -l * 0.85, y: l * 0.75))
            f.closeSubpath()
            d.stroke(f, with: .color(.white), style: StrokeStyle(lineWidth: b * 0.035, lineJoin: .round))
            d.fill(f, with: .color(.blaa))
            return
        }
        func sirkel(_ r: Double) -> Path { return Path(ellipseIn: CGRect(x: s.x - r, y: s.y - r, width: 2 * r, height: 2 * r)) }
        let r = max(b * 0.055, m.feil * u.skala)
        c.fill(sirkel(r), with: .color(.blaa.opacity(0.2)))
        c.stroke(sirkel(r), with: .color(.blaa), lineWidth: strek)
        c.fill(sirkel(b * 0.036), with: .color(.white))
        c.fill(sirkel(b * 0.028), with: .color(.blaa))
    }

    /// En N i kanten, i den retningen nord er.
    private func nord(_ c: inout GraphicsContext, _ r: Double) {
        let u = q.u, b = u.b, h = u.h, felt = h * 0.125, a = -u.vinkel - .pi / 2, n = b * 0.042
        let bred = b / 2 - n * 1.4, hoy = h / 2 - felt - n * 1.3
        let t = min(bred / max(1e-9, abs(cos(a))), hoy / max(1e-9, abs(sin(a))))
        var m = CGPoint(x: b / 2 + cos(a) * t, y: h / 2 + sin(a) * t)
        if abs(m.y - h / 2) > hoy - n && abs(m.x - b / 2) < r + n * 2 { m.x = b / 2 + (m.x < b / 2 ? -1 : 1) * (r + n * 2) } // aldri oppå ringen
        c.fill(Path(ellipseIn: CGRect(x: m.x - n, y: m.y - n, width: 2 * n, height: 2 * n)), with: .color(.blaa))
        c.draw(Text("N").font(.system(size: n * 1.4, weight: .bold)).foregroundColor(.white), at: m)
    }
}

extension Skjermpunkt {
    var cg: CGPoint { return CGPoint(x: x, y: y) }
}

extension Color {
    static let blaa = Color(rgb: 0x0055FF)
    static let groenn = Color(rgb: 0x34D058)
    static let gul = Color(rgb: 0xFFB000)
    static let lys = Color(rgb: 0xFF7CFF) // neste post, på svart
    static let knapp = Color(rgb: 0xB000A8)

    init(rgb: Int) {
        let d = CGColor.deler(rgb)
        self.init(.sRGB, red: d.0, green: d.1, blue: d.2)
    }
}

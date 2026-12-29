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
    var gaatt: [Sporpunkt] = [] // hele sporet, tynt
    var pil: Double?
    var stor: Bool // bildet er større enn skjermen, fordi løperen kan flytte på det
    var kryss: Bool // krysset står øverst til venstre
    var knekk: CGRect? // der «Streken knekker» står
}

/// Det ferdige bildet av kartet. Motor ber om det hver gang noe endres, og minst hvert sekund. Går en tegning galt, prøver klokka derfor igjen av seg selv, så løperen aldri står uten kart.
@MainActor
final class Kartbilder: ObservableObject {
    static let delt = Kartbilder()
    struct Ferdig { let id: String; let u: Utsnitt; let bilde: Image }
    @Published private(set) var klar: Ferdig?
    @Published private(set) var grovt: Ferdig? // hele kartet, uskarpt. Ligger under, så det aldri er et hull mens et nytt utsnitt tegnes
    private var neste: (p: Pakke, k: Kartfil, q: Kartinnhold)?
    private var tegner = false

    func vis(_ p: Pakke, _ k: Kartfil, _ q: Kartinnhold) {
        if let f = klar, f.id == p.id, f.u == q.u || q.stor && f.u.dekker(q.u) && abs(log2(f.u.skala / q.u.skala)) < 0.15 { return } // et stort bilde kan flyttes og dreies uten å bli uskarpt
        neste = (p, k, q)
        if tegner { return }
        tegner = true
        Task {
            while let n = neste {
                neste = nil
                let u = n.q.u, langt = ((u.b * u.b + u.h * u.h).squareRoot() * 1.15).rounded()
                let vil = n.q.stor ? u.utvidet(langt, langt) : u
                if let b = await Kartmaler.delt.tegn(n.p, n.k, vil) { klar = Ferdig(id: n.p.id, u: vil, bilde: Image(decorative: b, scale: 1)) }
                if grovt?.id != n.p.id, let alt = Utsnitt.alt(n.p), let b = await Kartmaler.delt.tegn(n.p, n.k, alt) { grovt = Ferdig(id: n.p.id, u: alt, bilde: Image(decorative: b, scale: 1)) }
            }
            tegner = false
        }
    }
}

/// Den halve bredden til hvert tall, så den ikke måles på nytt i hvert bilde. Brukes bare når kartet tegnes, på hovedtråden.
private enum Tallbredder {
    nonisolated(unsafe) static var kjent: [String: Double] = [:]
}

/// Kartet med løypa. Fyller hele skjermen, også bak kantene.
struct Kart: View, Equatable {
    let p: Pakke
    let k: Kartfil?
    let q: Kartinnhold
    @ObservedObject private var bilder = Kartbilder.delt

    static func == (a: Kart, b: Kart) -> Bool { return a.q == b.q }

    var body: some View {
        Canvas { c, plass in
            #if DEBUG
            let fra = ContinuousClock.now
            defer { Prove.tegnet.append(Double((ContinuousClock.now - fra).components.attoseconds) / 1e15) }
            #endif
            c.scaleBy(x: plass.width / q.u.b, y: plass.height / q.u.h) // fra ekte skjermpunkter
            grunn(&c)
            loype(&c)
        }
        .background(q.harKart ? Color(rgb: p.svart) : .white)
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel("Kart")
        .accessibilityIdentifier(bilder.klar == nil && q.harKart ? "kart-tegnes" : "kart")
    }

    private func grunn(_ c: inout GraphicsContext) {
        guard q.harKart else { return }
        let skarpt = bilder.klar.flatMap { $0.id == p.id ? $0 : nil }
        let under = skarpt?.u.dekker(q.u) == true ? nil : bilder.grovt.flatMap { $0.id == p.id ? $0 : nil }
        for f in [under, skarpt].compactMap({ $0 }) {
            var d = c
            d.concatenate(f.u.transform.inverted().concatenating(q.u.transform))
            d.draw(f.bilde, in: CGRect(x: 0, y: 0, width: f.u.b, height: f.u.h))
        }
    }

    // ---------- løypa ----------
    private func loype(_ c: inout GraphicsContext) {
        let u = q.u, b = u.b, r = u.ring, strek = max(2, b / 145)
        let lilla = Color(rgb: p.lilla), steder = p.steder.map { u.punkt($0) }
        func farge(_ tatt: Bool) -> Color { return tatt ? Color(white: 0.33) : lilla }
        func med(_ i: Int) -> Bool { return q.hele || abs(i - q.naa) <= 1 }
        if q.streker && !q.plukk {
            var andre = Path(), naa = Path() // samlet i få drag, for en stor løype har hundrevis av streker
            for i in 1..<steder.count where q.hele || i == q.naa {
                let linje = fraRingTilRing(streken(i, steder), r).map { $0.cg }
                if linje.count < 2 { continue }
                if q.hele && i == q.naa { naa.addLines(linje) } else { andre.addLines(linje) }
            }
            for (s, w) in [(andre, strek), (naa, strek * 1.9)] {
                c.stroke(s, with: .color(.white), style: StrokeStyle(lineWidth: w + strek * 0.9, lineJoin: .round))
                c.stroke(s, with: .color(lilla), style: StrokeStyle(lineWidth: w, lineJoin: .round))
            }
        }
        var igjen = Path(), tatt = Path()
        for i in steder.indices where med(i) {
            let s = form(p.steder[i].slag, steder[i], r, !q.plukk && i + 1 < steder.count ? steder[i + 1] : nil)
            if q.plukk && q.tatt.contains(i) { tatt.addPath(s) } else { igjen.addPath(s) }
        }
        for (s, f) in [(tatt, farge(true)), (igjen, farge(false))] {
            c.stroke(s, with: .color(.white), lineWidth: strek * 1.9)
            c.stroke(s, with: .color(f), lineWidth: strek)
        }
        veien(&c)
        let n: Double = b * 0.042, nord = u.vinkel == 0 ? nil : nordpunkt(r, n)
        var brukt = [CGRect(x: b * 0.64, y: 0, width: b * 0.36, height: u.h * 0.165)] // klokkeslettet
        if let m = nord { brukt.append(CGRect(x: m.x - n, y: m.y - n, width: 2 * n, height: 2 * n)) }
        if let k = q.knekk { brukt.append(k) }
        numre(&c, steder, r, { farge(q.plukk && q.tatt.contains($0)) }, med, brukt)
        if let m = q.meg { meg(&c, m, strek) }
        if let m = nord {
            c.fill(Path(ellipseIn: CGRect(x: m.x - n, y: m.y - n, width: 2 * n, height: 2 * n)), with: .color(.blaa))
            c.draw(Text("N").font(.system(size: n * 1.4, weight: .bold)).foregroundColor(.white), at: m.cg)
        }
    }

    /// Hele streken fram til sted i på skjermen, med knekkene.
    private func streken(_ i: Int, _ steder: [Skjermpunkt]) -> [Skjermpunkt] {
        return [steder[i - 1]] + (p.knekk[i] ?? []).map { q.u.punkt($0) } + [steder[i]]
    }

    /// Trekant for start, ring for post og to ringer for mål.
    private func form(_ slag: Slag, _ s: Skjermpunkt, _ r: Double, _ neste: Skjermpunkt?) -> Path {
        var p = Path()
        if slag == .start {
            let a: Double = neste.map { atan2($0.y - s.y, $0.x - s.x) } ?? -Double.pi / 2
            for k in 0..<3 {
                let v: Double = a + Double(k) * 2 * Double.pi / 3
                let q = CGPoint(x: s.x + r * cos(v), y: s.y + r * sin(v))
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
    /// Er det trangt på hele løypa, står tallet uten poeng. Er det fortsatt ikke plass, kommer det når løperen zoomer inn, for to tall oppå hverandre kan ingen lese.
    private func numre(_ c: inout GraphicsContext, _ steder: [Skjermpunkt], _ r: Double, _ farge: (Int) -> Color, _ med: (Int) -> Bool, _ opptatt: [CGRect]) {
        let u = q.u, b = u.b, h = u.h, s = b * (q.hele && u.skala < 0.8 ? 0.075 : 0.1), hh: Double = s * 0.38, kant = b * 0.007
        let hjorner: [(Double, Double)] = [(-1, -1), (1, -1), (-1, 1), (1, 1)], midt: [(Double, Double)] = [(0, -1.4), (-1.4, 0), (1.4, 0), (0, 1.4)]
        let rundt = q.hele ? hjorner : hjorner + midt // den hvite kanten. Tallene på hele løypa er små, og da holder det med fire
        var tall: [CGRect] = []
        var strekene: [(Skjermpunkt, Skjermpunkt)] = []
        if q.streker && !q.plukk { for j in 1..<steder.count where q.hele || j == q.naa { let l = streken(j, steder); strekene += zip(l, l.dropFirst()) } }
        func rang(_ i: Int) -> Int {
            if !q.plukk && i == q.naa { return 0 }
            return q.tatt.contains(i) ? 2 : 1
        }
        let poster: [Int] = steder.indices.filter { med($0) && p.steder[$0].slag == .post }
        let viktigst: [Int] = poster.sorted { (a: Int, z: Int) -> Bool in rang(a) == rang(z) ? a < z : rang(a) < rang(z) }
        for i in viktigst {
            let t = steder[i]
            guard t.x > -r, t.y > -r, t.x < b + r, t.y < h + r else { continue }
            let nummer = q.plukk ? "\(p.steder[i].kode)" : "\(i)"
            let forsok: [String] = p.poeng.indices.contains(i) ? [" \(p.poeng[i])p", ""] : [""]
            for poeng in forsok {
                let navn = "\(nummer)\(poeng)/\(Int(s * 10))"
                var tekst: GraphicsContext.ResolvedText? // lages først når den trengs, for det er det som tar tid
                if Tallbredder.kjent[navn] == nil {
                    let ny = c.resolve(tallet(nummer, poeng, s))
                    Tallbredder.kjent[navn] = Double(ny.measure(in: CGSize(width: b, height: h)).width) / 2
                    tekst = ny
                }
                let w = Tallbredder.kjent[navn] ?? 0
                let (sted, dekker) = plass(t, w, hh, r, s, steder, strekene, opptatt, tall)
                if dekker && q.hele { continue }
                var ord = tekst ?? c.resolve(tallet(nummer, poeng, s))
                tall.append(CGRect(x: sted.x - w, y: sted.y - hh, width: 2 * w, height: 2 * hh))
                ord.shading = .color(.white)
                for (dx, dy) in rundt {
                    c.draw(ord, at: CGPoint(x: sted.x + dx * kant, y: sted.y + dy * kant))
                }
                ord.shading = .color(farge(i))
                c.draw(ord, at: sted.cg)
                break
            }
        }
    }

    /// Nummeret, med poengene mindre ved siden av.
    private func tallet(_ nummer: String, _ poeng: String, _ s: Double) -> Text {
        let stort = Text(nummer).font(.system(size: s, weight: .heavy))
        if poeng.isEmpty { return stort }
        return stort + Text(poeng).font(.system(size: s * 0.72, weight: .bold))
    }

    /// Den beste plassen rundt ringen i t for et tall som er 2w bredt og 2hh høyt, og om det dekker et annet tall der.
    private func plass(_ t: Skjermpunkt, _ w: Double, _ hh: Double, _ r: Double, _ s: Double, _ steder: [Skjermpunkt], _ strekene: [(Skjermpunkt, Skjermpunkt)], _ opptatt: [CGRect], _ tall: [CGRect]) -> (Skjermpunkt, Bool) {
        let b = q.u.b, h = q.u.h, felt = h * 0.125
        // Bare det som er så nær at tallet kan treffe det. Med 60 poster er resten nesten alt
        let vidde: Double = r + s * 0.12 + 2 * w + 2 * hh
        let x0 = t.x - vidde, x1 = t.x + vidde, y0 = t.y - vidde, y1 = t.y + vidde
        let nabolag = CGRect(x: x0, y: y0, width: 2 * vidde, height: 2 * vidde)
        let ringer = steder.filter { (o: Skjermpunkt) -> Bool in abs(o.x - t.x) < vidde + r && abs(o.y - t.y) < vidde + r }
        let naer = tall.filter { $0.intersects(nabolag) }, faste = opptatt.filter { $0.intersects(nabolag) }
        let streker = strekene.filter { (l: (Skjermpunkt, Skjermpunkt)) -> Bool in
            let (a, z) = l
            if a.x > x1 && z.x > x1 || a.x < x0 && z.x < x0 { return false }
            return !(a.y > y1 && z.y > y1 || a.y < y0 && z.y < y0)
        }
        var best = Double.infinity, sted = t, dekker = false
        for k in 0..<16 {
            let a: Double = (Double(k) - 2) * Double.pi / 8, ux: Double = cos(a), uy: Double = sin(a)
            let sideveis: Double = w / max(1e-6, abs(ux)), oppned: Double = hh / max(1e-6, abs(uy))
            let langt: Double = r + s * 0.12 + min(sideveis, oppned)
            let m = Skjermpunkt(x: t.x + ux * langt, y: t.y + uy * langt)
            let boks = CGRect(x: m.x - w, y: m.y - hh, width: 2 * w, height: 2 * hh)
            var pris: Double = Double(min(k, 16 - k)) * 0.1
            if m.y - hh < felt || m.y + hh > h - felt { pris += 20 }
            if m.x - w < b * 0.02 || m.x + w > b * 0.98 { pris += 20 }
            let oppaa = naer.contains { $0.intersects(boks) }
            if oppaa { pris += q.hele ? 100 : 10 }
            if pris >= best { continue }
            for o in faste where o.intersects(boks) { pris += 10 }
            for o in ringer {
                let vekk: Double = max(0, abs(o.x - m.x) - w), ned: Double = max(0, abs(o.y - m.y) - hh)
                if vekk * vekk + ned * ned < r * r { pris += 6 }
            }
            if pris >= best { continue }
            for (a, z) in streker {
                let f = nermest(m, a, z)
                if abs(f.x - m.x) < w && abs(f.y - m.y) < hh { pris += 4 }
            }
            if pris < best { best = pris; sted = m; dekker = oppaa }
        }
        return (sted, dekker)
    }

    private func nermest(_ m: Skjermpunkt, _ a: Skjermpunkt, _ z: Skjermpunkt) -> Skjermpunkt {
        let dx: Double = z.x - a.x, dy: Double = z.y - a.y, l: Double = dx * dx + dy * dy
        let langs: Double = (m.x - a.x) * dx + (m.y - a.y) * dy
        let t: Double = l > 0 ? max(0, min(1, langs / l)) : 0
        return Skjermpunkt(x: a.x + t * dx, y: a.y + t * dy)
    }

    // ---------- løperen og veien tilbake ----------
    /// Sporet løperen skal følge tilbake. Prikkete der GPS-en var borte.
    private func veien(_ c: inout GraphicsContext) {
        guard q.vei.count > 1 else { return }
        if q.gaatt.count > 1 {
            var gammel = Path()
            let s = q.gaatt.map { q.u.punkt($0).cg }
            var sist = -1
            for i in 1..<s.count where !q.gaatt[i].hull && synes(s[i - 1], s[i]) {
                if sist != i - 1 { gammel.move(to: s[i - 1]) }
                gammel.addLine(to: s[i])
                sist = i
            }
            c.stroke(gammel, with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: q.u.b * 0.017, lineCap: .round, lineJoin: .round))
            c.stroke(gammel, with: .color(.blaa.opacity(0.55)), style: StrokeStyle(lineWidth: q.u.b * 0.009, lineCap: .round, lineJoin: .round))
        }
        var hel = Path(), prikket = Path()
        let s = q.vei.map { q.u.punkt($0).cg }
        var sist = -1
        for i in 1..<s.count where synes(s[i - 1], s[i]) {
            if q.vei[i - 1].hull && i > 1 {
                prikket.move(to: s[i - 1])
                prikket.addLine(to: s[i])
            } else {
                if sist != i - 1 { hel.move(to: s[i - 1]) }
                hel.addLine(to: s[i])
                sist = i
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

    /// Kan noe av streken mellom a og z være på skjermen? Et langt spor er nesten bare utenfor.
    private func synes(_ a: CGPoint, _ z: CGPoint) -> Bool {
        let luft = q.u.b * 0.05
        return max(a.x, z.x) > -luft && min(a.x, z.x) < q.u.b + luft && max(a.y, z.y) > -luft && min(a.y, z.y) < q.u.h + luft
    }

    /// Løperen: en blå prikk med ring så stor som GPS-en kan bomme. Er hun utenfor skjermen, står prikken i kanten på den siden hun er.
    private func meg(_ c: inout GraphicsContext, _ m: Maaling, _ strek: Double) {
        let u = q.u, b = u.b, h = u.h
        var s = u.punkt(m)
        let dx: Double = s.x - b / 2, dy: Double = s.y - h / 2
        let ut: Double = max(abs(dx) / (b * 0.42), abs(dy) / (h * 0.32))
        if ut > 1 { s = Skjermpunkt(x: b / 2 + dx / ut, y: h / 2 + dy / ut) }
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
    private func nordpunkt(_ r: Double, _ n: Double) -> Skjermpunkt {
        let u = q.u, b = u.b, h = u.h, felt: Double = h * 0.125, a: Double = -u.vinkel - Double.pi / 2
        let bred: Double = b / 2 - n * 1.4, hoy: Double = h / 2 - felt - n * 1.3
        let sideveis: Double = bred / max(1e-9, abs(cos(a))), oppned: Double = hoy / max(1e-9, abs(sin(a)))
        let t: Double = min(sideveis, oppned)
        var m = Skjermpunkt(x: b / 2 + cos(a) * t, y: h / 2 + sin(a) * t)
        let luft: Double = r + n * 2
        if abs(m.y - h / 2) > hoy - n && abs(m.x - b / 2) < luft { m.x = m.x < b / 2 ? b / 2 - luft : b / 2 + luft } // aldri oppå ringen
        if q.kryss && m.x < b * 0.35 && m.y < h * 0.24 { m = m.y < m.x ? Skjermpunkt(x: b * 0.35, y: m.y) : Skjermpunkt(x: m.x, y: h * 0.24) } // heller ikke bak krysset
        if m.x > b * 0.6 && m.y < h * 0.21 { m.y = h * 0.21 } // eller bak klokkeslettet
        if let k = q.knekk, k.insetBy(dx: -n, dy: -n).contains(m.cg) { m.y = k.midY > h / 2 ? k.minY - n * 1.3 : k.maxY + n * 1.3 } // eller bak «Streken knekker»
        return m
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
        let d = deler(rgb)
        self.init(.sRGB, red: d.r, green: d.g, blue: d.b)
    }
}

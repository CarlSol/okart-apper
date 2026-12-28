import KlokkeKjerne
import OkartRegler
import SwiftUI
import WatchKit

// Skjermene mens løpet går.

extension Klokke {
    /// Det kartet skal vise nå.
    var kartinnhold: Kartinnhold? {
        guard let u = utsnitt, let p = pakke else { return nil }
        let viser = skjerm == .her || skjerm == .tilbake
        return Kartinnhold(u: u, id: p.id, harKart: kartfil != nil, naa: nesteEllerSist, hele: serHele, streker: skjerm != .tilbake, plukk: plukk,
                           tatt: Set((lop?.tilstand.tatt ?? [:]).keys), meg: viser ? fersk : nil, vei: skjerm == .tilbake ? vei?.linje ?? [] : [], gaatt: skjerm == .tilbake ? gaatt : [], pil: skjerm == .tilbake ? pil : nil,
                           stor: kanFlytte || skjerm == .tilbake, kryss: skjerm == .kart || viser, knekk: knekkplass)
    }
}

/// Kartet med tiden øverst og neste post nederst. Mens løperen løper, gjør ikke skjermen noe når den blir trykket på: en regndråpe eller et erme skal ikke kunne ødelegge løpet.
/// Hjulet bytter bilde, og et drag mot venstre gir valgene.
struct Lop: View {
    @ObservedObject var k: Klokke
    @State private var hjul = 0.0
    @FocusState private var fokus: Bool
    @Environment(\.isLuminanceReduced) private var dempet

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let q = k.kartinnhold, let p = k.pakke, !dempet {
                Kart(p: p, k: k.kartfil, q: q).equatable()
                Felt(k: k, nede: k.nesteTekst, knekk: q.knekk.map { ($0, q.u.b) })
                if k.varsler {
                    GeometryReader { g in
                        let m = g.size.width / q.u.b, s = Visning.stilleplass(q.u.b, q.u.h, q.knekk)
                        TrykkForStille()
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(width: s.width * m, height: s.height * m)
                            .position(x: s.midX * m, y: s.midY * m)
                    }
                    .ignoresSafeArea()
                }
            } else if k.visning.rawValue >= Bildevalg.tider.rawValue && !dempet {
                Tidside(k: k, side: k.visning)
            } else {
                Tallene(k: k, dempet: dempet)
            }
        }
        .overlay(alignment: .bottom) { if k.varsler && (k.utsnitt == nil || dempet) { TrykkForStille().offset(y: -14) } }
        .contentShape(Rectangle())
        .onTapGesture { k.stille() } // gjør ingenting annet
        .gesture(DragGesture(minimumDistance: 20).onEnded { d in
            if d.translation.width < -35 && abs(d.translation.width) > 1.5 * abs(d.translation.height) { k.aapneValg() }
        })
        .focusable()
        .focused($fokus)
        .digitalCrownRotation($hjul, from: 0, through: Double(max(1, k.visninger.count - 1)), by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: hjul) { _, ny in
            let i = Int(ny.rounded()) // opp gir høyere tall, og det er neste side
            if k.visninger.indices.contains(i) { k.bla(til: k.visninger[i]) }
        }
        .onChange(of: k.visning) { still() }
        .onAppear { still(); fokus = true }
        .accessibilityAction(named: "Valg") { k.aapneValg() }
    }

    /// Hjulet følger med når appen selv bytter bilde, for eksempel etter en post.
    private func still() {
        let i = Double(k.visninger.firstIndex(of: k.visning) ?? 0)
        if hjul.rounded() != i { hjul = i }
    }
}

/// Svarte felt øverst og nederst på kartet. Klokka skriver selv hva klokka er oppe til høyre, så tiden på løpet står til venstre.
struct Felt: View {
    @ObservedObject var k: Klokke
    let nede: String
    var oppe: String?
    var kryss: (() -> Void)?
    var tykt = false
    var knekk: (plass: CGRect, b: Double)? // «Streken knekker», i skjermpunkter på en skjerm som er b bred

    var body: some View {
        GeometryReader { g in
            let b = g.size.width, h = g.size.height, felt = h * 0.125
            VStack(spacing: 0) {
                HStack {
                    if kryss == nil {
                        Text(k.gpsBorte ? "Dårlig GPS" : (oppe ?? Klokke.klokke(k.tid)))
                            .font(.system(size: felt * 0.72, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(k.gpsBorte ? Color.gul : .white)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                            .frame(maxWidth: b * 0.56, alignment: .leading)
                            .accessibilityIdentifier("tiden")
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, b * 0.1)
                .frame(height: felt)
                .background(.black)
                Spacer(minLength: 0)
                Text(nede)
                    .font(.system(size: felt * (tykt ? 0.85 : 0.78), weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, b * 0.13)
                    .frame(maxWidth: .infinity)
                    .frame(height: felt * (tykt ? 1.25 : 1))
                    .background(.black)
                    .accessibilityIdentifier("nede")
                    .accessibilityValue(k.visning.navn)
            }
            if let q = knekk {
                let m = b / q.b
                Text("Streken\nknekker")
                    .font(.system(size: b * 0.08, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.lys)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .frame(width: q.plass.width * m, height: q.plass.height * m)
                    .background(.black, in: RoundedRectangle(cornerRadius: 7))
                    .position(x: q.plass.midX * m, y: q.plass.midY * m)
                    .accessibilityLabel("Streken knekker")
                    .accessibilityIdentifier("knekker")
            }
        }
        .background(alignment: .topTrailing) { // på de største klokkene står klokkeslettet lavere enn feltet
            GeometryReader { g in
                UnevenRoundedRectangle(bottomLeadingRadius: 12).fill(.black)
                    .frame(width: g.size.width * 0.36, height: g.size.height * (g.size.height > 220 ? 0.165 : 0.125))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .ignoresSafeArea()
        .kryss(kryss)
    }
}

/// Bare tall. Også det som vises når armen er nede og skjermen er dempet.
struct Tallene: View {
    @ObservedObject var k: Klokke
    var dempet = false

    var body: some View {
        GeometryReader { g in
            let b = g.size.width, n = k.lop?.neste
            VStack(spacing: b * 0.015) {
                Text(Klokke.klokke(k.tid))
                    .font(.system(size: b * 0.25, weight: .heavy, design: .rounded).monospacedDigit())
                    .accessibilityIdentifier("tiden")
                Text(k.nesteTekst)
                    .font(.system(size: b * 0.15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.lys)
                    .accessibilityIdentifier("nede")
                    .accessibilityValue(k.visning.navn)
                if !dempet {
                    if k.knekker { Text("Streken knekker").font(.system(size: b * 0.09, weight: .bold, design: .rounded)).foregroundStyle(Color.lys).accessibilityIdentifier("knekker") }
                    if let n, !k.beskrivelse(n).isEmpty {
                        Text(k.beskrivelse(n)).font(.system(size: b * 0.085, design: .rounded)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    Text(k.gpsBorte ? "Dårlig GPS" : "\(k.plukk ? "Siden sist" : "Strekket"): \(Klokke.klokke(k.sidenSist))")
                        .font(.system(size: b * 0.09, weight: k.gpsBorte ? .bold : .regular, design: .rounded).monospacedDigit())
                        .foregroundStyle(k.gpsBorte ? Color.gul : .white)
                    Text("\(k.tatte) av \(Klokke.poster(k.pakke?.antallPoster ?? 0))").font(.system(size: b * 0.08, design: .rounded)).foregroundStyle(.secondary)
                }
            }
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 4)
    }
}

/// Hele skjermen i én farge. Den skal kunne leses i fart, med ett blikk.
struct Flate: View {
    @ObservedObject var k: Klokke

    var body: some View {
        let feil = k.skjerm == .feilpost, p = k.pakke
        GeometryReader { g in
            let b = g.size.width
            VStack(spacing: 0) {
                switch k.skjerm {
                case .framme:
                    Image(systemName: "checkmark.circle.fill").font(.system(size: b * 0.3))
                    linje("Framme", b * 0.17)
                    linje("ved \(k.veinavn)", b * 0.12)
                case .feilpost:
                    linje("Feil post", b * 0.14)
                    linje(p?.steder[k.post].slag == .maal ? "Mål" : "\(p?.steder[k.post].kode ?? 0)", b * 0.36)
                    linje("Du skal til \(k.postnavn(k.nesteEllerSist))", b * 0.115)
                default:
                    linje("Post", b * 0.14)
                    linje(k.plukk ? "\(p?.steder[k.post].kode ?? 0)" : "\(k.post)", b * 0.4)
                    linje(Klokke.klokke(k.strekktid), b * 0.16)
                    linje(k.lop?.neste.map { p?.steder[$0].slag == .maal ? "Løp til mål" : "Neste: \(k.postnavn($0))" } ?? "\(k.tatte) av \(p?.antallPoster ?? 0)", b * 0.105)
                }
                TrykkForStille(svart: true).opacity(k.varsler ? 1 : 0).padding(.top, b * 0.02)
            }
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea(edges: .bottom)
        .background((feil ? Color.gul : .groenn).ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { k.videre() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("flate")
    }

    private func linje(_ t: String, _ s: Double) -> some View {
        Text(t).font(.system(size: s, weight: .heavy, design: .rounded).monospacedDigit()).minimumScaleFactor(0.5).lineLimit(1)
    }
}

/// Står mens klokka rister og piper.
struct TrykkForStille: View {
    var svart = false

    var body: some View {
        Text("Trykk for stille")
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(svart ? Color.black : .white)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(svart ? Color.black.opacity(0.12) : Color.black, in: Capsule())
    }
}

/// Valgene under løpet. De som hjelper en som er usikker, står øverst.
struct Valgene: View {
    @ObservedObject var k: Klokke

    var body: some View {
        List {
            ForEach(k.valgene, id: \.self) { v in
                Button { k.velg(v) } label: {
                    Label { Text(k.navn(v)) } icon: { Image(systemName: ikon(v)).foregroundStyle(farge(v)) }
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                }
            }
        }
        .kryss { k.lukk() }
    }

    private func ikon(_ v: Valg) -> String {
        switch v {
        case .seKart: return "map.fill"
        case .tilbake: return "arrow.uturn.backward.circle.fill"
        case .ved: return "checkmark.circle.fill"
        case .her: return "location.circle.fill"
        case .hopp: return "arrow.right.to.line.circle.fill"
        case .avslutt: return "stop.circle.fill"
        }
    }

    private func farge(_ v: Valg) -> Color {
        switch v {
        case .avslutt: return .red
        case .hopp: return .gul
        default: return .groenn
        }
    }
}

/// I postplukk: hvilken post er det løperen er ved?
struct Hvilken: View {
    @ObservedObject var k: Klokke

    var body: some View {
        List {
            Text("Hvilken post?").font(.system(.headline, design: .rounded)).listRowBackground(Color.clear)
            ForEach(k.hvilke, id: \.self) { i in
                Button { k.vedPost(i) } label: {
                    VStack(alignment: .leading) {
                        Text(k.postnavn(i)).font(.system(.title2, design: .rounded, weight: .bold))
                        Text(k.beskrivelse(i)).font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                }
            }
        }
        .kryss { k.lukk() }
    }
}

struct Bekreft: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Spor(k.sporsmaal?.tittel ?? "")
            Text(k.sporsmaal?.tekst ?? "")
            HStack(spacing: 6) {
                Knapp(tekst: "Nei", farge: Color(white: 0.3)) { k.nei() }
                Knapp(tekst: "Ja", farge: .groenn, svart: true) { k.ja() }
            }
        }
    }
}

struct Videre: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Stor("Løpet går videre")
            Text("Appen hadde stoppet. Postene du har tatt, er her fortsatt.")
            Knapp(tekst: "Til kartet", farge: .groenn, svart: true) { k.videre() }
        }
    }
}

// ---------- når løperen lurer på hvor hun er ----------
/// Kartet løperen kan zoome med hjulet og flytte med fingeren. «Her er jeg» er det samme kartet med løperen på.
struct SeKart: View {
    @ObservedObject var k: Klokke
    @State private var hjul = 0.0
    @State private var sist = CGSize.zero
    @State private var hjelp = true
    @FocusState private var fokus: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let q = k.kartinnhold, let p = k.pakke, k.skjerm == .kart || q.meg != nil {
                let g = Visning.grenser(p, k.bredde, k.hoyde)
                Kart(p: p, k: k.kartfil, q: q).equatable()
                Felt(k: k, nede: hjelp && k.kanFlytte ? "Vri hjulet, dra kartet" : (k.skjerm == .kart ? k.nesteTekst : (k.herUte ? "Utenfor kartet" : "Her er du")), kryss: { k.lukk() })
                    .allowsHitTesting(true)
                Color.clear
                    .contentShape(Rectangle())
                    .padding(.top, 34)
                    .gesture(DragGesture(minimumDistance: 1).onChanged { d in
                        let s = WKInterfaceDevice.current().screenScale
                        k.flytt((d.translation.width - sist.width) * s, (d.translation.height - sist.height) * s)
                        sist = d.translation
                        hjelp = false
                    }.onEnded { _ in sist = .zero })
                    .focusable()
                    .focused($fokus)
                    .digitalCrownRotation($hjul, from: log2(g.lowerBound), through: log2(g.upperBound), sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: false)
                    .onChange(of: hjul) { _, ny in
                        guard let u = k.utsnitt, abs(log2(u.skala) - ny) > 0.005 else { return }
                        k.zoom(til: exp2(ny)) // opp er nærmere
                        hjelp = false
                    }
                    .onAppear {
                        hjul = log2(q.u.skala)
                        fokus = true
                    }
                    .accessibilityElement()
                    .accessibilityLabel("Kartet kan flyttes")
                    .accessibilityIdentifier("flytt")
                    .accessibilityValue(String(format: "%.0f %.0f %.2f", q.u.x, q.u.y, q.u.skala))
            } else {
                Side(kryss: { k.lukk() }) {
                    Stor("Klokka vet ikke hvor du er nå")
                    Text("Gå ut i det fri, og vent litt.")
                }
            }
        }
    }
}

/// Hvor vil løperen tilbake til? Det korteste står først.
struct HvorTil: View {
    @ObservedObject var k: Klokke

    var body: some View {
        if k.tilbakevalg.isEmpty {
            Side(kryss: { k.lukk() }) {
                Stor("Du har ikke gått langt ennå")
                Text("Klokka kan vise veien tilbake når du har gått litt til.")
            }
        } else {
            List {
                Text("Hvor vil du?").font(.system(.headline, design: .rounded)).listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 0))
                ForEach(k.tilbakevalg, id: \.plass) { v in
                    Button { k.folgTilbake(v) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(navn(v.maal)).font(.system(.title3, design: .rounded, weight: .bold))
                            Text("\(rundt(v.meter)) å gå").font(.system(.body, design: .rounded)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    }
                }
                Text("Vri hjulet når du går, så ser du hele veien.").listRowBackground(Color.clear)
                Text("Gå bare der du gikk før. Se opp for stup, vann og veier.").listRowBackground(Color.clear)
            }
            .kryss { k.lukk() }
        }
    }

    private func navn(_ m: Maal) -> String {
        switch m {
        case .post(let i): return "Post \(k.postnavn(i))"
        case .loypa: return "Løypa"
        case .start: return "Start"
        }
    }
}

func rundt(_ m: Double) -> String {
    return m < 100 ? "\(Int((m / 10).rounded(.up)) * 10)\u{A0}meter" : "\(Int((m / 50).rounded(.up)) * 50)\u{A0}meter"
}

/// Veien tilbake: løperens eget spor, med en stor pil dit hun skal gå.
struct Tilbake: View {
    @ObservedObject var k: Klokke
    @State private var hjul = 1.0
    @FocusState private var fokus: Bool
    @Environment(\.isLuminanceReduced) private var dempet

    var body: some View {
        if let q = k.kartinnhold, let p = k.pakke, let v = k.vei {
            ZStack {
                if dempet { Color.black.ignoresSafeArea() } else { Kart(p: p, k: k.kartfil, q: q).equatable().accessibilityValue(k.heleVeien ? "hele veien" : "nær") }
                Felt(k: k, nede: melding(v), kryss: { k.lukk() }, tykt: true)
            }
            .focusable()
            .focused($fokus)
            .digitalCrownRotation($hjul, from: 0, through: 1, by: 1, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: hjul) { _, ny in k.visHeleVeien(ny < 0.5) } // opp er nærmere, som på kartet
            .onAppear { hjul = k.heleVeien ? 0 : 1; fokus = true }
        }
    }

    private func melding(_ v: Veien) -> String {
        if k.fersk == nil { return "Venter på GPS" }
        if v.feilVei { return "Feil vei. Snu!" }
        if v.hullForan { return "Se deg for her" }
        return "\(rundt(v.igjen)) igjen"
    }
}

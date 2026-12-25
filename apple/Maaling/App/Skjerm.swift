import SwiftUI

/// Den eneste skjermen: hva du skal gjøre, hvor langt målingen er kommet, og svaret.
struct Skjerm: View {
    @ObservedObject var maaling: Maaling
    @Environment(\.scenePhase) private var synes
    @Environment(\.openURL) private var aapne
    @State private var maaRettes: [String] = []
    @State private var forklarer = false
    @State private var stopper = false
    @State private var lyd: Lyd?
    @State private var rist: Rist?

    var body: some View {
        ScrollViewReader { rulle in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch maaling.fase {
                    case .start: start
                    case .leter: leter
                    case .gaar(let m): gaar(m)
                    case .spor: spor
                    case .svar: svar
                    }
                }
                .frame(maxWidth: 600, alignment: .leading)
                .padding(20)
                .frame(maxWidth: .infinity)
                Color.clear.frame(height: 1).id("bunn")
            }
            .id(hvilken) // en ny skjerm begynner øverst
            .task { if Prove.har("bunn") { try? await Task.sleep(nanoseconds: 700_000_000); rulle.scrollTo("bunn", anchor: .bottom) } }
        }
        .safeAreaInset(edge: .top, spacing: 0) { Color.bakgrunn.frame(height: 0).background(Color.bakgrunn, ignoresSafeAreaEdges: .top) } // teksten skal ikke gli under klokka
        .safeAreaInset(edge: .bottom) { hovedknapp } // den viktigste knappen står alltid nederst, så ingen må rulle for å finne den
        .background(Color.bakgrunn.ignoresSafeArea())
        .foregroundColor(.tekst)
        .tint(.hoved)
        .onAppear(perform: se)
        .onChange(of: synes) { _ in se() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in se() }
        .alert("Nå spør telefonen om to ting", isPresented: $forklarer) {
            Button("Greit") { maaling.start() }
        } message: {
            Text("Først om appen får vite hvor du er. Velg «Tillat mens appen er i bruk». Står det «Nøyaktig: av», trykker du på det først. Stedet blir på telefonen og lagres ikke.\n\nSå om varslinger. Velg «Tillat», så prøver vi også om telefonen rister av et varsel.")
        }
        .alert("Vil du stoppe målingen?", isPresented: $stopper) {
            Button("Stopp", role: .destructive) { maaling.avbryt() }
            Button("Fortsett", role: .cancel) {}
        } message: { Text("Da får du ikke noe svar.") }
    }

    private var hvilken: Int {
        switch maaling.fase { case .start: 0; case .leter: 1; case .gaar: 2; case .spor: 3; case .svar: 4 }
    }

    private func se() { maaRettes = maaling.fase == .start && Prove.verdi("vis") == nil ? Telefon.maaRettes : [] }

    @ViewBuilder private var hovedknapp: some View {
        switch maaling.fase {
        case .start:
            nederst { Button("Start måling") { maaling.harSpurt ? maaling.start() : (forklarer = true) } }
        case .svar:
            nederst { ShareLink("Del rapporten", item: maaling.rapporten) }
        default: EmptyView()
        }
    }

    private func nederst<V: View>(@ViewBuilder _ knapp: () -> V) -> some View {
        knapp().buttonStyle(Knapp(hoved: true)).padding(.horizontal, 20).padding(.vertical, 10).frame(maxWidth: 640).frame(maxWidth: .infinity).background(Color.bakgrunn)
    }

    // ---------- skjermene ----------
    @ViewBuilder private var start: some View {
        overskrift("Kan telefonen følge deg med skjermen av?")
        Text("Gå en time med telefonen i lomma, så får du svaret. O-kart trenger å vite det for å pipe når du er ved en post.")
        if maaling.manglerLov {
            Kort(tittel: "Appen får ikke vite nøyaktig hvor du er", farge: .nei) {
                Text("Trykk på knappen under. Trykk på «Posisjon». Velg «Mens appen er i bruk», og slå på «Nøyaktig posisjon».")
            }
            Button("Åpne innstillingene") { if let u = URL(string: UIApplication.openSettingsURLString) { aapne(u) } }.buttonStyle(Knapp())
        }
        if !maaRettes.isEmpty {
            Kort(tittel: "Rett dette først", farge: .usikker) { ForEach(maaRettes, id: \.self) { Text($0) } }
        }
        Kort(tittel: "Slik gjør du") {
            steg(1, "Gå ut, og trykk «Start måling».")
            steg(2, "Vent til du hører ett langt pip.")
            steg(3, "Lås telefonen med knappen på siden, og legg den i lomma. Gå en tur i en time.")
            steg(4, "Hvert femte minutt piper og rister den to ganger. Tell pipene. Det skal bli 12.")
            steg(5, "Merk deg om den rister hele tiden, eller bare i den første eller siste halvtimen. Vi prøver to måter.")
            steg(6, "Når du hører fire pip oppover, er timen over. Åpne denne appen igjen.")
        }
        Button("Prøv signalet") { maaling.signal.spill(.post, .app) }.buttonStyle(Knapp())
        Text("Du kan høre på musikk og bruke strømsparing. Ikke lad telefonen, og ikke sveip bort appen.")
        dempet("Appen har ikke tilgang til nettet og sender ingenting. Hvor du går, blir ikke lagret.")
    }

    @ViewBuilder private var leter: some View {
        overskrift("Finner ut hvor du er …")
        Text("Stå ute med fri sikt til himmelen. Det kan ta et minutt eller to.")
        Text("Når du hører ett langt pip, kan du låse telefonen og legge den i lomma.")
        stoppknapp
    }

    @ViewBuilder private func gaar(_ m: Int) -> some View {
        overskrift("Målingen er i gang")
        Text("Lås telefonen nå, og legg den i lomma. Gå en tur.")
        Kort(tittel: "\(m) av \(maaling.minutterTotalt) minutter") {
            Text("Hvert femte minutt piper og rister telefonen to ganger. Tell pipene, og merk deg når den rister.")
            Text("Ikke lad telefonen, og ikke sveip bort appen.")
        }
        stoppknapp
        dempet("Det blå merket øverst på skjermen viser at appen følger deg. Det forsvinner når målingen er ferdig.")
    }

    private var stoppknapp: some View { Button("Stopp målingen") { stopper = true }.buttonStyle(Knapp()) }

    @ViewBuilder private var spor: some View {
        overskrift("Timen er over. To spørsmål:")
        valg("Hørte du pipene? Det var \(maaling.tall.signalerPlanlagt).", Lyd.allCases, $lyd)
        // Uten lov til varsler er det bare én måte å riste på
        valg("Når kjente du at telefonen ristet?", Rist.allCases.filter { maaling.tall.ristetVarsel > 0 || ($0 != .forst && $0 != .sist) }, $rist)
    }

    @ViewBuilder private func valg<V: RawRepresentable & Hashable>(_ sporsmal: String, _ svar: [V], _ valgt: Binding<V?>) -> some View where V.RawValue == String {
        Text(sporsmal).font(.title3.bold()).padding(.top, 4).accessibilityAddTraits(.isHeader)
        VStack(spacing: 8) {
            ForEach(svar, id: \.self) { v in
                Button(v.rawValue) {
                    valgt.wrappedValue = v
                    guard let lyd, let rist else { return }
                    maaling.svar(lyd, rist)
                    self.lyd = nil
                    self.rist = nil
                }
                .buttonStyle(Knapp(hoved: valgt.wrappedValue == v))
                .accessibilityAddTraits(valgt.wrappedValue == v ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var svar: some View {
        let d = maaling.dommen
        VStack(alignment: .leading, spacing: 8) {
            dempet("Kan telefonen følge deg med skjermen av?")
            Text(d.svar.rawValue).font(.system(.largeTitle).weight(.heavy)).foregroundColor(d.svar == .ja ? .ja : d.svar == .nei ? .nei : .usikker).accessibilityAddTraits(.isHeader).accessibilityIdentifier("svar")
            Text(d.hvorfor).font(.title3)
            if !d.videre.isEmpty { Text(d.videre) }
        }
        Kort(tittel: "Dette skjedde") { tabell(rader(maaling.tall)) }
        Kort(tittel: "Telefonen din") { tabell(Telefon.rader) }
        Button("Mål en gang til") { maaling.paaNytt(); se() }.buttonStyle(Knapp())
        dempet("Stedet er ikke med i rapporten. Appen sender ingenting selv.")
    }

    // ---------- byggeklosser ----------
    private func overskrift(_ s: String) -> some View { Text(s).font(.title.bold()).accessibilityAddTraits(.isHeader) }
    private func dempet(_ s: String) -> some View { Text(s).font(.subheadline).foregroundColor(.dempet) }

    private func steg(_ nr: Int, _ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(nr).").bold(); Text(s) }.accessibilityElement(children: .combine)
    }

    private func tabell(_ r: [Rad]) -> some View {
        ForEach(r, id: \.hva) { q in
            VStack(alignment: .leading, spacing: 2) {
                Text(q.hva).font(.subheadline).foregroundColor(.dempet)
                Text(q.svar)
            }.accessibilityElement(children: .combine)
        }
    }
}

struct Kort<V: View>: View {
    let tittel: String
    var farge = Color.tekst
    @ViewBuilder let innhold: V

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tittel).font(.headline).foregroundColor(farge).accessibilityAddTraits(.isHeader)
            innhold
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.kort, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.dempet.opacity(0.25)))
    }
}

struct Knapp: ButtonStyle {
    var hoved = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: hoved ? 44 : 36)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundColor(hoved ? .paaHoved : .hoved)
            .background(hoved ? Color.hoved : Color.kort, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.hoved, lineWidth: hoved ? 0 : 1))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// De samme fargene som i måleappen for Android, lyse og mørke.
extension Color {
    private static func par(_ lys: Int, _ morkt: Int) -> Color {
        func farge(_ h: Int) -> UIColor { UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? farge(morkt) : farge(lys) })
    }

    static let bakgrunn = par(0xFAFAF7, 0x121212), kort = par(0xFFFFFF, 0x1F1F1F), tekst = par(0x1B1B1B, 0xF1F1F1), dempet = par(0x555555, 0xBDBDBD)
    static let hoved = par(0x00695C, 0x4DB6AC), paaHoved = par(0xFFFFFF, 0x10201E)
    static let ja = par(0x1B5E20, 0xA5D6A7), nei = par(0xB3261E, 0xF2B8B5), usikker = par(0x7A4F00, 0xFFCC80)
}

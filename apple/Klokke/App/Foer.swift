import KlokkeKjerne
import OkartRegler
import SwiftUI

// Skjermene før løpet.

struct Meny: View {
    @ObservedObject var k: Klokke

    var body: some View {
        List {
            Knapp(tekst: "Hent løype", ikon: "arrow.down.circle.fill") { k.hentTall() }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            ForEach(k.loyper, id: \.id) { l in
                Button { k.apne(l.id) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(l.navn).font(.system(.title3, design: .rounded, weight: .bold))
                        Text(l.kart).font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                }
                .swipeActions { Button(role: .destructive) { k.slettLoype(l.id) } label: { Label("Slett", systemImage: "trash") } }
            }
            if k.pakke != nil { Button("Om kartet") { k.omKartet() } }
            Button("Lyd og risting") { k.varsling() }
            Button("Velg sider") { k.sider() }
            Button("Om O-kart") { k.omAppen() }
        }
        .font(.system(.body, design: .rounded))
    }
}

/// Hvem som har laget den, og hva som skjer med posisjonen. Lenken til personvern må finnes i appen.
struct OmAppen: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side(kryss: { k.lukk() }, tittel: "Om O-kart") {
            Text("Laget med O-map maker av Sondre Strømberg.")
            Text("Hvor du løper, og tidene dine, blir på klokka. Vi får dem ikke.")
            Text("Turen lagres i Trening bare når du sier ja. Mens du løper, lagrer klokka puls i Helse, som den alltid gjør.")
            Text("Tallet på klokka sendes til O-kart, så løypa finner fram.")
            Text("Les mer om personvern:\nomap.stromberg.no/personvern").font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary)
            Text("Utgave \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")").font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary)
        }
    }
}

struct Venter: View {
    let tekst: String
    @ObservedObject var k: Klokke

    var body: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(tekst).font(.system(.title3, design: .rounded, weight: .semibold))
        }
    }
}

/// De fire sifrene løperen, eller treneren, skriver på en telefon.
struct Tallet: View {
    @ObservedObject var k: Klokke

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Text("Skriv tallet på løypesiden på en telefon")
                    .font(.system(size: g.size.width * 0.088, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(k.tall)
                    .font(.system(size: g.size.width * 0.36, weight: .heavy, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .accessibilityIdentifier("tallet")
                Spacer(minLength: 0)
                Text(k.borte ? "Får ikke kontakt. Prøver igjen." : "Gjelder i \(Klokke.klokke(k.tallUt - k.naa))")
                    .font(.system(size: g.size.width * 0.08, weight: .medium, design: .rounded))
                    .foregroundStyle(k.borte ? Color.gul : .secondary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .kryss { k.lukk() }
    }
}

struct Stopp: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundStyle(Color.gul)
            Text(k.tekst).font(.system(.title3, design: .rounded, weight: .semibold)).accessibilityIdentifier("stopp-tekst")
            Knapp(tekst: k.igjen == .tall ? "Nytt tall" : "Greit") { k.proevIgjen() }
            if k.igjen == .tall { Knapp(tekst: "Tilbake", farge: Color(white: 0.25)) { k.lukk() } }
        }
    }
}

struct Faatt: View {
    @ObservedObject var k: Klokke

    var body: some View {
        if let p = k.pakke {
            Side {
                Stor(p.navn)
                Text(p.kart).foregroundStyle(.secondary)
                Text(Klokke.poster(p.antallPoster) + (p.km.map { ", " + $0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "nb_NO"))) + "\u{A0}km" } ?? ""))
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                Knapp(tekst: p.bilder.isEmpty ? "Bruk løypa" : "Hent kartet", farge: .groenn, svart: true) { k.taImot() }
                Knapp(tekst: "Ikke denne", farge: Color(white: 0.25)) { k.lukk() }
            }
        }
    }
}

struct Henter: View {
    @ObservedObject var k: Klokke

    var body: some View {
        if k.kartStopp.isEmpty {
            VStack(spacing: 12) {
                ProgressView().controlSize(.large)
                Text("Henter kartet").font(.system(.title3, design: .rounded, weight: .bold))
                Text(k.pakke?.kreditering ?? "").font(.system(.caption, design: .rounded)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 6)
        } else {
            Side(kryss: { k.lukk() }) {
                Text(k.kartStopp).font(.system(.title3, design: .rounded, weight: .semibold))
                Knapp(tekst: k.kartBorte ? "Nytt tall" : "Prøv igjen") { if k.kartBorte { k.hentTall() } else { k.hentKart() } }
            }
        }
    }
}

/// Det som må leses før start: farene, hvem som har laget kartet, og hvor kartdataene kommer fra.
struct SeDegFor: View {
    @ObservedObject var k: Klokke

    var body: some View {
        if let p = k.pakke {
            Side(kryss: { k.lukk() }) {
                VStack(spacing: 2) {
                    Text("Se deg for!").font(.system(.title2, design: .rounded, weight: .heavy))
                    Text("Se på skogen, ikke på klokka.").font(.system(.headline, design: .rounded))
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
                .background(Color.gul, in: RoundedRectangle(cornerRadius: 14))
                if let t = p.omKnekk { Text(t).bold().foregroundStyle(Color.lys).accessibilityIdentifier("om-knekk") }
                Text(p.pass)
                Knapp(tekst: "Jeg har lest det", farge: .groenn, svart: true) { k.lest() }
                ForEach(p.om, id: \.self) { Text($0).font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary) }
            }
        }
    }
}

/// Vises bare første gang, før klokka spør om posisjon og Helse.
struct Lov: View {
    @ObservedObject var k: Klokke
    @State private var spoer = false

    var body: some View {
        Side {
            Stor("Nå spør klokka om to ting")
            Text("Si ja til begge.").font(.system(.title3, design: .rounded, weight: .semibold))
            Text("Da ser den når du er ved en post, og den rister selv om armen er nede.")
            Knapp(tekst: "Greit", farge: .groenn, svart: true) {
                spoer = true
                k.spoer()
            }
            .disabled(spoer)
            Text("Er du usikker? Spør en voksen.").bold()
            Text("Først: rull ned, og trykk «Tillat mens appen er i bruk».\nSå: trykk «Se gjennom», slå på «Alle forespurte data», og trykk «Ferdig» nederst.").foregroundStyle(.secondary)
        }
    }
}

struct Klar: View {
    @ObservedObject var k: Klokke

    var body: some View {
        if let p = k.pakke {
            let s = k.fersk, god = (s?.feil ?? 99) <= 12
            Side(kryss: { k.lukk() }, tittel: p.navn) {
                if k.hinder == .posisjonNei || k.hinder == .upresis {
                    Stor("Klokka får ikke se hvor du er")
                    Text(k.hinder == .upresis ? "Åpne Innstillinger, Personvern og sikkerhet, Stedstjenester og O-kart. Slå på «Nøyaktig posisjon»." : "Åpne Innstillinger, Personvern og sikkerhet, Stedstjenester og O-kart. Velg «Når appen er i bruk».")
                    Text("Spør en voksen hvis du trenger hjelp.").foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 8) {
                        Circle().fill(s == nil ? .red : (god ? Color.groenn : .gul)).frame(width: 16, height: 16)
                        Text(s == nil ? "Finner GPS …" : (god ? "GPS: god" : "GPS: brukbar"))
                    }
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("gps")
                    Text(s.map { hypot($0.x - p.steder[0].x, $0.y - p.steder[0].y) > 40 + 1.6 * $0.feil ? "Gå til start." : "Du er ved start." } ?? "Stå stille ute, uten tak over deg.")
                    Knapp(tekst: "Løp!", ikon: "figure.run", farge: s == nil ? Color(white: 0.3) : .groenn, svart: s != nil) { k.begynn() }
                        .disabled(s == nil)
                    if k.manglerKart { Text(k.kartStopp.isEmpty ? "Henter kartet …" : "Kartet mangler. Bruk papirkartet.").bold().foregroundStyle(Color.gul) }
                    if !p.synfart { Text("Ikke synfart").bold().foregroundStyle(Color.gul) }
                    if k.hinder == .helseHenger { Text("Slå klokka av og på før du løper. Ellers kan det bli stille når armen er nede.").foregroundStyle(Color.gul).accessibilityIdentifier("helse-henger") }
                    if k.hinder == .helseNei { Text("Klokka har ikke lov til å bruke Helse. Da kan den sovne når armen er nede. Se på den ofte.").foregroundStyle(Color.gul) }
                    if Volum.naa < 0.7 && !k.rolig { Text("Lyden er lav. Skru den opp under «Lyd og risting».").bold().foregroundStyle(Color.gul) }
                    Text(k.rolig ? "Klokka rister rolig." : "Klokka rister kraftigst når «Tydelig» er på: Innstillinger, «Lyd og følbar respons».")
                    Knapp(tekst: "Lyd og risting", ikon: "bell.fill", farge: Color(white: 0.25)) { k.varsling() }
                    Text("Mens du løper:\nVri hjulet for å bytte side.\nDra mot venstre for hjelp.").foregroundStyle(.secondary)
                    Knapp(tekst: "Velg sider", ikon: "rectangle.stack.fill", farge: Color(white: 0.25)) { k.sider() }
                    if let t = k.slaattAv { Text(t).foregroundStyle(.secondary) }
                    Text(p.kreditering).font(.system(.caption2, design: .rounded)).foregroundStyle(.secondary)
                }
            }
        }
    }
}

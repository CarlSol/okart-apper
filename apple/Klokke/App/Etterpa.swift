import KlokkeKjerne
import SwiftUI

// Skjermene etter løpet.

struct Resultat: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Text(k.iMaal ? "I mål!" : "Ferdig").font(.system(.title2, design: .rounded, weight: .heavy)).foregroundStyle(Color.groenn)
            Text(Klokke.klokke(k.tid)).font(.system(size: 46, weight: .heavy, design: .rounded).monospacedDigit()).minimumScaleFactor(0.5).lineLimit(1).accessibilityIdentifier("tiden")
            Text("\(k.tatte) av \(Klokke.poster(k.pakke?.antallPoster ?? 0))").font(.system(.title3, design: .rounded, weight: .bold)).accessibilityIdentifier("tatte")
            Knapp(tekst: "Videre", farge: .groenn, svart: true) { k.ferdigLest() }
            Strekkene(k: k)
        }
    }
}

struct Lagre: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side(kryss: { k.lukk() }) {
            Spor("Lagre turen?")
            Knapp(tekst: "Ja, i Trening", farge: .groenn, svart: true) { k.lagreTuren() }
            Knapp(tekst: "Nei", farge: Color(white: 0.3)) { k.ikkeLagre() }
            Knapp(tekst: "Vis veien tilbake", ikon: "arrow.uturn.backward", farge: .blaa) { k.tilbake() }
        }
    }
}

/// Tiden for hvert strekk.
struct Strekkene: View {
    @ObservedObject var k: Klokke

    var body: some View {
        VStack(spacing: 6) {
            ForEach(k.rader, id: \.i) { r in
                HStack {
                    Text(r.navn).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(Color.lys)
                    Spacer()
                    Text(r.tid).font(.system(r.tatt ? .title3 : .body, design: .rounded).monospacedDigit()).foregroundStyle(r.tatt ? .white : .secondary)
                }
            }
        }
        .padding(.horizontal, 8)
        ForEach(k.merknader, id: \.self) { Text($0).font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary) }
    }
}

/// Tiden og postene øverst, så løperen ser dem uansett hva Helse svarer.
struct Kort: View {
    @ObservedObject var k: Klokke

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Klokke.klokke(k.tid)).font(.system(.title2, design: .rounded, weight: .heavy).monospacedDigit()).accessibilityIdentifier("tiden")
            Text("\(k.tatte) av \(Klokke.poster(k.pakke?.antallPoster ?? 0))").font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(.secondary).accessibilityIdentifier("tatte")
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

struct Lagrer: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Kort(k: k)
            HStack(spacing: 8) {
                ProgressView().frame(width: 24, height: 24)
                Text("Lagrer i Trening …")
            }
            Strekkene(k: k)
        }
    }
}

struct LagretTur: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Kort(k: k)
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.groenn)
                Text("Lagret i Trening")
            }
            .font(.system(.title3, design: .rounded, weight: .bold))
            Knapp(tekst: "Ferdig", farge: .groenn, svart: true) { k.meny() }
            Strekkene(k: k)
        }
    }
}

struct IkkeLagret: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Kort(k: k)
            Text("Turen er ikke lagret i Trening ennå").font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Color.gul).fixedSize(horizontal: false, vertical: true)
            Knapp(tekst: "Prøv igjen", farge: .groenn, svart: true) { k.lagreTuren() }
            Knapp(tekst: "Hopp over", farge: Color(white: 0.3)) { k.ikkeLagre() }
            if k.slaaAvOgPaa { Text("Slå klokka av og på, og åpne O-kart igjen. Turen ligger her fortsatt.").font(.system(.body, design: .rounded)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("av-og-paa") }
            if k.ikkeLov { Text("O-kart må få lov til å lagre. Det slås på i Innstillinger på klokka, under Helse.").font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary) }
            Knapp(tekst: "Vis veien tilbake", ikon: "arrow.uturn.backward", farge: .blaa) { k.tilbake() }
            Strekkene(k: k)
        }
    }
}

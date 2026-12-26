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

struct LagretTur: View {
    @ObservedObject var k: Klokke

    var body: some View {
        Side {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(Color.groenn)
            Stor("Lagret")
            Text("Turen ligger i Trening.")
            Knapp(tekst: "Ferdig", farge: .groenn, svart: true) { k.meny() }
        }
    }
}

import KlokkeKjerne
import SwiftUI

/// Sidene med tider under løpet. Få og store tall, så de kan leses i fart.
struct Tidside: View {
    @ObservedObject var k: Klokke
    let side: Bildevalg

    var body: some View {
        GeometryReader { g in
            let b = g.size.width
            if let t = k.tider {
                VStack(alignment: .leading, spacing: 0) {
                    Text(side.navn).font(.system(size: b * 0.095, weight: .bold, design: .rounded)).foregroundStyle(Color.lys).padding(.bottom, 2)
                    switch side {
                    case .tider:
                        rad("Hele løpet", Klokke.klokke(t.total), b)
                        rad("Strekket", Klokke.klokke(t.strekket), b)
                        rad("Klokka er", klokkeslett(k.naa), b)
                    case .snitt:
                        rad("Hele løpet", Tider.tekst(t.perKm), b, "/km")
                        rad("Strekket", Tider.tekst(t.strekketPerKm), b, "/km")
                        rad("Nå", Tider.tekst(t.naaPerKm), b, "/km")
                        rad("Per post", Tider.tekst(t.perPost), b)
                    case .imaal:
                        if let m = t.maal {
                            rad("Omtrent", klokkeslett(k.naa - t.total + m + 30_000), b)
                            rad("Etter", Tider.omtrent(m), b)
                        } else { Text("Kommer etter to poster.").font(.system(size: b * 0.08, design: .rounded)).foregroundStyle(.secondary) }
                        rad("Igjen", Klokke.poster(t.posterIgjen), b)
                        if let m = t.meterIgjen { rad("Luftlinje", Tider.langt(m), b) }
                    case .siste:
                        if t.siste.isEmpty { Text("Kommer når du har tatt en post.").font(.system(size: b * 0.09, design: .rounded)).foregroundStyle(.secondary) }
                        if t.forsinket > 0 { Text("Omtrent \(Klokke.klokke(t.forsinket)) mer enn vanlig").font(.system(size: b * 0.08, weight: .bold, design: .rounded)).foregroundStyle(Color.gul) }
                        ForEach(t.siste.prefix(t.forsinket > 0 ? 3 : 4), id: \.i) { r in rad("Post \(r.navn)", r.tid, b) }
                    default:
                        rad("Løpt", Tider.langt(t.lengde), b)
                        if k.puls { rad("Puls", k.pulsNaa.map { "\($0)" } ?? "–", b) }
                    }
                    Spacer(minLength: 0)
                    Text(k.gpsBorte ? "Dårlig GPS" : "Neste: \(k.nesteTekst)")
                        .font(.system(size: b * 0.085, weight: .bold, design: .rounded))
                        .foregroundStyle(k.gpsBorte ? Color.gul : .secondary)
                        .frame(maxWidth: .infinity)
                }
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("side-\(side)")
    }

    private func klokkeslett(_ ms: Int64) -> String {
        return Date(ms: ms).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "nb_NO")))
    }

    private func rad(_ navn: String, _ tall: String, _ b: Double, _ enhet: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(navn).font(.system(size: b * 0.095, design: .rounded)).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(tall).font(.system(size: b * 0.155, weight: .heavy, design: .rounded).monospacedDigit())
            if !enhet.isEmpty { Text(enhet).font(.system(size: b * 0.07, design: .rounded)).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .combine)
    }
}

extension Bildevalg {
    var navn: String {
        switch self {
        case .strekket: return "Strekket"
        case .posten: return "Posten"
        case .hele: return "Hele løypa"
        case .tall: return "Neste post"
        case .tider: return "Tider"
        case .snitt: return "Snitt"
        case .imaal: return "I mål"
        case .siste: return "Siste strekk"
        case .lengde: return "Lengde"
        }
    }
}

/// Løperen velger hvilke sider hjulet blar mellom.
struct Sidene: View {
    @ObservedObject var k: Klokke

    var body: some View {
        List {
            Text("Velg sider").font(.system(.headline, design: .rounded)).listRowBackground(Color.clear)
            Text("Vri hjulet for å bytte side når du løper. Kartet er alltid med.").foregroundStyle(.secondary).listRowBackground(Color.clear)
            ForEach(Bildevalg.allCases.filter { $0 != .strekket }, id: \.self) { v in
                Toggle(v.navn, isOn: Binding(get: { k.erMed(v) }, set: { k.setMed(v, $0) })).frame(minHeight: 44)
            }
            Toggle("Puls", isOn: Binding(get: { k.puls }, set: { k.puls = $0 })).frame(minHeight: 44)
            Text("Pulsen står på siden «Lengde». Klokka spør om lov først, og pulsen blir på klokka.").font(.system(.footnote, design: .rounded)).foregroundStyle(.secondary).listRowBackground(Color.clear)
        }
        .font(.system(.title3, design: .rounded))
        .tint(.groenn)
        .kryss { k.lukk() }
    }
}

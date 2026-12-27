import KlokkeKjerne
import OkartRegler
import SwiftUI

/// Velger skjermen. Alt den viser, står i Klokke.
struct Rot: View {
    @ObservedObject var motor: Motor

    var body: some View {
        let k = motor.klokke!
        ZStack {
            Color.black.ignoresSafeArea()
            switch k.skjerm {
            case .meny: Meny(k: k)
            case .omAppen: OmAppen(k: k)
            case .varsling: Varslingen(k: k)
            case .sider: Sidene(k: k)
            case .venter: Venter(tekst: "Henter et tall …", k: k)
            case .tall: Tallet(k: k)
            case .stopp: Stopp(k: k)
            case .faatt: Faatt(k: k)
            case .henter: Henter(k: k)
            case .sedeg: SeDegFor(k: k)
            case .lov: Lov(k: k)
            case .klar: Klar(k: k)
            case .lop: Lop(k: k)
            case .valg: Valgene(k: k)
            case .hvilken: Hvilken(k: k)
            case .bekreft: Bekreft(k: k)
            case .tatt, .feilpost, .framme: Flate(k: k)
            case .her, .kart: SeKart(k: k)
            case .hvorTil: HvorTil(k: k)
            case .tilbake: Tilbake(k: k)
            case .videre: Videre(k: k)
            case .resultat: Resultat(k: k)
            case .lagre: Lagre(k: k)
            case .lagrer: Lagrer(k: k)
            case .lagret: LagretTur(k: k)
            case .ikkeLagret: IkkeLagret(k: k)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("skjerm-\(k.skjerm.rawValue)")
    }
}

// ---------- byggeklosser ----------
/// Én stor knapp over hele bredden. Små fingre skal treffe den.
struct Knapp: View {
    let tekst: String
    var ikon: String?
    var farge = Color.knapp
    var svart = false
    let gjor: () -> Void

    var body: some View {
        Button(action: gjor) {
            HStack(spacing: 6) {
                if let ikon { Image(systemName: ikon) }
                Text(tekst).multilineTextAlignment(.center)
            }
            .font(.system(.title3, design: .rounded, weight: .bold))
            .minimumScaleFactor(0.7)
            .foregroundStyle(svart ? .black : .white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(farge, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/// Krysset oppe til venstre: tilbake.
struct Kryss: View {
    let gjor: () -> Void

    var body: some View {
        Button(action: gjor) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 31, height: 31)
                .background(Color(white: 0.25), in: Circle())
                .frame(width: 46, height: 46) // lettere å treffe enn den ser ut
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Lukk")
    }
}

extension View {
    /// Krysset ved siden av klokkeslettet, der det ikke tar plass fra resten.
    @ViewBuilder
    func kryss(_ gjor: (() -> Void)?) -> some View {
        if let gjor {
            overlay {
                GeometryReader { g in
                    Kryss(gjor: gjor).position(x: g.size.width * 0.08 + 16, y: g.size.height * 0.04 + 16)
                }
                .ignoresSafeArea()
            }
        } else {
            self
        }
    }
}

/// En skjerm med tekst og knapper som kan rulles.
struct Side<Innhold: View>: View {
    var kryss: (() -> Void)?
    var tittel = ""
    @ViewBuilder let innhold: () -> Innhold

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if !tittel.isEmpty { Text(tittel).font(.system(.headline, design: .rounded)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6) }
                innhold()
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 6)
            .padding(.top, kryss == nil ? 0 : 4)
            .padding(.bottom, 12)
        }
        .font(.system(.body, design: .rounded))
        .kryss(kryss)
    }
}

struct Stor: View {
    let tekst: String
    init(_ t: String) { tekst = t }
    var body: some View {
        Text(tekst).font(.system(.title2, design: .rounded, weight: .bold)).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true)
    }
}

/// Et spørsmål som får plass på én linje, så svarene synes uten å rulle.
struct Spor: View {
    let tekst: String
    init(_ t: String) { tekst = t }
    var body: some View {
        Text(tekst).font(.system(.title3, design: .rounded, weight: .bold)).minimumScaleFactor(0.75).lineLimit(2).fixedSize(horizontal: false, vertical: true)
    }
}

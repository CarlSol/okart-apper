import UIKit

/// Trygg trening når nettsiden ikke kan hentes: barnet har åpnet telefonen i skogen uten dekning. Den viser det samme som siden, uten kartet, og hjelpeknappen virker likt.
/// Hver setning er noe vi vet, ikke noe vi tror.
final class Tryggskjerm: UIView {
    private let ord: Ord
    private let tittel = UILabel(), under = UILabel(), merk = UILabel(), bort = UILabel()
    private let ringer = UIButton(configuration: .filled())
    private let knapp: Holdeknapp
    private var nummer: String?

    /// Holder noen inne hjelpeknappen nå?
    var holder: Bool { knapp.holder }

    init(_ ord: Ord, hjelp: @escaping () -> Void, ring: @escaping (String) -> Void) {
        self.ord = ord
        knapp = Holdeknapp(ord.gi("trygg_knapp"), ord.gi("trygg_knapp_hold"), hjelp)
        super.init(frame: .zero)
        accessibilityViewIsModal = true
        for (l, stil, storrelse, vekt) in [(tittel, UIFont.TextStyle.title1, 30.0, UIFont.Weight.bold), (under, .title3, 21, .regular), (merk, .body, 17, .regular), (bort, .body, 18, .regular)] {
            l.font = UIFontMetrics(forTextStyle: stil).scaledFont(for: .systemFont(ofSize: storrelse, weight: vekt))
            l.adjustsFontForContentSizeCategory = true
            l.maximumContentSizeCategory = .accessibilityLarge // knappen må alltid få plass
            l.numberOfLines = 0
            l.textAlignment = l === bort ? .natural : .center
        }
        tittel.accessibilityTraits = .header
        bort.text = ord.gi("trygg_bort")
        ringer.configuration?.title = ord.gi("trygg_ring")
        ringer.configuration?.titleTextAttributesTransformer = .init { var a = $0; a.font = .systemFont(ofSize: 21, weight: .semibold); return a }
        ringer.configuration?.baseBackgroundColor = .white
        ringer.configuration?.baseForegroundColor = Tryggskjerm.MORK
        ringer.configuration?.contentInsets = .init(top: 18, leading: 20, bottom: 18, trailing: 20)
        ringer.addAction(UIAction { [weak self] _ in self?.nummer.map(ring) }, for: .touchUpInside)
        let midt = UIStackView(arrangedSubviews: [tittel, under, ringer, merk]), rulle = UIScrollView(), nede = UIStackView(arrangedSubviews: [knapp, bort])
        for s in [midt, nede] {
            s.axis = .vertical
            s.spacing = 14
            s.translatesAutoresizingMaskIntoConstraints = false
        }
        rulle.translatesAutoresizingMaskIntoConstraints = false
        rulle.addSubview(midt)
        addSubview(rulle)
        addSubview(nede)
        let kant = safeAreaLayoutGuide, inni = rulle.contentLayoutGuide, y = midt.centerYAnchor.constraint(equalTo: inni.centerYAnchor)
        y.priority = .defaultLow
        NSLayoutConstraint.activate([
            rulle.topAnchor.constraint(equalTo: kant.topAnchor), rulle.leadingAnchor.constraint(equalTo: kant.leadingAnchor), rulle.trailingAnchor.constraint(equalTo: kant.trailingAnchor), rulle.bottomAnchor.constraint(equalTo: nede.topAnchor, constant: -10),
            midt.leadingAnchor.constraint(equalTo: inni.leadingAnchor, constant: 20), midt.trailingAnchor.constraint(equalTo: inni.trailingAnchor, constant: -20), midt.widthAnchor.constraint(equalTo: rulle.frameLayoutGuide.widthAnchor, constant: -40),
            midt.topAnchor.constraint(greaterThanOrEqualTo: inni.topAnchor, constant: 20), midt.bottomAnchor.constraint(lessThanOrEqualTo: inni.bottomAnchor, constant: -20), inni.heightAnchor.constraint(greaterThanOrEqualTo: rulle.frameLayoutGuide.heightAnchor), y,
            nede.leadingAnchor.constraint(equalTo: kant.leadingAnchor, constant: 14), nede.trailingAnchor.constraint(equalTo: kant.trailingAnchor, constant: -14), nede.bottomAnchor.constraint(equalTo: kant.bottomAnchor, constant: -12),
            knapp.heightAnchor.constraint(greaterThanOrEqualToConstant: 104),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func vis(_ t: Json) {
        let v = ord.trygg(t, skjermen: true), hva = t.ordet("hva"), rop = t.ordet("hjelp"), kontakt = t.erSann("kontakt")
        let usikkert = !kontakt || !t.erSann("nytt") || t.ordet("gps") == "av" || (t["folger"]?.somHeltall ?? 0) == 0
        let (bak, foran): (UIColor, UIColor) = {
            switch rop {
            case "ikke"?: return (Tryggskjerm.GUL, Tryggskjerm.MORK)
            case "kommer"?: return (Tryggskjerm.GRONN, .white)
            case nil: return (hva == "send" ? (usikkert ? Tryggskjerm.GUL : Tryggskjerm.LYS) : Farge.papir, Tryggskjerm.MORK)
            default: return (Holdeknapp.ROD, .white)
            }
        }()
        backgroundColor = bak
        for l in [tittel, under, merk, bort] { l.textColor = foran }
        let ny = tittel.text != v.tittel
        sett(tittel, v.tittel)
        sett(under, v.tekst)
        sett(merk, rop == "ikke" ? ord.gi("trygg_prover") : rop == "sendt" ? ord.gi("trygg_ikke_sett") : "")
        if ny, window != nil { UIAccessibility.post(notification: .announcement, argument: "\(v.tittel). \(v.tekst)") }
        nummer = t.ordet("telefon")
        ringer.isHidden = nummer == nil || !(rop != nil || !kontakt && hva != "slutt" || ["nei", "fjernet"].contains(t.ordet("grunn")))
        let ute = hva == "send" && rop == nil
        if !ute { knapp.slippes() }
        knapp.isHidden = !ute
        bort.isHidden = !ute
    }

    private func sett(_ l: UILabel, _ ny: String) {
        if l.text != ny { l.text = ny }
        l.isHidden = ny.isEmpty
    }

    private static func farge(_ c: Int) -> UIColor { UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1) }
    private static let MORK = farge(0x1b1a16), GUL = farge(0xfff3cf), GRONN = farge(0x1d6b36), LYS = farge(0xe6f1ea)

    /// Må holdes inne i to sekunder, så den ikke trykkes i lomma. Tiden går også når animasjoner er slått av på telefonen.
    private final class Holdeknapp: UIControl {
        static let ROD = Tryggskjerm.farge(0xb3130f)
        private let gjor: () -> Void
        private let fyll = UIView()
        private var hold: Hold?
        private var klokke: Timer?
        var holder: Bool { hold != nil }

        init(_ tittel: String, _ under: String, _ gjor: @escaping () -> Void) {
            self.gjor = gjor
            super.init(frame: .zero)
            backgroundColor = Holdeknapp.ROD
            layer.cornerRadius = 14
            clipsToBounds = true
            fyll.backgroundColor = Tryggskjerm.farge(0x5e0806)
            fyll.isUserInteractionEnabled = false
            addSubview(fyll)
            let l = UILabel()
            l.text = "\(tittel)\n\(under)"
            l.font = .systemFont(ofSize: 24, weight: .bold)
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.6
            l.numberOfLines = 2
            l.textAlignment = .center
            l.textColor = .white
            l.translatesAutoresizingMaskIntoConstraints = false
            addSubview(l)
            NSLayoutConstraint.activate([l.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10), l.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10), l.topAnchor.constraint(equalTo: topAnchor, constant: 10), l.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)])
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityLabel = tittel
            accessibilityHint = under
            addAction(UIAction { [weak self] _ in self?.trykkes() }, for: .touchDown)
            addAction(UIAction { [weak self] _ in self?.slippes() }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        }

        required init?(coder: NSCoder) { nil }

        private func trykkes() {
            hold = Hold(ProcessInfo.processInfo.systemUptime)
            klokke?.invalidate()
            let t = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in self?.gaar() }
            RunLoop.main.add(t, forMode: .common)
            klokke = t
            if Krok.har("travel") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { Thread.sleep(forTimeInterval: 4) } } // prøven av en treg telefon
        }

        private func gaar() {
            guard let ferdig = hold?.gaar(ProcessInfo.processInfo.systemUptime) else { return }
            fyll.frame = CGRect(x: 0, y: 0, width: bounds.width * (hold?.del ?? 0), height: bounds.height)
            if !ferdig { return }
            slippes()
            gjor()
        }

        func slippes() {
            hold = nil
            klokke?.invalidate()
            klokke = nil
            fyll.frame = .zero
        }

        override func willMove(toWindow ny: UIWindow?) {
            super.willMove(toWindow: ny)
            if ny == nil { slippes() }
        }
    }
}

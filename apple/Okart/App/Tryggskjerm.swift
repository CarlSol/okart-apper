import UIKit

/// Trygg trening når nettsiden ikke kan hentes: barnet har åpnet telefonen i skogen uten dekning. Den viser det samme som siden, uten kartet, og hjelpeknappen virker likt.
/// Hver setning er noe vi vet, ikke noe vi tror.
final class Tryggskjerm: UIView {
    private let ord: Ord
    private let tittel = UILabel(), under = UILabel(), merk = UILabel(), bort = UILabel()
    private let ringer = UIButton(configuration: .filled())
    private let knapp: Holdeknapp
    private var nummer: String?
    private var sist: Json?
    private var brutt: (tittel: String, tekst: String, til: TimeInterval)? // knappen ble sluppet for tidlig

    /// Holder noen inne hjelpeknappen nå?
    var holder: Bool { knapp.holder }

    init(_ ord: Ord, hjelp: @escaping () -> Void, ring: @escaping (String) -> Void, spor: @escaping (@escaping () -> Void) -> Void, holdes: @escaping (Bool) -> Void) {
        self.ord = ord
        knapp = Holdeknapp(ord)
        super.init(frame: .zero)
        accessibilityViewIsModal = true
        knapp.hjelp = hjelp
        knapp.holdes = { [weak self] ja in
            holdes(ja)
            if ja, self?.brutt != nil {
                self?.brutt = nil
                if let t = self?.sist { self?.vis(t) }
            }
        }
        knapp.spor = { spor(hjelp) }
        knapp.brutt = { [weak self] navn in self?.sluppet(navn) }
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
            knapp.heightAnchor.constraint(equalToConstant: 120),
        ])
    }

    required init?(coder: NSCoder) { nil }

    /// Ingenting er sendt, og barnet må få vite det.
    private func sluppet(_ navn: String) {
        brutt = (ord.gi("trygg_\(navn)"), ord.gi("trygg_\(navn)_tekst", ["sekunder": Hold.SEKUNDER]), ProcessInfo.processInfo.systemUptime + Hold.STAAR)
        if let sist { vis(sist) }
        DispatchQueue.main.asyncAfter(deadline: .now() + Hold.STAAR + 0.1) { [weak self] in if let self, let sist = self.sist { self.vis(sist) } }
    }

    func vis(_ t: Json) {
        sist = t
        if let b = brutt, ProcessInfo.processInfo.systemUptime >= b.til || t.ordet("hva") != "send" || t.ordet("hjelp") != nil { brutt = nil }
        let vanlig = ord.trygg(t, skjermen: true), v: (String, String) = brutt.map { ($0.tittel, $0.tekst) } ?? (vanlig.tittel, vanlig.tekst), hva = t.ordet("hva"), rop = t.ordet("hjelp"), kontakt = t.erSann("kontakt")
        let usikkert = !kontakt || !t.erSann("nytt") || t.ordet("gps") == "av" || (t["folger"]?.somHeltall ?? 0) == 0
        let (bak, foran): (UIColor, UIColor) = {
            switch rop {
            case "ikke"?: return (Tryggskjerm.GUL, Tryggskjerm.MORK)
            case "kommer"?: return (Tryggskjerm.GRONN, .white)
            case nil: return (hva == "send" ? (usikkert || brutt != nil ? Tryggskjerm.GUL : Tryggskjerm.LYS) : Farge.papir, Tryggskjerm.MORK)
            default: return (Holdeknapp.ROD, .white)
            }
        }()
        backgroundColor = bak
        for l in [tittel, under, merk, bort] { l.textColor = foran }
        let ny = tittel.text != v.0
        sett(tittel, v.0)
        sett(under, v.1)
        sett(merk, rop == "ikke" ? ord.gi("trygg_prover") : rop == "sendt" ? ord.gi("trygg_ikke_sett") : "")
        if ny, window != nil { UIAccessibility.post(notification: .announcement, argument: "\(v.0). \(v.1)") }
        nummer = t.ordet("telefon")
        ringer.isHidden = nummer == nil || !(rop != nil || !kontakt && hva != "slutt" || ["nei", "fjernet"].contains(t.ordet("grunn")))
        let ute = hva == "send" && rop == nil
        if !ute { knapp.stopp() }
        knapp.isHidden = !ute
        bort.isHidden = !ute
    }

    private func sett(_ l: UILabel, _ ny: String) {
        if l.text != ny { l.text = ny }
        l.isHidden = ny.isEmpty
    }

    private static func farge(_ c: Int) -> UIColor { UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1) }
    private static let MORK = farge(0x1b1a16), GUL = farge(0xfff3cf), GRONN = farge(0x1d6b36), LYS = farge(0xe6f1ea)

    /// Må holdes inne i ti sekunder, så den ikke trykkes i lomma. Hvor lenge og hvorfor står i Kjerne/Hold.swift. Knappen virker også når lyd, risting eller animasjoner er slått av.
    /// Bare den første fingeren teller, og små bevegelser avbryter ikke.
    private final class Holdeknapp: UIView {
        static let ROD = Tryggskjerm.farge(0xb3130f)
        var hjelp: (() -> Void)?
        var holdes: ((Bool) -> Void)?
        var brutt: ((String) -> Void)? // «sluppet» eller «avbrutt»
        var spor: (() -> Void)?
        private let ord: Ord
        private let fyll = UIView(), stor = UILabel(), liten = UILabel()
        private var hold: Hold?
        private var klokke: Timer?
        var holder: Bool { hold != nil }

        init(_ ord: Ord) {
            self.ord = ord
            super.init(frame: .zero)
            backgroundColor = Holdeknapp.ROD
            layer.cornerRadius = 14
            clipsToBounds = true
            isMultipleTouchEnabled = false
            fyll.backgroundColor = Tryggskjerm.farge(0x5e0806)
            addSubview(fyll)
            for l in [stor, liten] {
                l.adjustsFontSizeToFitWidth = true
                l.minimumScaleFactor = 0.5
                l.textAlignment = .center
                l.textColor = .white
            }
            liten.font = .systemFont(ofSize: 18, weight: .semibold)
            liten.text = ord.gi("trygg_knapp_hold", ["sekunder": Hold.SEKUNDER])
            let alt = UIStackView(arrangedSubviews: [stor, liten])
            alt.axis = .vertical
            alt.spacing = 4
            alt.isUserInteractionEnabled = false
            alt.translatesAutoresizingMaskIntoConstraints = false
            addSubview(alt)
            NSLayoutConstraint.activate([alt.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10), alt.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10), alt.centerYAnchor.constraint(equalTo: centerYAnchor), alt.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 10)])
            isAccessibilityElement = true
            accessibilityTraits = .button
            accessibilityLabel = ord.gi("trygg_knapp")
            accessibilityHint = liten.text
            accessibilityCustomActions = [UIAccessibilityCustomAction(name: ord.gi("trygg_uten_hold")) { [weak self] _ in
                self?.spor?()
                return true
            }]
            NotificationCenter.default.addObserver(self, selector: #selector(avbrutt), name: UIApplication.willResignActiveNotification, object: nil)
            tegn()
        }

        required init?(coder: NSCoder) { nil }

        /// Skjermleser og tastatur kan ikke holde. De får et spørsmål i stedet.
        override func accessibilityActivate() -> Bool {
            spor?()
            return true
        }

        override func touchesBegan(_ alle: Set<UITouch>, with event: UIEvent?) {
            guard hold == nil, let f = alle.first else { return }
            hold = Hold(f.timestamp, ProcessInfo.processInfo.systemUptime)
            holdes?(true)
            tegn()
            let t = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in self?.gaar() }
            RunLoop.main.add(t, forMode: .common)
            klokke = t
            if Krok.har("travel") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { Thread.sleep(forTimeInterval: 12) } } // prøven av en treg telefon
        }

        override func touchesMoved(_ alle: Set<UITouch>, with event: UIEvent?) {
            guard hold != nil, let f = alle.first, !bounds.insetBy(dx: -Hold.UTENFOR, dy: -Hold.UTENFOR).contains(f.location(in: self)) else { return }
            slutt("sluppet")
        }

        override func touchesEnded(_ alle: Set<UITouch>, with event: UIEvent?) {
            guard let h = hold, let f = alle.first else { return }
            if h.slapp(f.timestamp) { rop() } else { slutt("sluppet") }
        }

        override func touchesCancelled(_ alle: Set<UITouch>, with event: UIEvent?) { avbrutt() }

        /// En samtale, et varsel eller noe annet på telefonen tok over.
        @objc private func avbrutt() { slutt("avbrutt") }

        private func gaar() {
            guard let ferdig = hold?.gaar(ProcessInfo.processInfo.systemUptime) else { return }
            if ferdig { rop() } else { tegn() }
        }

        private func rop() {
            slutt(nil)
            hjelp?()
        }

        /// Skjermen har byttet, og det er ikke noe å si.
        func stopp() { slutt(nil) }

        private func slutt(_ hvorfor: String?) {
            guard hold != nil else { return }
            hold = nil
            klokke?.invalidate()
            klokke = nil
            holdes?(false)
            tegn()
            if let hvorfor { brutt?(hvorfor) }
        }

        private func tegn() {
            stor.text = hold.map { ord.gi("trygg_knapp_teller", ["igjen": $0.igjen]) } ?? ord.gi("trygg_knapp")
            stor.font = .monospacedDigitSystemFont(ofSize: hold == nil ? 26 : 42, weight: .bold)
            fyll.frame = CGRect(x: 0, y: 0, width: bounds.width * (hold?.del ?? 0), height: bounds.height)
        }

        override func willMove(toWindow ny: UIWindow?) {
            super.willMove(toWindow: ny)
            if ny == nil { stopp() }
        }
    }
}

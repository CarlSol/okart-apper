import UIKit

/// «Varsler ved postene»: lydstyrke, risting, og «Prøv varslene». De samme valgene ligger under O-kart i innstillingene på telefonen.
final class Varselvalg: UITableViewController, UIGestureRecognizerDelegate {
    private let ord: Ord, signal: Signal
    private let prover = [("post", "varsler_post"), ("feil", "varsler_feil"), ("mål", "varsler_mal")]
    private var volum = 100

    init(_ ord: Ord, _ signal: Signal) {
        (self.ord, self.signal) = (ord, signal)
        super.init(style: .insetGrouped)
        title = ord.gi("varselvalg")
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.allowsSelection = true
        let trykk = UITapGestureRecognizer()
        trykk.delegate = self
        view.addGestureRecognizer(trykk)
        signal.volum { [weak self] in
            self?.volum = $0
            self?.tableView.reloadData()
        }
    }

    /// Et trykk hvor som helst stopper varselet, med en gang fingeren er på skjermen.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool {
        signal.stopp("trykk")
        return false
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        signal.stopp("lukket")
    }

    override func numberOfSections(in t: UITableView) -> Int { 3 }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { s == 2 ? prover.count : 1 }
    override func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? { ord.gi(["varsler_styrke", "varsler_risting", "varsler_prov"][s]) }

    /// En iPhone lar ikke appen skru opp lyden. Det må løperen få vite her.
    override func tableView(_ t: UITableView, titleForFooterInSection s: Int) -> String? {
        switch s {
        case 0: return ord.gi("varsler_styrke_iphone") + (volum < 70 ? "\n\n" + ord.gi("lav_lyd", ["volum": volum]) : "")
        case 1: return lettAaMiste(Signal.lydstyrke, Signal.risting) ? ord.gi("varsler_lett") : nil
        default: return ord.gi("varsler_prov_unna") + "\n\n" + ord.gi("varselvalg_hvor_lenge")
        }
    }

    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let c = UITableViewCell()
        switch i.section {
        case 0: valg(c, Lydstyrke.allCases.map { "varsler_styrke_\($0.rawValue)" }, Lydstyrke.allCases.firstIndex(of: Signal.lydstyrke) ?? 0) { [signal] in
            UserDefaults.standard.set(Lydstyrke.allCases[$0].rawValue, forKey: Signal.LYDSTYRKE)
            signal.spill("post", enRunde: true, bare: .lyd, synes: true)
        }
        case 1: valg(c, Risting.allCases.map { "varsler_rist_\($0.rawValue)" }, Risting.allCases.firstIndex(of: Signal.risting) ?? 0) { [signal] in
            UserDefaults.standard.set(Risting.allCases[$0].rawValue, forKey: Signal.RISTING)
            signal.spill("post", enRunde: true, bare: .risting, synes: true)
        }
        default:
            var innhold = c.defaultContentConfiguration()
            innhold.text = ord.gi(prover[i.row].1)
            innhold.textProperties.color = Farge.hoved
            c.contentConfiguration = innhold
            c.accessibilityTraits = .button
        }
        return c
    }

    /// Valgene ved siden av hverandre. Løperen hører eller kjenner det nye med en gang.
    private func valg(_ c: UITableViewCell, _ navn: [String], _ valgt: Int, _ velg: @escaping (Int) -> Void) {
        c.selectionStyle = .none
        let s = UISegmentedControl(items: navn.map { ord.gi($0) })
        s.selectedSegmentIndex = valgt
        s.selectedSegmentTintColor = Farge.hoved
        s.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 16, weight: .semibold)], for: .normal)
        s.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: Farge.paaHoved], for: .selected)
        s.addAction(UIAction { [weak self] a in
            guard let nr = (a.sender as? UISegmentedControl)?.selectedSegmentIndex, nr >= 0 else { return }
            velg(nr)
            DispatchQueue.main.async { self?.tableView.reloadSections([1], with: .none) } // advarselen under ristingen
        }, for: .valueChanged)
        s.translatesAutoresizingMaskIntoConstraints = false
        c.contentView.addSubview(s)
        let k = c.contentView.layoutMarginsGuide
        NSLayoutConstraint.activate([s.topAnchor.constraint(equalTo: k.topAnchor), s.bottomAnchor.constraint(equalTo: k.bottomAnchor), s.leadingAnchor.constraint(equalTo: k.leadingAnchor), s.trailingAnchor.constraint(equalTo: k.trailingAnchor), s.heightAnchor.constraint(equalToConstant: 48)])
    }

    override func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: true)
        if i.section == 2 { signal.spill(prover[i.row].0, synes: true) }
    }
}

import UIKit

/// «Varsler ved postene»: velg rolige varsler, og kjenn hvordan de er. Det samme valget ligger under O-kart i innstillingene på telefonen.
final class Varselvalg: UITableViewController, UIGestureRecognizerDelegate {
    private let ord: Ord, signal: Signal
    private let prover = [("post", "varsler_post"), ("feil", "varsler_feil"), ("mål", "varsler_mal")]

    init(_ ord: Ord, _ signal: Signal) {
        (self.ord, self.signal) = (ord, signal)
        super.init(style: .insetGrouped)
        title = ord.gi("varselvalg")
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        let trykk = UITapGestureRecognizer()
        trykk.delegate = self
        view.addGestureRecognizer(trykk)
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

    override func numberOfSections(in t: UITableView) -> Int { 2 }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { s == 0 ? 1 : prover.count }
    override func tableView(_ t: UITableView, titleForHeaderInSection s: Int) -> String? { s == 0 ? nil : ord.gi("varsler_prov") }
    override func tableView(_ t: UITableView, titleForFooterInSection s: Int) -> String? { s == 0 ? ord.gi("varselvalg_om") + "\n\n" + ord.gi("varsler_rolige") + ": " + ord.gi("varsler_rolige_om") : ord.gi("varsler_prov_om") }

    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        let c = UITableViewCell()
        var innhold = c.defaultContentConfiguration()
        innhold.text = ord.gi(i.section == 0 ? "varsler_rolige" : prover[i.row].1)
        if i.section == 0 {
            let b = UISwitch()
            b.isOn = Signal.styrke == .rolig
            b.accessibilityLabel = innhold.text
            b.addAction(UIAction { a in UserDefaults.standard.set((a.sender as? UISwitch)?.isOn == true, forKey: Signal.ROLIGE) }, for: .valueChanged)
            c.accessoryView = b
            c.selectionStyle = .none
        } else {
            innhold.textProperties.color = Farge.hoved
            c.accessibilityTraits = .button
        }
        c.contentConfiguration = innhold
        return c
    }

    override func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: true)
        if i.section == 1 { signal.spill(prover[i.row].0, synes: true) }
    }
}

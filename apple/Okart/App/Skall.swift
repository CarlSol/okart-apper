import UIKit
import WebKit

/// Den eneste skjermen: nettsiden, med en bro til telefonen. Løpet går i Motor, og merker ikke om nettsiden krasjer.
///
/// Låsen på broen er tre ting: iPhone lar bare adressen i WKAppBoundDomains (Info.plist) åpnes her, vi ser etter en gang til for hver side som åpnes, og hver melding må komme fra vår egen adresse og fra siden selv, ikke en ramme i den.
final class Skall: UIViewController, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate, Skjermen {
    #if PROVE
    static let PROVE = true
    #else
    static let PROVE = false
    #endif
    private static let VERT = String(VAAR.dropFirst("https://".count))

    private let motor = Motor.den
    private let forst: String?
    private var nett: WKWebView! // den øverste
    /// Sidene som venter mens løperen leser noe siden har åpnet i en ny fane. De kan holde på med et kart som ikke er lagret.
    private var under: [(nett: WKWebView, posisjon: Bool)] = []
    private var linje: UIView? // «Lukk» over en ny fane
    private var vilPosisjon = false
    private lazy var tillegg = Tillegg(self, motor.ord)
    private var beskjed: UIView?
    /// Skjermen til Trygg trening når nettsiden ikke kan vises. Den blir stående til siden er hentet.
    private var tryggskjerm: Tryggskjerm?
    private var tryggUrl = VAAR + TRYGG
    private var tryggProvd = 0.0
    private var spor: Timer?
    private var vilTrygg = false // skjermen til Trygg trening er på vei
    private var treg: DispatchWorkItem?
    private var stripe: Stripe?
    private var lavLydSlutt: DispatchWorkItem?
    private static let LAV = 70 // prosent
    private var feilet = false
    private var simulert: String? // prøvesiden som er på vei inn, se Proveside
    private lazy var bro = Bro(motor.lopene, self, utgave: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0")

    /// forst er adressen noen vil åpne: en lenke til en løype, eller prøveløypa.
    init(forst: String?) {
        self.forst = forst
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Farge.papir
        lagNettvisning()
        motor.tilSiden = { [weak self] in self?.tilSiden($0) }
        motor.egenSkjerm = { [weak self] in self?.tryggskjerm != nil }
        motor.begynt = { [weak self] in self?.lavLyd(0) }
        NotificationCenter.default.addObserver(self, selector: #selector(nySkrift), name: UIContentSizeCategory.didChangeNotification, object: nil)
        // Løperen har tatt fram telefonen. Da skal den ikke fortsette å pipe
        let trykk = UITapGestureRecognizer(target: self, action: #selector(trykket))
        trykk.cancelsTouchesInView = false
        trykk.delegate = self
        view.addGestureRecognizer(trykk)
        // Går det en trening, åpnes skjermen med hjelpeknappen, og går det et løp, åpnes det. Ellers forsiden, som er kartene til den som er logget inn
        if let url = forst ?? Krok.verdi("side").map({ VAAR + $0 }) { return apne(url) }
        motor.trygg.tilstand { [weak self, motor] t in
            motor.tur.sti { turen in
                if self?.nett.url == nil { self?.apne(VAAR + (t != nil ? TRYGG : turen ?? motor.lopene.sti() ?? "/")) }
            }
        }
    }

    @objc private func trykket() { motor.tie("trykk") }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith annen: UIGestureRecognizer) -> Bool { true }

    // ---------- nettvisningen ----------
    private func lagNettvisning() {
        let c = WKWebViewConfiguration()
        c.mediaTypesRequiringUserActionForPlayback = [] // «Sendt» og «Ikke sendt» kommer lenge etter at barnet slapp hjelpeknappen
        c.limitsNavigationsToAppBoundDomains = true // låsen, og det som lar siden virke uten nett: bare slike nettvisninger har service worker
        c.userContentController.add(Mottar(self), name: "okartApp")
        c.userContentController.addScriptMessageHandler(tillegg, contentWorld: .page, name: Tillegg.NAVN)
        leggInnKode(c.userContentController)
        visNettvisning(c)
    }

    private func leggInnKode(_ c: WKUserContentController) {
        for kode in [skriftkode, Tillegg.KODE] { c.addUserScript(WKUserScript(source: kode, injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
    }

    /// Lager en nettvisning og legger den øverst.
    private func visNettvisning(_ c: WKWebViewConfiguration, under linje: UIView? = nil) {
        nett = WKWebView(frame: view.bounds, configuration: c)
        nett.navigationDelegate = self
        nett.uiDelegate = self
        nett.allowsBackForwardNavigationGestures = true // siden bruker historikken til å lukke ark, og spør før et løp avsluttes
        nett.allowsLinkPreview = false
        nett.overrideUserInterfaceStyle = .light // nettsiden er alltid lys
        nett.backgroundColor = Farge.papir
        nett.isOpaque = false
        #if PROVE
        if #available(iOS 16.4, *) { nett.isInspectable = true } // krever en Mac og en kabel
        #endif
        nett.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(nett)
        let k = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            nett.topAnchor.constraint(equalTo: linje?.bottomAnchor ?? k.topAnchor), // siden skal ikke ligge under klokka
            nett.leadingAnchor.constraint(equalTo: k.leadingAnchor),
            nett.trailingAnchor.constraint(equalTo: k.trailingAnchor),
            nett.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// Kjøres i hver side. Skriften på siden følger telefonen, opp til halvannen gang så stor. Større enn det får ikke kartet og knappene plass.
    private var skriftkode: String {
        let prosent = Int(min(150, max(100, UIFontMetrics.default.scaledValue(for: 100, compatibleWith: traitCollection))))
        // Pipene fra hjelpeknappen på siden skal høres også når bryteren på telefonen står på lydløs (fra iOS 17)
        return "document.documentElement.style.webkitTextSizeAdjust='\(prosent)%';try{navigator.audioSession.type='playback'}catch{}0"
    }

    @objc private func nySkrift() {
        let c = nett.configuration.userContentController
        c.removeAllUserScripts()
        leggInnKode(c)
        for v in under.map({ $0.nett }) + [nett!] where erVaar(v.url?.absoluteString ?? "") { v.evaluateJavaScript(skriftkode, completionHandler: nil) }
    }

    // ---------- nye faner ----------
    /// Siden åpner noe i en ny fane. Den legges oppå, og «Lukk» tar den bort igjen.
    private func nyFane(_ c: WKWebViewConfiguration) -> WKWebView {
        under.append((nett, vilPosisjon))
        folgPosisjon(false)
        let l = UIView(), k = UIButton(configuration: .plain(), primaryAction: UIAction(title: motor.ord.gi("lukk"), image: UIImage(systemName: "xmark")) { [weak self] _ in self?.lukkFane() })
        k.configuration?.imagePadding = 8
        k.tintColor = Farge.hoved
        l.backgroundColor = Farge.papir
        l.overrideUserInterfaceStyle = .light
        for v in [l, k] { v.translatesAutoresizingMaskIntoConstraints = false }
        l.addSubview(k)
        view.addSubview(l)
        let trygt = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            l.topAnchor.constraint(equalTo: view.topAnchor), l.leadingAnchor.constraint(equalTo: view.leadingAnchor), l.trailingAnchor.constraint(equalTo: view.trailingAnchor), l.bottomAnchor.constraint(equalTo: trygt.topAnchor, constant: 44),
            k.leadingAnchor.constraint(equalTo: trygt.leadingAnchor, constant: 4), k.bottomAnchor.constraint(equalTo: l.bottomAnchor), k.heightAnchor.constraint(equalToConstant: 44),
        ])
        linje?.isHidden = true
        linjer.append(l)
        linje = l
        visNettvisning(c, under: l)
        tomFane = nett
        Krok.logg("fane \(under.count)")
        return nett
    }

    private var linjer: [UIView] = []
    private weak var tomFane: WKWebView? // en ny fane som ikke har vist noe ennå

    /// Tar bort fanen som er øverst, og viser siden under slik den var.
    private func lukkFane() {
        guard let u = under.popLast() else { return }
        nett.stopLoading()
        nett.navigationDelegate = nil
        nett.uiDelegate = nil
        nett.removeFromSuperview()
        linjer.popLast()?.removeFromSuperview()
        linje = linjer.last
        linje?.isHidden = false
        nett = u.nett
        tomFane = nil
        simulert = nil
        folgPosisjon(u.posisjon)
        ferdigLastet()
        Krok.logg("fane \(under.count)")
    }

    /// En lenke fra et varsel eller en annen app skal ikke åpnes i en fane oppå noe annet.
    private func lukkFanene() { while !under.isEmpty { lukkFane() } }

    func webViewDidClose(_ v: WKWebView) { if v === nett { lukkFane() } }

    /// Åpner en av våre egne sider.
    private func apne(_ url: String) {
        guard vei(url, prove: Skall.PROVE) == .her, let u = URL(string: url) else { return }
        vilTrygg = erTrygg(url)
        treg?.cancel()
        if vilTrygg { // med dårlig dekning kan siden bruke lang tid på å komme
            let t = DispatchWorkItem { [weak self] in self?.motor.trygg.tilstand { if let t = $0, self?.vilTrygg == true { self?.visTrygg(VAAR + TRYGG, t) } } }
            treg = t
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: t)
        }
        #if PROVE
        if let html = Proveside.html(url) {
            simulert = u.absoluteString
            nett.loadSimulatedRequest(URLRequest(url: u), responseHTML: html)
            return
        }
        #endif
        nett.load(URLRequest(url: u))
    }

    /// Som apne, men lar siden være i fred når den alt står der.
    func apneHvisNy(_ url: String) {
        lukkFanene()
        if nett.url?.absoluteString != url { apne(url) }
    }

    /// Løperen trykket på varselet.
    func apneLopet() {
        lukkFanene()
        if let s = motor.lopene.sti(), nett.url?.absoluteString.hasPrefix(VAAR + s) != true { apne(VAAR + s) }
    }

    /// Løperen trykket på varselet fra «Samle inn».
    func apneTuren() {
        lukkFanene()
        motor.tur.sti { [weak self] s in if let s, let self, self.nett.url?.absoluteString.hasPrefix(VAAR + s) != true { self.apne(VAAR + s) } }
    }

    /// Barnet trykket på varselet fra Trygg trening.
    func apneTrygg() {
        lukkFanene()
        if !erTrygg(nett.url?.absoluteString ?? ""), tryggskjerm == nil { apne(VAAR + TRYGG) }
    }

    // ---------- broen ----------
    /// Nettvisningen holder på den som tar imot, så den må ikke holde på skjermen.
    private final class Mottar: NSObject, WKScriptMessageHandler {
        weak var skall: Skall?
        init(_ skall: Skall) { self.skall = skall }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { skall?.ta(m) }
    }

    private func ta(_ m: WKScriptMessage) {
        guard erVaarSide(m), let v = m.webView, let tekst = m.body as? String else {
            Krok.logg("avvist \(m.frameInfo.isMainFrame ? "siden" : "ramme")")
            return
        }
        bro.ta(tekst) { [weak self, weak v] in self?.til(v, $0) } // svaret går til siden som spurte, også når det ligger en ny fane over den
    }

    /// Bare vår egen adresse, bare siden selv, og ikke en ramme i den.
    func erVaarSide(_ m: WKScriptMessage) -> Bool {
        let fra = m.frameInfo.securityOrigin
        return (m.webView === nett || under.contains { $0.nett === m.webView }) && m.frameInfo.isMainFrame && fra.protocol == "https" && fra.host == Skall.VERT && (fra.port == 0 || fra.port == 443)
    }

    /// Svaret går bare til vår egen side. Er den byttet ut i mellomtiden, passer ikke nummeret, og ingenting skjer.
    private func tilSiden(_ tekst: String) { til(nett, tekst) }

    private func til(_ v: WKWebView?, _ tekst: String) {
        guard let v, erVaar(v.url?.absoluteString ?? "") else { return }
        v.evaluateJavaScript("window.okartHendelse&&okartHendelse(\(Json.tekst(tekst).utskrift));0", completionHandler: nil)
    }

    // ---------- hvilke sider som vises ----------
    /// Sann når adressen skal vises her. Ellers er den tatt hånd om.
    private func skalVises(_ url: String) -> Bool {
        switch vei(url, prove: Skall.PROVE) {
        case .her: return true
        case .ut: apneUt(url)
        case .innlogging: if vilTrygg { utenSide(VAAR + TRYGG) } else { si("inn_epost_tittel", "inn_epost_tekst") } // et barn som er med på en trening, skal ha hjelpeknappen
        case .ring: ring(url)
        case .stopp: break
        }
        return false
    }

    @objc(webView:decidePolicyForNavigationAction:decisionHandler:)
    func webView(_ v: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let url = a.request.url?.absoluteString ?? ""
        if let ramme = a.targetFrame, !ramme.isMainFrame { return decisionHandler(erVaar(url) || url == "about:blank" || url == "about:srcdoc" ? .allow : .cancel) } // siden vår har ingen rammer med andres sider
        if a.shouldPerformDownload { return decisionHandler(erVaar(url) || url.hasPrefix("blob:\(VAAR)/") ? .download : .cancel) }
        guard skalVises(url) else {
            decisionHandler(.cancel)
            if v === tomFane { DispatchQueue.main.async { if self.nett === v, self.tomFane === v { self.lukkFane() } } } // en ny fane som skulle til et sted utenfor. Den skal ikke bli stående tom
            return
        }
        if a.targetFrame == nil { return decisionHandler(.allow) } // en ny fane, se createWebViewWith
        #if PROVE
        if simulert != url, Proveside.html(url) != nil {
            decisionHandler(.cancel)
            DispatchQueue.main.async { self.apne(url) }
            return
        }
        #endif
        guard v.url != nil, simulert != url, sti(v.url?.absoluteString ?? "") != sti(url) else { return decisionHandler(.allow) }
        // En nettvisning spør ikke selv før løperen går fra noe som ikke er lagret
        v.evaluateJavaScript(Tillegg.ULAGRET) { [weak self] svar, _ in
            guard svar as? Bool == true, let self else { return decisionHandler(.allow) }
            let q = UIAlertController(title: self.motor.ord.gi("ulagret_tittel"), message: self.motor.ord.gi("ulagret_tekst"), preferredStyle: .alert)
            q.addAction(UIAlertAction(title: self.motor.ord.gi("avbryt"), style: .cancel) { _ in decisionHandler(.cancel) })
            q.addAction(UIAlertAction(title: self.motor.ord.gi("greit"), style: .destructive) { _ in decisionHandler(.allow) })
            self.vis(q)
        }
    }

    @objc(webView:decidePolicyForNavigationResponse:decisionHandler:)
    func webView(_ v: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        let url = r.response.url?.absoluteString ?? "", status = (r.response as? HTTPURLResponse)?.statusCode ?? 200
        guard r.isForMainFrame, erTrygg(url), status >= 400 else { return decisionHandler(r.canShowMIMEType ? .allow : erVaar(url) ? .download : .cancel) }
        // Tjeneren svarte, men ikke med siden. Er delen stengt mens barnet er ute, skal hjelpeknappen fortsatt virke
        motor.trygg.tilstand { [weak self] t in
            decisionHandler(t == nil ? .allow : .cancel)
            if let t { self?.visTrygg(url, t) }
        }
    }

    func webView(_ v: WKWebView, navigationAction a: WKNavigationAction, didBecome d: WKDownload) { d.delegate = tillegg }
    func webView(_ v: WKWebView, navigationResponse r: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = tillegg }

    func webView(_ v: WKWebView, didStartProvisionalNavigation n: WKNavigation!) { if v === nett { feilet = false } }

    /// Skal ikke kunne skje, men et fremmed sted skal aldri bli stående i appen.
    func webView(_ v: WKWebView, didCommit n: WKNavigation!) {
        let url = v.url?.absoluteString ?? ""
        if v === tomFane, !url.isEmpty, url != "about:blank" { tomFane = nil }
        if url.isEmpty || url == "about:blank" || vei(url, prove: Skall.PROVE) == .her { return }
        v.stopLoading()
        apne(VAAR + "/")
    }

    func webView(_ v: WKWebView, didFinish n: WKNavigation!) {
        guard v === nett else { return }
        simulert = nil
        let url = v.url?.absoluteString ?? ""
        if !feilet {
            if vilTrygg, !erTrygg(url) { utenSide(VAAR + TRYGG) } else { ferdigLastet() } // tjeneren kan ha sendt oss et annet sted
        }
        Krok.logg("side \(sti(v.url?.absoluteString ?? VAAR))")
        if let kode = Krok.kode, !krokGjort {
            krokGjort = true
            v.callAsyncJavaScript(kode, arguments: [:], in: nil, in: .page) { svar in
                switch svar {
                case .success(let s): Krok.logg("js \(s)")
                case .failure(let e): Krok.logg("js feil \((e as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? e.localizedDescription)")
                }
            }
        }
    }

    private var krokGjort = false

    func webView(_ v: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError feil: Error) { if v === nett { gikkGalt(feil) } }
    func webView(_ v: WKWebView, didFail n: WKNavigation!, withError feil: Error) { if v === nett { gikkGalt(feil) } }

    private func gikkGalt(_ feil: Error) {
        let e = feil as NSError
        simulert = nil
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled || e.domain == "WebKitErrorDomain" { return } // vi stoppet den selv
        feilet = true
        Krok.logg("uten nett \(e.code)")
        let url = (e.userInfo[NSURLErrorFailingURLErrorKey] as? URL)?.absoluteString ?? VAAR + "/"
        treg?.cancel()
        // Er telefonen med på Trygg trening, må hjelpeknappen være der også uten nett
        motor.trygg.tilstand { [weak self] t in
            if let t { self?.visTrygg(VAAR + TRYGG, t) } else { self?.visBeskjed("uten_nett_tittel", "uten_nett_tekst") { self?.apne(url) } }
        }
    }

    // ---------- Trygg trening uten nettsiden ----------
    /// Vi kom ikke til siden vi ville. Er telefonen med på en trening, viser vi vår egen skjerm. Ellers er det som kom, bra nok.
    private func utenSide(_ url: String) {
        motor.trygg.tilstand { [weak self] t in if let t { self?.visTrygg(url, t) } else { self?.ferdigLastet() } }
    }

    private func visTrygg(_ url: String, _ t: Json) {
        tryggUrl = url
        tryggProvd = ProcessInfo.processInfo.systemUptime
        if tryggskjerm != nil { return } // noen kan holde inne knappen
        let s = Tryggskjerm(motor.ord, hjelp: { [weak self] in
            self?.motor.trygg.kall("trygg.hjelp", "") { if case .success(let t) = $0 { self?.nyttOmTrygg(t) } }
        }, ring: { [weak self] in self?.ring($0) }, spor: { [weak self] ja in self?.sporOmHjelp(ja) }, holdes: { [motor] in $0 ? motor.hjelp("hold") : motor.hjelpSlutt("sluppet") })
        motor.signal.gjorKlar(["hold", "sendt", "ikke"])
        s.vis(t)
        beskjed?.removeFromSuperview()
        beskjed = s
        tryggskjerm = s
        s.frame = view.bounds
        s.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(s)
        setNeedsStatusBarAppearanceUpdate()
        UIAccessibility.post(notification: .screenChanged, argument: s)
        Krok.logg("tryggskjerm")
        let k = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.motor.synes else { return }
            self.motor.trygg.tilstand { self.nyttOmTrygg($0) }
        }
        RunLoop.main.add(k, forMode: .common)
        spor?.invalidate()
        spor = k
    }

    /// For den som bruker skjermleser eller tastatur: to bevisste valg i stedet for å holde. «Nei» er valgt fra før.
    private func sporOmHjelp(_ ja: @escaping () -> Void) {
        let a = UIAlertController(title: motor.ord.gi("trygg_sikker"), message: nil, preferredStyle: .alert), nei = UIAlertAction(title: motor.ord.gi("trygg_sikker_nei"), style: .cancel)
        a.addAction(nei)
        a.addAction(UIAlertAction(title: motor.ord.gi("trygg_sikker_ja"), style: .default) { _ in ja() })
        a.preferredAction = nei
        vis(a)
    }

    private func nyttOmTrygg(_ t: Json?) {
        guard let s = tryggskjerm else { return }
        if let t { s.vis(t) }
        let naa = ProcessInfo.processInfo.systemUptime
        // Er det nett igjen, eller er treningen slutt, prøver vi siden på nytt
        if s.holder || naa - tryggProvd < 15 { return }
        if let t, !t.erSann("kontakt"), t.ordet("hva") != "slutt" { return }
        tryggProvd = naa
        apne(t == nil ? VAAR + "/" : tryggUrl)
    }

    /// Tar bort beskjeden når siden er hentet, men ikke midt i at et barn holder inne hjelpeknappen.
    private func ferdigLastet() {
        vilTrygg = false
        treg?.cancel()
        if tryggskjerm?.holder == true { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.ferdigLastet() } } else { tie() }
    }

    /// iPhone viser nummeret og spør før den ringer. Appen ringer aldri selv. Kan ikke telefonen ringe, vises nummeret.
    private func ring(_ til: String) {
        let nummer = til.replacingOccurrences(of: "tel:", with: "").replacingOccurrences(of: "%20", with: " ")
        guard vei("tel:" + nummer) == .ring, let u = URL(string: "tel:" + nummer.replacingOccurrences(of: " ", with: "")) else { return }
        UIApplication.shared.open(u) { [weak self] gikk in
            guard !gikk, let self else { return }
            let a = UIAlertController(title: self.motor.ord.gi("trygg_ring"), message: nummer, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: self.motor.ord.gi("greit"), style: .default))
            self.vis(a)
        }
    }

    func stille(_ ms: Int) { motor.stille(ms) }
    func logg(_ hva: String, _ data: Json, _ svar: @escaping (Result<Json, Nei>) -> Void) { motor.tur.kall(hva, data, svar) }
    func trygg(_ hva: String, _ kode: String, _ svar: @escaping (Result<Json, Nei>) -> Void) { motor.trygg.kall(hva, kode, svar) }

    /// Nettsiden krasjet, eller telefonen trengte minnet. Løpet går i appen selv, så vi åpner bare siden på nytt.
    func webViewWebContentProcessDidTerminate(_ v: WKWebView) {
        Krok.logg("nettsiden krasjet")
        if v !== nett { // en av dem som venter under. Alle fanene deler minnet, så de kan gå samtidig
            v.reload()
            return
        }
        folgPosisjon(false)
        let url = v.url?.absoluteString ?? ""
        apne(vei(url, prove: Skall.PROVE) == .her ? url : VAAR + "/")
    }

    func webView(_ v: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard v === nett, under.count < 3, let url = a.request.url?.absoluteString, vei(url, prove: Skall.PROVE) == .her else { return nil }
        return nyFane(c)
    }

    @objc(webView:requestMediaCapturePermissionForOrigin:initiatedByFrame:type:decisionHandler:)
    func webView(_ v: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame f: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) { decisionHandler(.deny) }

    // ---------- spørsmålene siden stiller ----------
    @objc(webView:runJavaScriptAlertPanelWithMessage:initiatedByFrame:completionHandler:)
    func webView(_ v: WKWebView, runJavaScriptAlertPanelWithMessage tekst: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: motor.ord.gi("greit"), style: .default) { _ in completionHandler() })
        vis(a)
    }

    @objc(webView:runJavaScriptConfirmPanelWithMessage:initiatedByFrame:completionHandler:)
    func webView(_ v: WKWebView, runJavaScriptConfirmPanelWithMessage tekst: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: motor.ord.gi("avbryt"), style: .cancel) { _ in completionHandler(false) })
        a.addAction(UIAlertAction(title: motor.ord.gi("greit"), style: .default) { _ in completionHandler(true) })
        vis(a)
    }

    @objc(webView:runJavaScriptTextInputPanelWithPrompt:defaultText:initiatedByFrame:completionHandler:)
    func webView(_ v: WKWebView, runJavaScriptTextInputPanelWithPrompt tekst: String, defaultText: String?, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor (String?) -> Void) {
        let a = UIAlertController(title: nil, message: tekst, preferredStyle: .alert)
        a.addTextField { $0.text = defaultText }
        a.addAction(UIAlertAction(title: motor.ord.gi("avbryt"), style: .cancel) { _ in completionHandler(nil) })
        a.addAction(UIAlertAction(title: motor.ord.gi("greit"), style: .default) { [weak a] _ in completionHandler(a?.textFields?.first?.text ?? "") })
        vis(a)
    }

    func si(_ tittel: String?, _ tekst: String) {
        let a = UIAlertController(title: tittel.map { motor.ord.gi($0) }, message: motor.ord.gi(tekst), preferredStyle: .alert)
        a.addAction(UIAlertAction(title: motor.ord.gi("greit"), style: .default))
        vis(a)
    }

    #if PROVE
    func sporsmaal(_ tittel: String, _ tekst: String, _ greit: @escaping () -> Void) {
        let a = UIAlertController(title: tittel, message: tekst, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: motor.ord.gi("greit"), style: .default) { _ in greit() })
        vis(a)
    }
    #endif

    /// Viser noe over det som alt er oppe.
    private func vis(_ v: UIViewController) {
        var oppe: UIViewController = self
        while let neste = oppe.presentedViewController, !neste.isBeingDismissed { oppe = neste }
        oppe.present(v, animated: true)
    }

    // ---------- våre egne beskjeder ----------
    private func visBeskjed(_ tittel: String, _ tekst: String, _ igjen: @escaping () -> Void) {
        tie()
        let b = Beskjed(motor.ord.gi(tittel), motor.ord.gi(tekst), motor.ord.gi("prov_igjen"), igjen)
        b.frame = view.bounds
        b.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(b)
        beskjed = b
        setNeedsStatusBarAppearanceUpdate()
        UIAccessibility.post(notification: .screenChanged, argument: b)
    }

    private func tie() {
        beskjed?.removeFromSuperview()
        beskjed = nil
        tryggskjerm = nil
        spor?.invalidate()
        spor = nil
        setNeedsStatusBarAppearanceUpdate()
    }

    /// Nettsiden er alltid lys. Våre egne beskjeder følger telefonen.
    override var preferredStatusBarStyle: UIStatusBarStyle { beskjed == nil || tryggskjerm != nil ? .darkContent : .default }

    // ---------- det siden ber om ----------
    func nySide() { folgPosisjon(false) }
    func bePosisjon(_ svar: @escaping (String) -> Void) { motor.steder.be(svar) }
    func folgPosisjon(_ paa: Bool) {
        vilPosisjon = paa
        motor.steder.folgSiden(paa)
    }
    func beVarsler(_ svar: @escaping (String) -> Void) { motor.varsler.be(svar) }
    func provLyd(_ navn: String, _ svar: @escaping (Bool) -> Void) { motor.signal.spill(navn, enRunde: true, synes: true, svar) }

    /// En iPhone stopper ikke en app som følger posisjonen fordi strømsparing er på, så sparing er alltid usann.
    func klar(_ svar: @escaping (Klar) -> Void) {
        motor.varsler.lov { [weak self, motor] varsler in
            motor.signal.volum {
                self?.lavLyd($0)
                svar(Klar(posisjon: motor.steder.lov, varsler: varsler, volum: $0, sparing: false))
            }
        }
    }

    /// Siden spør hele tiden mens løperen gjør seg klar. Er lyden lav, sier appen fra øverst til den er skrudd opp, unntatt når løperen selv har valgt en lav lyd. Er den helt av, sier siden det selv. Ingen app får skru opp lyden for løperen.
    private func lavLyd(_ volum: Int) {
        lavLydSlutt?.cancel()
        guard (1..<Skall.LAV).contains(volum), motor.lopene.aktiv == nil, [.hoyest, .hoy].contains(Signal.lydstyrke) else {
            stripe?.removeFromSuperview()
            stripe = nil
            return
        }
        let s = stripe ?? Stripe()
        s.si(motor.ord.gi("lav_lyd", ["volum": volum]))
        if stripe == nil {
            s.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(s)
            NSLayoutConstraint.activate([s.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), s.leadingAnchor.constraint(equalTo: view.leadingAnchor), s.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
            stripe = s
        }
        let slutt = DispatchWorkItem { [weak self] in self?.lavLyd(0) } // siden spør ikke lenger
        lavLydSlutt = slutt
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: slutt)
    }

    /// Ingen app får åpne innstillingen for posisjon på hele telefonen, så da åpnes siden til O-kart.
    func apneInnstillinger(_ hva: String) {
        if hva == "lyd" { return vis(UINavigationController(rootViewController: Varselvalg(motor.ord, motor.signal))) }
        if let url = URL(string: hva == "varsler" ? UIApplication.openNotificationSettingsURLString : UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    /// Delearket. Der kan løperen lagre filen eller sende den videre.
    func lagre(navn: String, type: String, tekst: String) {
        let fil = FileManager.default.temporaryDirectory.appendingPathComponent(navn)
        do { try Data(tekst.utf8).write(to: fil) } catch { return si(nil, "ikke_lagret") }
        del(fil) { try? FileManager.default.removeItem(at: fil) }
    }

    /// Delearket for en fil. Der kan løperen lagre den, sende den videre eller skrive den ut.
    func del(_ fil: URL, _ ferdig: @escaping () -> Void) {
        let d = UIActivityViewController(activityItems: [fil], applicationActivities: nil)
        d.completionWithItemsHandler = { _, _, _, _ in ferdig() }
        d.popoverPresentationController?.sourceView = view
        vis(d)
    }

    /// Åpner adressen i nettleseren, også når den er vår egen. En app som åpner sin egen lenke, får den ikke tilbake.
    func apneUt(_ url: String) {
        guard let u = URL(string: url) else { return }
        Krok.logg("ut")
        UIApplication.shared.open(u) { [weak self] gikk in if !gikk { self?.si(nil, "ingen_app") } }
    }
}

/// Fargene, de samme som på nettsiden og i android/.
enum Farge {
    static let papir = UIColor(red: 1, green: 254 / 255, blue: 251 / 255, alpha: 1)
    static let bakgrunn = lysMork(0xfffefb, 0x141311), tekst = lysMork(0x1b1a16, 0xf4f1ea), hoved = lysMork(0x9c1f7c, 0xe79bd0), paaHoved = lysMork(0xffffff, 0x2b0a22)

    private static func lysMork(_ lys: Int, _ mork: Int) -> UIColor {
        UIColor { t in
            let c = t.userInterfaceStyle == .dark ? mork : lys
            return UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1)
        }
    }
}

/// En gul stripe øverst. Trykk går rett gjennom til siden.
final class Stripe: UIView {
    private let linje = UILabel()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 1)
        linje.font = .preferredFont(forTextStyle: .headline)
        linje.adjustsFontForContentSizeCategory = true
        linje.maximumContentSizeCategory = .accessibilityMedium // større enn det dekker den siden
        linje.numberOfLines = 0
        linje.textColor = .black
        linje.translatesAutoresizingMaskIntoConstraints = false
        addSubview(linje)
        let k = safeAreaLayoutGuide
        NSLayoutConstraint.activate([linje.topAnchor.constraint(equalTo: topAnchor, constant: 10), linje.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10), linje.leadingAnchor.constraint(equalTo: k.leadingAnchor, constant: 16), linje.trailingAnchor.constraint(equalTo: k.trailingAnchor, constant: -16)])
    }

    required init?(coder: NSCoder) { nil }

    func si(_ tekst: String) {
        if linje.text == tekst { return }
        if linje.text == nil { UIAccessibility.post(notification: .announcement, argument: tekst) }
        linje.text = tekst
    }
}

/// En beskjed over hele skjermen, når siden ikke kan vises.
final class Beskjed: UIView {
    init(_ tittel: String, _ tekst: String, _ knapp: String, _ trykk: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = Farge.bakgrunn
        let t = linje(tittel, .title1), b = linje(tekst, .body)
        t.font = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: 28, weight: .bold))
        t.accessibilityTraits = .header
        var c = UIButton.Configuration.filled()
        c.title = knapp
        c.titleTextAttributesTransformer = .init { var a = $0; a.font = .preferredFont(forTextStyle: .headline); return a }
        c.baseBackgroundColor = Farge.hoved
        c.baseForegroundColor = Farge.paaHoved
        c.contentInsets = .init(top: 16, leading: 24, bottom: 16, trailing: 24)
        let k = UIButton(configuration: c, primaryAction: UIAction { _ in trykk() })
        let alt = UIStackView(arrangedSubviews: [t, b, k])
        alt.axis = .vertical
        alt.spacing = 16
        alt.setCustomSpacing(28, after: b)
        alt.translatesAutoresizingMaskIntoConstraints = false
        let rulle = UIScrollView()
        rulle.translatesAutoresizingMaskIntoConstraints = false
        rulle.addSubview(alt)
        addSubview(rulle)
        let kant = safeAreaLayoutGuide, inni = rulle.contentLayoutGuide, midt = alt.centerYAnchor.constraint(equalTo: rulle.frameLayoutGuide.centerYAnchor)
        midt.priority = .defaultLow // med stor skrift ruller den i stedet
        NSLayoutConstraint.activate([
            rulle.topAnchor.constraint(equalTo: kant.topAnchor), rulle.bottomAnchor.constraint(equalTo: kant.bottomAnchor), rulle.leadingAnchor.constraint(equalTo: kant.leadingAnchor), rulle.trailingAnchor.constraint(equalTo: kant.trailingAnchor),
            alt.leadingAnchor.constraint(equalTo: inni.leadingAnchor, constant: 24), alt.trailingAnchor.constraint(equalTo: inni.trailingAnchor, constant: -24), alt.widthAnchor.constraint(equalTo: rulle.frameLayoutGuide.widthAnchor, constant: -48),
            alt.topAnchor.constraint(greaterThanOrEqualTo: inni.topAnchor, constant: 24), alt.bottomAnchor.constraint(lessThanOrEqualTo: inni.bottomAnchor, constant: -24), inni.heightAnchor.constraint(greaterThanOrEqualTo: rulle.frameLayoutGuide.heightAnchor), midt,
        ])
    }

    required init?(coder: NSCoder) { nil }

    private func linje(_ tekst: String, _ stil: UIFont.TextStyle) -> UILabel {
        let l = UILabel()
        l.text = tekst
        l.font = .preferredFont(forTextStyle: stil)
        l.adjustsFontForContentSizeCategory = true
        l.numberOfLines = 0
        l.textColor = Farge.tekst
        return l
    }
}

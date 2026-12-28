import UIKit
import WebKit

/// Det en nettvisning på iPhone mangler, og Safari har: utskrift, nedlasting av filer siden lager selv, og et spørsmål før løperen går fra noe som ikke er lagret. Deling, kopiering og tent skjerm har WKWebView selv.
final class Tillegg: NSObject, WKScriptMessageHandlerWithReply, WKDownloadDelegate {
    static let NAVN = "okartTelefon"

    /// Legges inn før siden, bare på vår egen adresse. Nettvisningen sier selv «afterprint» når den tegner arkene. Tar siden dem bort da, blir de blanke, så den får bare våre.
    static let KODE = """
    if (window.webkit?.messageHandlers?.\(NAVN) && window.top === window) {
      for (const hva of ['beforeprint', 'afterprint']) addEventListener(hva, h => { if (h.isTrusted) h.stopImmediatePropagation(); }, true);
      window.print = () => {
        dispatchEvent(new Event('beforeprint'));
        const slutt = () => dispatchEvent(new Event('afterprint')), ark = /\\ba[34][sl]\\b/.exec(document.querySelector('.ark')?.className ?? '');
        webkit.messageHandlers.\(NAVN).postMessage({ tittel: document.title, ark: ark?.[0] ?? '' }).then(slutt, slutt);
      };
    }
    0
    """

    /// Spør siden om det er noe som ikke er lagret. Svaret er sant når den vil at løperen skal bli spurt.
    static let ULAGRET = "(() => { const h = new Event('beforeunload', { cancelable: true }); dispatchEvent(h); return h.defaultPrevented || h.returnValue === false; })()"

    private unowned let skjerm: Skall
    private let ord: Ord
    private var filer: [ObjectIdentifier: URL] = [:]

    init(_ skjerm: Skall, _ ord: Ord) { (self.skjerm, self.ord) = (skjerm, ord) }

    // ---------- utskrift ----------
    /// A4 og A3, stående og liggende, i punkter.
    static func papir(_ ark: String) -> CGSize? {
        let mm = { (b: Double, h: Double) in CGSize(width: b * 72 / 25.4, height: h * 72 / 25.4) }
        return ["a4s": mm(210, 297), "a4l": mm(297, 210), "a3s": mm(297, 420), "a3l": mm(420, 297)][ark]
    }

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage, replyHandler svar: @escaping @MainActor (Any?, String?) -> Void) {
        guard skjerm.erVaarSide(m), let v = m.webView, let d = m.body as? [String: Any] else { return svar(nil, "nei") }
        let tittel = String((d["tittel"] as? String ?? "").prefix(100)), papir = Tillegg.papir(d["ark"] as? String ?? "")
        let pdf = Tillegg.pdf(v, papir ?? Tillegg.papir("a4s")!, marg: papir == nil ? 36 : 0)
        #if KROK
        Krok.logg("utskrift \(Tillegg.maal(pdf))")
        if Krok.har("utskrift") { return svar(nil, nil) }
        #endif
        let u = UIPrintInteractionController.shared, info = UIPrintInfo(dictionary: nil)
        info.jobName = tittel.isEmpty ? "O-kart" : tittel
        info.outputType = .general
        if let p = papir, p.width > p.height { info.orientation = .landscape }
        u.printInfo = info
        u.printingItem = pdf
        if !u.present(animated: true, completionHandler: { _, _, _ in svar(nil, nil) }) { svar(nil, "nei") }
    }

    /// Siden på papir i riktig størrelse. Kartet har sin egen marg, og målestokken må stemme.
    private static func pdf(_ v: WKWebView, _ papir: CGSize, marg: CGFloat) -> Data {
        final class Ark: UIPrintPageRenderer {
            var papir = CGRect.zero, flate = CGRect.zero
            override var paperRect: CGRect { papir }
            override var printableRect: CGRect { flate }
        }
        let r = Ark(), ut = NSMutableData()
        let side = CGRect(origin: .zero, size: papir)
        // Høyden på en side rundes ned til hele punkter. Et ark som fyller hele siden, ville da fått en blank side etter seg
        r.papir = CGRect(x: 0, y: 0, width: papir.width, height: papir.height.rounded(.up) + 1)
        r.flate = marg == 0 ? r.papir : side.insetBy(dx: marg, dy: marg)
        r.addPrintFormatter(v.viewPrintFormatter(), startingAtPageAt: 0)
        UIGraphicsBeginPDFContextToData(ut, side, nil)
        r.prepare(forDrawingPages: NSRange(location: 0, length: max(1, r.numberOfPages)))
        for nr in 0..<r.numberOfPages {
            UIGraphicsBeginPDFPage()
            r.drawPage(at: nr, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return ut as Data
    }

    #if KROK
    /// Papiret og det svarte på den første siden, i mm. Slik vet prøven om målestokken stemmer.
    private static func maal(_ d: Data) -> String {
        guard let s = CGDataProvider(data: d as CFData).flatMap({ CGPDFDocument($0) }), let side = s.page(at: 1) else { return "ingen" }
        let boks = side.getBoxRect(.mediaBox), tetthet = 4.0, b = Int(boks.width * tetthet), h = Int(boks.height * tetthet)
        var bilde = [UInt8](repeating: 255, count: b * h)
        bilde.withUnsafeMutableBytes { minne in
            guard let c = CGContext(data: minne.baseAddress, width: b, height: h, bitsPerComponent: 8, bytesPerRow: b, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            c.scaleBy(x: tetthet, y: tetthet)
            c.drawPDFPage(side)
        }
        var x0 = b, x1 = -1, y0 = h, y1 = -1
        for y in 0..<h { for x in 0..<b where bilde[y * b + x] < 64 { (x0, x1, y0, y1) = (min(x0, x), max(x1, x), min(y0, y), max(y1, y)) } }
        let mm = { (v: Double) in String(format: "%.1f", v * 25.4 / 72) }
        return "papir=\(mm(boks.width))x\(mm(boks.height)) svart=\(mm(Double(x1 - x0 + 1) / tetthet))x\(mm(Double(y1 - y0 + 1) / tetthet)) sider=\(s.numberOfPages)"
    }
    #endif

    // ---------- nedlasting ----------
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename navn: String, completionHandler: @escaping @MainActor (URL?) -> Void) {
        let mappe = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        let fil = mappe.appendingPathComponent(lagbartNavn(navn))
        filer[ObjectIdentifier(d)] = fil
        completionHandler(fil)
    }

    func downloadDidFinish(_ d: WKDownload) {
        guard let fil = filer.removeValue(forKey: ObjectIdentifier(d)) else { return }
        Krok.logg("lastet ned \((try? FileManager.default.attributesOfItem(atPath: fil.path)[.size] as? Int) ?? -1)")
        skjerm.del(fil) { try? FileManager.default.removeItem(at: fil.deletingLastPathComponent()) }
    }

    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) {
        if let fil = filer.removeValue(forKey: ObjectIdentifier(d)) { try? FileManager.default.removeItem(at: fil.deletingLastPathComponent()) }
        skjerm.si(nil, "ikke_lagret")
    }
}

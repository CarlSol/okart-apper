#if PROVE
import UIKit

/// Sidene i felles/bro/prove ligger i prøveutgaven, og appen svarer selv på adressene deres. Slik er adressen den samme som ellers, og låsen på broen trenger ikke noe unntak.
/// En iPhone lar ikke appen svare på enkeltfiler, så alt siden trenger, legges inn i den.
enum Proveside {
    /// Hold på ikonet til appen, så kommer disse.
    static let ikoner = [
        UIApplicationShortcutItem(type: "/vis?prove=1", localizedTitle: "Prøveløype", localizedSubtitle: "Tre poster rundt deg", icon: UIApplicationShortcutIcon(systemImageName: "figure.walk")),
        UIApplicationShortcutItem(type: "/vis?prove=samle", localizedTitle: "Prøv sporet", localizedSubtitle: "Gå en tur med skjermen av", icon: UIApplicationShortcutIcon(systemImageName: "point.topleft.down.curvedto.point.bottomright.up")),
        UIApplicationShortcutItem(type: Ristprove.IKON, localizedTitle: "Prøv ristingen", localizedSubtitle: "Med telefonen låst. Tar ett minutt", icon: UIApplicationShortcutIcon(systemImageName: "iphone.radiowaves.left.and.right")),
        UIApplicationShortcutItem(type: "/bro/prove/?auto=1", localizedTitle: "Prøv broen", localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "checkmark.circle")),
    ]

    static func html(_ url: String) -> String? {
        guard erVaar(url), !Krok.har("tjener") else { return nil }
        let fil = url.hasPrefix(VAAR + "/vis?prove=samle") ? "samle.html" : url.hasPrefix(VAAR + "/vis?prove") ? "lop.html" : url.hasPrefix(VAAR + "/ruter?prove") ? "ruter.html" : ["/bro/prove/", "/bro/prove/index.html"].contains(sti(url)) ? "index.html" : sti(url) == "/bro/prove/trygg.html" ? "trygg.html" : nil
        guard let fil, var side = les("prove/" + fil), let bro = les("bro.json") else { return nil }
        for navn in ["prove", "lop", "trygg", "ruter", "samle"] {
            bytt(&side, "<link rel=\"stylesheet\" href=\"[^\"]*\\b\(navn)\\.css\">", "<style>\(les("prove/\(navn).css") ?? "")</style>")
            bytt(&side, "<script type=\"module\" src=\"[^\"]*\\b\(navn)\\.js\"></script>", "<script type=\"module\">\(les("prove/\(navn).js") ?? "")</script>")
        }
        // Det eneste sidene henter selv, er eksemplene
        let hent = "<script>{const h=window.fetch,b=\(Json.tekst(bro).utskrift);window.fetch=(u,...m)=>String(u).endsWith('bro.json')?Promise.resolve(new Response(b)):h(u,...m)}</script>"
        // Det sidene deler, hentes som en modul (fra iOS 16.4)
        let deler = "<script type=\"importmap\">{\"imports\":{\"/bro/prove/kall.js\":\"data:text/javascript;base64,\(Data((les("prove/kall.js") ?? "").utf8).base64EncodedString())\"}}</script>"
        return side.replacingOccurrences(of: "<head>", with: "<head>" + hent + deler)
    }

    private static func bytt(_ side: inout String, _ monster: String, _ til: String) {
        if let r = side.range(of: monster, options: .regularExpression) { side.replaceSubrange(r, with: til) }
    }

    private static func les(_ fil: String) -> String? { try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent("bro/" + fil), encoding: .utf8) }
}

/// Apple sier ikke hva som får en låst iPhone til å riste. Her prøves de to måtene hver for seg, og så sammen, og løperen merker seg hva som virker.
enum Ristprove {
    static let IKON = "ristprove"

    static func start(_ skall: Skall) {
        let m = Motor.den
        guard m.steder.lov == "ja" else {
            return skall.sporsmaal("Prøv ristingen", "Åpne prøveløypa først, og si ja til posisjon og varsler.") {}
        }
        skall.sporsmaal("Prøv ristingen", "Trykk Greit, lås telefonen med en gang, og hold den i hånda. Etter ti sekunder kommer tre prøver: først ett pip, så to, så tre. Merk deg hvilke av dem som rister.") {
            m.steder.folgLopet(true) // så appen får gå videre med telefonen låst
            for (nr, (system, varsel)) in [(true, false), (false, true), (true, true)].enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 10 + Double(nr) * 14) {
                    m.signal.pip(nr + 1)
                    for i in 0..<4 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2 + Double(i) * 2) {
                            if varsel { m.varsler.vis("Prøve \(nr + 1)", "Rister telefonen nå?") }
                            if system { m.signal.systemstot(3) }
                        }
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 54) {
                m.steder.folgLopet(false)
                m.varsler.vis("Prøven er ferdig", "Hvilke av de tre ristet?")
            }
        }
    }
}
#endif

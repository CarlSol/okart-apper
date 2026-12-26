#if PROVE
import UIKit

/// Sidene i felles/bro/prove ligger i prøveutgaven, og appen svarer selv på adressene deres. Slik er adressen den samme som ellers, og låsen på broen trenger ikke noe unntak.
/// En iPhone lar ikke appen svare på enkeltfiler, så alt siden trenger, legges inn i den.
enum Proveside {
    /// Hold på ikonet til appen, så kommer disse.
    static let ikoner = [
        UIApplicationShortcutItem(type: "/vis?prove=1", localizedTitle: "Prøveløype", localizedSubtitle: "Tre poster rundt deg", icon: UIApplicationShortcutIcon(systemImageName: "figure.walk")),
        UIApplicationShortcutItem(type: "/bro/prove/?auto=1", localizedTitle: "Prøv broen", localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "checkmark.circle")),
    ]

    static func html(_ url: String) -> String? {
        guard erVaar(url), !Krok.har("tjener") else { return nil }
        let fil = url.hasPrefix(VAAR + "/vis?prove") ? "lop.html" : ["/bro/prove/", "/bro/prove/index.html"].contains(sti(url)) ? "index.html" : nil
        guard let fil, var side = les("prove/" + fil), let bro = les("bro.json") else { return nil }
        for navn in ["prove", "lop"] {
            bytt(&side, "<link rel=\"stylesheet\" href=\"[^\"]*\\b\(navn)\\.css\">", "<style>\(les("prove/\(navn).css") ?? "")</style>")
            bytt(&side, "<script type=\"module\" src=\"[^\"]*\\b\(navn)\\.js\"></script>", "<script type=\"module\">\(les("prove/\(navn).js") ?? "")</script>")
        }
        // Det eneste sidene henter selv, er eksemplene
        let hent = "<script>{const h=window.fetch,b=\(Json.tekst(bro).utskrift);window.fetch=(u,...m)=>String(u).endsWith('bro.json')?Promise.resolve(new Response(b)):h(u,...m)}</script>"
        return side.replacingOccurrences(of: "<head>", with: "<head>" + hent)
    }

    private static func bytt(_ side: inout String, _ monster: String, _ til: String) {
        if let r = side.range(of: monster, options: .regularExpression) { side.replaceSubrange(r, with: til) }
    }

    private static func les(_ fil: String) -> String? { try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent("bro/" + fil), encoding: .utf8) }
}
#endif

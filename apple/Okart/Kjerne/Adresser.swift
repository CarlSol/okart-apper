import Foundation

/// Den eneste adressen som vises i appen, og den eneste broen svarer.
let VAAR = "https://omap.stromberg.no"

/// Skjermen på telefonen til et barn på Trygg trening. Er delen av på tjeneren, finnes ikke siden.
let TRYGG = "/trygg/barn"

/// Hva appen gjør med en adresse noen vil åpne.
enum Vei {
    case her // vises i appen
    case innlogging // Google og Microsoft. De slipper ikke innlogging inn i apper, så vi viser til koden på e-post
    case ut // åpnes i nettleseren
    case ring // et nummer. Telefonen spør først, og den som holder den, må selv trykke på ring
    case stopp // åpnes ikke
}

/// Passer hele teksten med mønsteret?
private func passer(_ tekst: String, _ monster: String) -> Bool {
    tekst.range(of: "\\A(?:\(monster))\\z", options: .regularExpression) != nil
}

/// Er dette vår egen adresse? Etter navnet må det komme en skråstrek, ellers kan resten være et annet sted: «…stromberg.no.eksempel.no» eller med en krøllalfa etter navnet.
func erVaar(_ url: String) -> Bool {
    (url == VAAR || url.hasPrefix(VAAR + "/")) && !url.unicodeScalars.contains { $0 == "\\" || $0.value <= 0x20 }
}

/// Er dette skjermen til Trygg trening?
func erTrygg(_ url: String) -> Bool { erVaar(url) && [TRYGG, TRYGG + ".html"].contains(sti(url)) }

/// Stien i en av våre adresser, uten det som står etter ? og #.
func sti(_ url: String) -> String {
    let s = String(url.dropFirst(VAAR.count).prefix { $0 != "#" && $0 != "?" })
    return s.isEmpty ? "/" : s
}

/// prove er sann i prøveutgaven. Der ligger prøvesidene i appen.
func vei(_ url: String, prove: Bool = false) -> Vei {
    if erVaar(url) {
        let s = sti(url)
        if s.contains("..") { return .stopp }
        if passer(s, "/(logginn|inn/(google|microsoft)(/.*)?)") { return .innlogging }
        if s.hasPrefix("/api/") || (s.hasPrefix("/bro/") && !prove) { return .stopp } // ikke sider
        return .her // løpene, kartene og innloggingen ligger i appen, og ikke i nettleseren. Derfor vises alle våre sider her
    }
    if passer(url.replacingOccurrences(of: "%20", with: " "), "tel:\\+?[0-9 ]{3,20}") { return .ring }
    let liten = url.lowercased()
    return ["https://", "http://", "mailto:"].contains { liten.hasPrefix($0) } ? .ut : .stopp
}

/// Id-en på et løp blir et filnavn.
func erUuid(_ id: String) -> Bool { passer(id, "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}") }

/// Siden som åpnes når løperen trykker på varselet.
func erSti(_ s: String) -> Bool { passer(s, "/vis\\?[^#\\s\\\\]{1,600}") }

/// Slaget til en fil, slik nettet skriver det.
func erFilslag(_ s: String) -> Bool { passer(s, "[a-z]+/[a-z0-9.+-]{1,60}") }

/// Et filnavn fra en nedlasting på siden. Det som ikke kan stå i et filnavn, blir en strek, som i en nettleser.
func lagbartNavn(_ navn: String) -> String {
    let rent = String(String.UnicodeScalarView(navn.unicodeScalars.map { $0.value < 0x20 || "/\\:*?\"<>|".unicodeScalars.contains($0) ? "-" : $0 }))
    let n = String(rent.trimmingCharacters(in: .whitespaces).drop { $0 == "." })
    return n.isEmpty ? "O-kart" : n.count > 120 ? String(n.prefix(100) + n.suffix(20)) : n
}

/// Et filnavn siden har laget, slik det kan lagres. nil når det ikke kan brukes.
func filnavn(_ navn: String) -> String? {
    let n = navn.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...120).contains(n.count), !n.hasPrefix("."), !n.unicodeScalars.contains(where: { $0.value < 0x20 || "/\\:*?\"<>|".unicodeScalars.contains($0) }) else { return nil }
    return n
}

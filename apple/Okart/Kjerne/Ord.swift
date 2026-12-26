import Foundation

/// Ordene i felles/tekster/nb.json.
struct Ord {
    private let alle: Json

    init(_ json: String) { alle = Json(json) ?? .null }

    /// Teksten med feltene i klammer byttet ut: gi("post_tittel", ["nr": 3]).
    func gi(_ navn: String, _ felt: [String: Any] = [:]) -> String {
        guard let t = try? alle.hentTekst(navn) else {
            assertionFailure("Teksten \(navn) mangler")
            return ""
        }
        return felt.reduce(t) { $0.replacingOccurrences(of: "{\($1.key)}", with: "\($1.value)") }
    }

    /// Tittel og tekst i varselet når noe skjer i løpet. nil når det bare skal pipe. navn er det samme som i Verden.signal.
    /// iPhone rister med skjermen av bare når det kommer et varsel, så alt som skal kjennes i lomma, må ha en tekst.
    func varsel(_ navn: String, _ l: Lop, _ i: Int?) -> (tittel: String, tekst: String)? {
        switch navn {
        case "post":
            guard let i else { return nil }
            let tittel = l.loype.rekke ? gi("post_tittel", ["nr": l.nummer(i)]) : gi("post_tittel_plukk", ["kode": l.kode(i)])
            if l.igjen == 0 { return (tittel, l.neste == nil ? "" : gi("post_til_mal")) }
            guard let n = l.neste else { return (tittel, gi("post_igjen", ["igjen": l.igjen])) }
            return (tittel, gi("post_neste", ["nr": l.nummer(n), "kode": l.kode(n)]))
        case "feil":
            guard let i, let n = l.neste else { return nil }
            // Er alle postene tatt, skal løperen til mål, og målet har ikke noe nummer
            return (gi("annen_tittel", ["nr": l.nummer(i)]), l.igjen == 0 ? gi("post_til_mal") : gi("annen_tekst", ["neste": l.nummer(n)]))
        case "borte": return (gi("borte_tittel"), gi("borte_tekst"))
        case "mål": return slutt(l)
        default: return nil
        }
    }

    /// Når løpet er slutt. Tiden er med når løperen kom i mål.
    func slutt(_ l: Lop) -> (tittel: String, tekst: String) {
        let t = l.tilstand, iMaal = l.igjen == 0 && l.neste.map { t.tatt[$0] != nil } == true
        return (iMaal ? gi("mal_tittel", ["tid": tid((t.slutt ?? 0) - (t.start ?? 0))]) : gi("slutt_tittel"), gi("mal_tekst"))
    }
}

/// 12:34, eller 1:02:33.
func tid(_ ms: Int64) -> String {
    let s = max(0, ms / 1000), to = { (n: Int64) in n < 10 ? "0\(n)" : "\(n)" }
    return s >= 3600 ? "\(s / 3600):\(to(s / 60 % 60)):\(to(s % 60))" : "\(s / 60):\(to(s % 60))"
}

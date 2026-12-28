import Foundation

/// Det skjermen og telefonen gjør for siden. Svarene kan komme senere, men alltid på samme tråd.
protocol Skjermen: AnyObject {
    /// En ny side har sagt hei. Det den forrige ba om, gjelder ikke lenger.
    func nySide()
    func bePosisjon(_ svar: @escaping (String) -> Void)
    func folgPosisjon(_ paa: Bool)
    func beVarsler(_ svar: @escaping (String) -> Void)
    /// Ser over telefonen uten å spørre løperen om noe.
    func klar(_ svar: @escaping (Klar) -> Void)
    /// Spiller en lyd og rister. Svaret er sant når løperen kan ha hørt den.
    func provLyd(_ navn: String, _ svar: @escaping (Bool) -> Void)
    func apneInnstillinger(_ hva: String)
    func lagre(navn: String, type: String, tekst: String)
    func apneUt(_ url: String)
    /// Et av kallene i «logg»: sporet mens noen synfarer.
    func logg(_ hva: String, _ data: Json, _ svar: @escaping (Result<Json, Nei>) -> Void)
    /// Stopper varselet om en post, og holder nye tilbake i så mange ms. 0 er slutt.
    func stille(_ ms: Int)
    /// Et av de andre kallene i felles/trygg/bro.json. Det går i en egen kø, så det holder aldri igjen løpet.
    func trygg(_ hva: String, _ kode: String, _ svar: @escaping (Result<Json, Nei>) -> Void)
}

struct Klar {
    let posisjon: String, varsler: String, volum: Int, sparing: Bool
}

/// Broen: tar imot meldingene fra siden og svarer, slik avtalen i felles/bro/bro.md sier.
/// Hvem som får bruke den, avgjøres i Skall, før noe kommer hit.
final class Bro {
    /// Det første i kallene appen kan. «regler» er utgaven av reglene for når en post er tatt.
    static let KAN = ["lop", "regler", "posisjon", "varsler", "lyd", "innstillinger", "fil", "lenke", "trygg", "logg"]
    static let LOGG = ["logg.start", "logg.tilstand", "logg.punkter", "logg.merk", "logg.stopp", "logg.slett"]
    static let TRYGG = ["trygg.bli", "trygg.tilstand", "trygg.hjelp", "trygg.lukk"]
    static let LYDER = ["start", "post", "mål", "feil"]
    static let INNSTILLINGER = ["posisjon", "varsler", "strom", "lyd"]

    private let lopene: Lopene
    private unowned let skjerm: Skjermen
    private let utgave: String
    private var ko: [(@escaping () -> Void) -> Void] = [] // én om gangen, så svarene kommer i riktig rekkefølge
    private var opptatt = false

    init(_ lopene: Lopene, _ skjerm: Skjermen, utgave: String) {
        self.lopene = lopene
        self.skjerm = skjerm
        self.utgave = utgave
    }

    /// Tar en melding fra siden.
    func ta(_ tekst: String, _ svar: @escaping (String) -> Void) {
        guard let m = Json(tekst), case .tall? = m["id"], let id = m["id"], let hva = try? m.hentTekst("hva"), m["v"]?.somHeltall == 1 else { return }
        var data = Json.objekt([])
        if case .objekt? = m["data"], let d = m["data"] { data = d }
        let send = { (felt: [Json.Felt]) in svar(Json.objekt([.init(navn: "v", verdi: .nr(1)), .init(navn: "id", verdi: id)] + felt).utskrift) }
        let ja = { (d: Json) in send([.init(navn: "ok", verdi: .bool(true)), .init(navn: "data", verdi: d)]) }
        let nei = { (feil: String) in send([.init(navn: "ok", verdi: .bool(false)), .init(navn: "feil", verdi: .tekst(feil))]) }
        // Løperen må svare telefonen først. Det skal ikke holde igjen resten
        if hva == "posisjon.be" { return skjerm.bePosisjon { ja(.tekst($0)) } }
        if hva == "varsler.be" { return skjerm.beVarsler { ja(.tekst($0)) } }
        if hva == "trygg.stille" { // må virke med en gang, også når noe annet venter
            guard let ms = data["ms"]?.somHeltall, (0...Int64(Stillhet.LENGST)).contains(ms) else { return nei("ugyldig") }
            skjerm.stille(Int(ms))
            return ja(.null)
        }
        let ut = { (r: Result<Json, Nei>) in
            switch r {
            case .success(let d): ja(d)
            case .failure(let e): nei(e.feil)
            }
        }
        // Disse har sine egne køer
        if Bro.TRYGG.contains(hva) { return skjerm.trygg(hva, data.ordet("kode") ?? "", ut) }
        if Bro.LOGG.contains(hva) { return skjerm.logg(hva, data, ut) }
        ko.append { [weak self] ferdig in
            guard let self else { return }
            do {
                try self.gjor(hva, data) { d in
                    ja(d)
                    ferdig()
                }
            } catch {
                nei((error as? Nei)?.feil ?? "ugyldig")
                ferdig()
            }
        }
        neste()
    }

    private func neste() {
        guard !opptatt, !ko.isEmpty else { return }
        opptatt = true
        let jobb = ko.removeFirst()
        jobb { [weak self] in
            self?.opptatt = false
            self?.neste()
        }
    }

    /// svar kjøres én gang, eller så kastes det en feil.
    private func gjor(_ hva: String, _ d: Json, _ svar: @escaping (Json) -> Void) throws {
        switch hva {
        case "app.hei":
            skjerm.nySide()
            svar(.objekt([
                .init(navn: "app", verdi: .tekst("iphone")), .init(navn: "utgave", verdi: .tekst(utgave)), .init(navn: "bro", verdi: .nr(1)),
                .init(navn: "kan", verdi: .objekt(Bro.KAN.map { Json.Felt(navn: $0, verdi: .nr(1)) })),
            ]))
        case "posisjon.start", "posisjon.stopp":
            skjerm.folgPosisjon(hva == "posisjon.start")
            svar(.null)
        case "lop.klar":
            skjerm.klar { k in
                svar(.objekt([.init(navn: "posisjon", verdi: .tekst(k.posisjon)), .init(navn: "varsler", verdi: .tekst(k.varsler)), .init(navn: "volum", verdi: .nr(k.volum)), .init(navn: "sparing", verdi: .bool(k.sparing))]))
            }
        case "lyd.prov":
            let navn = try d.hentTekst("hva")
            guard Bro.LYDER.contains(navn) else { throw UgyldigJson() }
            skjerm.provLyd(navn) { svar(.objekt([.init(navn: "hort", verdi: .bool($0))])) }
        case "innstillinger.apne":
            let navn = try d.hentTekst("hva")
            guard Bro.INNSTILLINGER.contains(navn) else { throw UgyldigJson() }
            skjerm.apneInnstillinger(navn)
            svar(.null)
        case "fil.lagre":
            let type = try d.hentTekst("type"), tekst = try d.hentTekst("data")
            guard let navn = filnavn(try d.hentTekst("navn")), erFilslag(type) else { throw UgyldigJson() }
            skjerm.lagre(navn: navn, type: type, tekst: tekst)
            svar(.null)
        case "lenke.ut":
            let url = try d.hentTekst("url")
            guard url.hasPrefix("https://") else { throw UgyldigJson() }
            skjerm.apneUt(url)
            svar(.null)
        default:
            guard hva.hasPrefix("lop.") else { throw Nei(feil: "ukjent") }
            svar(try lopene.kall(hva, d))
        }
    }
}

import Foundation

/// Hvordan klokka sier fra. Hvert varsel har sin egen risting og sine egne pip.
public enum Varsel: String, Sendable {
    case start
    case post
    case maal
    case feil // feil post, GPS-en er borte, eller feil vei
}

/// Svaret fra O-kart.
public struct Nettsvar: Sendable {
    public let status: Int
    public let data: Data

    public init(status: Int, data: Data) {
        self.status = status
        self.data = data
    }
}

/// Turen slik den kan lagres i Trening. Tidene er millisekunder siden 1970.
public struct Tur: Sendable {
    public let start: Int64
    public let slutt: Int64
    public let poster: [Int64] // da hver post ble tatt, i rekkefølge
    public let spor: [Gaatt]
}

/// Hva som må ordnes før løpet kan gå som det skal.
public enum Hinder: Sendable {
    case posisjonNei
    case upresis // «Nøyaktig posisjon» er av
    case helseNei // uten Helse stopper klokka appen når armen er nede
}

/// Alt klokkeappen trenger utenfra: tiden, nettet, GPS-en, ristingen og treningsøkten. Prøvene har sin egen.
@MainActor
public protocol Verden: AnyObject {
    var naa: Int64 { get } // millisekunder siden 1970
    func vent(_ ms: Int64) async
    func hent(_ sti: String, _ innhold: Data?) async -> Nettsvar? // nil når klokka ikke når fram
    func varsle(_ v: Varsel)
    func gps(_ paa: Bool)

    var maaSpoerre: Bool { get } // har ikke løperen svart på posisjon og Helse ennå?
    func spoer() async
    var hinder: Hinder? { get }

    /// Treningsøkten holder appen i gang med armen nede. videre er true når løpet går videre etter at appen har stoppet.
    func startOkt(_ fra: Int64, videre: Bool)
    func stoppOkt() // ingenting lagres av seg selv
    func lagre(_ tur: Tur) async -> Bool
    func kastOkt()
}

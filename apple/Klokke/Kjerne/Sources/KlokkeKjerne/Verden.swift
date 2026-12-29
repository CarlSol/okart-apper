import Foundation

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
    public let id: String // det samme hver gang den samme turen lagres, så den aldri blir liggende to ganger
    public let start: Int64
    public let slutt: Int64
    public let poster: [Int64] // da hver post ble tatt, i rekkefølge
    public let spor: [Gaatt]
}

/// Svaret når turen skal i Trening.
public enum Lagresvar: Sendable { case lagret, feil, ikkeLov }

/// Hva som må ordnes før løpet kan gå som det skal.
public enum Hinder: Sendable {
    case posisjonNei
    case upresis // «Nøyaktig posisjon» er av
    case helseHenger // den forrige treningsøkten lar seg ikke avslutte
    case helseNei // uten Helse stopper klokka appen når armen er nede
}

/// Alt klokkeappen trenger utenfra: tiden, nettet, GPS-en, ristingen og treningsøkten. Prøvene har sin egen.
@MainActor
public protocol Verden: AnyObject {
    var naa: Int64 { get } // millisekunder siden 1970
    func vent(_ ms: Int64) async
    func hent(_ sti: String, _ innhold: Data?) async -> Nettsvar? // nil når klokka ikke når fram
    /// fortsett blir spurt før hver runde etter den første. igjen er true når det samme varselet kommer for andre gang.
    func varsle(_ v: Varsel, kraftig: Bool, igjen: Bool, fortsett: @escaping @MainActor () -> Bool)
    func stille()
    func gps(_ paa: Bool)

    var maaSpoerre: Bool { get } // har ikke løperen svart på posisjon og Helse ennå?
    func spoer() async
    var hinder: Hinder? { get }

    /// Treningsøkten holder appen i gang med armen nede. videre er true når løpet går videre etter at appen har stoppet.
    func startOkt(_ tur: String, _ fra: Int64, videre: Bool)
    func stoppOkt() // ingenting lagres av seg selv
    func finnes(_ tur: String) async -> Bool? // ligger turen i Trening alt? nil når klokka ikke får svar
    func skriv(_ tur: Tur) async -> Lagresvar
    func kastOkt()

    var puls: Int? { get } // slag i minuttet, når løperen har sagt ja til å vise den
    func spoerPuls() async
}

/// Venter på noe i høyst så mange sekunder. Det kan ikke avbrytes, så det går videre i bakgrunnen, men ingen venter på det lenger.
@MainActor
public func innen<T>(_ sekunder: Double, _ gjor: @escaping @MainActor () async throws -> T) async throws -> T {
    let foerst = Foerst<T>()
    return try await withCheckedThrowingContinuation { c in
        foerst.venter = c
        Task { @MainActor in
            do { foerst.svar(.success(try await gjor())) } catch { foerst.svar(.failure(error)) }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(sekunder * 1e9))
            foerst.svar(.failure(Treg()))
        }
    }
}

/// Svaret kom ikke i tide.
public struct Treg: Error {
    public init() {}
}

@MainActor
private final class Foerst<T> {
    var venter: CheckedContinuation<T, any Error>?

    func svar(_ r: Result<T, any Error>) {
        venter?.resume(with: r)
        venter = nil
    }
}

#if DEBUG
extension Tur {
    /// Bare i prøvene: den samme turen med så mange steder i sporet, fram og tilbake rundt det første.
    public func medLangtSpor(_ antall: Int) -> Tur {
        guard let a = spor.first else { return self }
        var ny: [Gaatt] = []
        for i in 0..<antall {
            let tid: Int64 = start + (slutt - start) * Int64(i) / Int64(antall)
            let lat: Double = a.lat + Double(i % 400) * 0.00002
            let lon: Double = a.lon + Double(i / 400) * 0.0004
            ny.append(Gaatt(punkt: Sporpunkt(x: a.punkt.x, y: a.punkt.y, tid: tid), lat: lat, lon: lon, feil: 5))
        }
        return Tur(id: id, start: start, slutt: slutt, poster: poster, spor: ny)
    }
}
#endif

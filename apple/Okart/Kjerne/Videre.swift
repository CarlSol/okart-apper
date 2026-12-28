import Foundation

/// Når varselet ved en post skal slutte, og om det skal komme én gang til. Ingenting fra Apple. Det samme som Videre.kt på Android og garmin/source/Postvarsel.mc.
/// GPS-en gir ett sted i sekundet, og varselet varer i under tre. Derfor regnes det ut hvor løperen er mellom to målinger.
struct Videre {
    static let METER = 15.0 // så langt fra posten skal det være stille
    static let STAAR_METER = 8.0 // GPS-en vandrer litt også når løperen står stille
    static let STAAR_FART = 1.5 // meter i sekundet

    private struct Her { let lon: Double, lat: Double, ms: Int64 }
    private var sett: [Her] = [] // de siste, det nyeste til slutt
    private var fra: Her? // der løperen var da varselet begynte

    /// ms er en klokke som aldri går bakover.
    mutating func sted(lon: Double, lat: Double, ms: Int64) {
        if let s = sett.last, ms - s.ms > 5000 { sett = [] }
        if sett.count == 4 { sett.removeFirst() }
        sett.append(Her(lon: lon, lat: lat, ms: ms))
    }

    /// Et varsel begynner der løperen er nå.
    mutating func begynn() { fra = sett.last }

    /// Så mange ms er det til løperen er for langt unna posten. 0 når hen er det nå, og nil når vi ikke vet hvor hen er.
    func igjen(_ naa: Int64) -> Int64? {
        guard let fra, let sist = sett.last else { return nil }
        let rest = Videre.METER - meter(fra, sist)
        return rest <= 0 ? 0 : max(0, sist.ms + Int64(rest / max(fart, 0.1) * 1000) - naa)
    }

    /// Står løperen fortsatt ved posten?
    var staar: Bool {
        guard let fra, let sist = sett.last else { return false }
        return meter(fra, sist) <= Videre.STAAR_METER && fart < Videre.STAAR_FART
    }

    /// Meter i sekundet de siste to til tre sekundene. Vet vi det ikke, regner vi med at løperen løper.
    private var fart: Double {
        guard let sist = sett.last, let foer = sett.last(where: { sist.ms - $0.ms >= 1900 }) else { return 3 }
        return meter(foer, sist) / (Double(sist.ms - foer.ms) / 1000)
    }

    /// Så korte avstander kan regnes som om jorda var flat.
    private func meter(_ a: Her, _ b: Her) -> Double {
        let ost = (b.lon - a.lon) * cos(a.lat * .pi / 180), nord = b.lat - a.lat
        return (ost * ost + nord * nord).squareRoot() * 111_320
    }
}

import Foundation

/// Lydene, laget i appen. Tonene er de samme som i O-kart og i måleappen for Android.
struct Toner {
    let toner: [(hz: Double, ms: Int)]
    var sek: Double { Double(toner.reduce(0) { $0 + $1.ms }) / 1000 }

    /// Målingen er i gang: ett langt pip.
    static let start = Toner(toner: [(1400, 500)])
    /// Hvert femte minutt: to pip oppover, som når en post er tatt.
    static let post = Toner(toner: [(1900, 160), (0, 60), (2500, 300)])
    /// Timen er over: fire pip oppover, som i mål.
    static let slutt = Toner(toner: [(1500, 150), (0, 60), (1900, 150), (0, 60), (2300, 150), (0, 60), (3000, 700)])
    /// Et varsel rister bare når det har lyd. Denne høres ikke, så pipet kommer bare én gang.
    static let stille = Toner(toner: [(0, 1000)])

    /// En WAV-fil. Firkantbølge, fordi den høres bedre enn en ren tone fra en liten høyttaler. Kantene er myke, så det ikke knepper.
    var wav: Data {
        let rate = 44_100.0
        var lyd: [Int16] = []
        for (hz, ms) in toner {
            let lengde = Int(Double(ms) * rate / 1000)
            for k in 0..<lengde {
                let kant = min(1, Double(min(k, lengde - k)) / (rate * 0.008))
                let bolge = hz == 0 ? 0.0 : (sin(2 * .pi * hz * Double(k) / rate) >= 0 ? 1 : -1)
                lyd.append(Int16(bolge * kant * 0.6 * Double(Int16.max)))
            }
        }
        var d = Data()
        func tall<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let byte = UInt32(lyd.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); tall(36 + byte); d.append(contentsOf: Array("WAVEfmt ".utf8))
        tall(UInt32(16)); tall(UInt16(1)); tall(UInt16(1)); tall(UInt32(rate)); tall(UInt32(rate) * 2); tall(UInt16(2)); tall(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); tall(byte)
        lyd.forEach { tall($0) }
        return d
    }
}

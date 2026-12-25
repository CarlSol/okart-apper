/// Fra GPS til plass i utsnittet, med de tolv tallene i pakken (g). Formelen står i felles/plass/les-meg.md.
public struct Plass: Sendable {
    private let g: [Double]

    /// Gir nil når noen av tallene mangler.
    public init?(_ g: [Double]) {
        if g.count < 12 {
            return nil
        }
        self.g = g
    }

    /// lon og lat er grader, slik telefonen gir dem.
    public func maaling(lon: Double, lat: Double, feil: Double, tid: Int64) -> Maaling {
        let o: Double = (lon * 1e7 - g[0]) / 1e4 // tusendels grader øst for stedet vi regner fra
        let a: Double = (lat * 1e7 - g[1]) / 1e4 // og nord
        return Maaling(x: regn(2, o, a), y: regn(7, o, a), feil: feil, tid: tid)
    }

    // Ett ledd om gangen. En lang linje kan ta lang tid å kompilere i Swift
    private func regn(_ i: Int, _ o: Double, _ a: Double) -> Double {
        var dm: Double = g[i]
        dm += g[i + 1] * o
        dm += g[i + 2] * a
        dm += g[i + 3] * o * a
        dm += g[i + 4] * o * o
        return dm / 10.0
    }
}

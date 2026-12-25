/// En måling fra GPS-en. feil er meter, slik telefonen melder den. tid er millisekunder.
/// Tider er alltid Int64, for på mange klokker har Int bare 32 biter.
/// Er feilen under 0, vet ikke telefonen hvor den er. Det er slik iPhone sier det, så horizontalAccuracy kan sendes rett inn.
public struct Maaling: Punkt, Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let feil: Double
    public let tid: Int64

    public init(x: Double, y: Double, feil: Double, tid: Int64) {
        self.x = x
        self.y = y
        self.feil = feil
        self.tid = tid
    }

    /// Er dette et ekte sted med en ekte feil?
    var gyldig: Bool {
        return x.isFinite && y.isFinite && feil.isFinite && feil >= 0.0
    }
}

/// Hva Naer sier om en måling.
enum Svar {
    case ok
    case hull // brukt, men vi begynte på nytt etter et hull
    case grov
    case gammel
    case hopp // for langt unna til å være sant
}

/// De siste målingene vi tror på. Et enkelt vilt punkt kommer aldri med.
struct Naer: Sendable {
    private let r: Regler
    private(set) var trodd: [Maaling] = []
    private var tvil: [Maaling] = [] // et nytt sted som ikke har holdt seg lenge nok ennå

    init(_ regler: Regler) {
        r = regler
    }

    mutating func legg(_ q: Maaling) -> Svar {
        if !q.gyldig || q.feil > r.grov {
            return .grov
        }
        guard let s = trodd.last else {
            trodd.append(q)
            return .ok
        }
        if q.tid <= s.tid {
            return .gammel
        }
        let sek = Double(q.tid - s.tid) / 1000.0
        // Fortere enn dette flytter ingen seg. Mens vi er i tvil, må målingen være nærmere det vi trodde før
        let lov: Double = tvil.isEmpty ? r.slark + r.fart * sek : 2.0 * r.slark + r.fart / 2.0 * sek
        if langt(q, s) > lov {
            return hopp(q)
        }
        let hull = sek > r.hull
        if hull {
            trodd.removeAll()
        }
        tvil.removeAll()
        trodd.append(q)
        // Den siste målingen før vinduet blir med, for streken derfra går inn i det
        while trodd.count > 2 && Double(q.tid - trodd[1].tid) > r.vindu * 1000.0 {
            trodd.removeFirst()
        }
        return hull ? .hull : .ok
    }

    /// Målingen er for langt unna de andre. Holder det nye stedet seg, var det det gamle som var feil.
    private mutating func hopp(_ q: Maaling) -> Svar {
        if trodd.count < 3 { // helt i starten vet vi ikke hvilken av dem som er riktig, så vi begynner på nytt
            trodd = [q]
            return .ok
        }
        guard let h = tvil.last, langt(q, h) <= r.slark + r.fart * Double(q.tid - h.tid) / 1000.0 else {
            tvil = [q]
            return .hopp
        }
        tvil.append(q)
        if Double(q.tid - tvil[0].tid) < r.hopp * 1000.0 || tvil.count < 3 {
            return .hopp
        }
        trodd = tvil
        tvil = []
        return .ok
    }

    /// Radien rundt en post nå. Den midterste av de fem siste feilene avgjør, så én dårlig måling ikke betyr noe.
    func ring(_ tak: Double) -> Double {
        let feil: [Double] = trodd.suffix(5).map { $0.feil }.sorted()
        let midt: Double = feil.isEmpty ? 0.0 : feil[feil.count / 2]
        let u: Double = min(1.0, max(0.0, (midt - r.bra) / (r.darlig - r.bra)))
        return max(r.minst, min(tak, r.ring + u * (r.vid - r.ring)))
    }

    /// Har løperen vært ved c etter tiden fra? Svaret må være det samme om vi tar bort hvilken som helst enkelt måling, så ett vilt punkt ikke avgjør noe.
    func vedden(_ c: Sted, _ tak: Double, _ fra: Int64) -> Bool {
        guard let s = trodd.last else {
            return false
        }
        let radius = ring(tak)
        if langt(s, c) > radius + r.fart * r.vindu {
            return false
        }
        if sekunder(c, radius * r.inner, fra, -1) < r.kort && sekunder(c, radius, fra, -1) < r.lenge {
            return false
        }
        return trodd.indices.allSatisfy { sekunder(c, radius * r.uten, fra, $0) > 0.0 }
    }

    /// Sekunder i sirkelen rundt c, målt langs streken mellom målingene. uten er plassen til en måling vi later som ikke finnes, eller -1.
    private func sekunder(_ c: Sted, _ radius: Double, _ fra: Int64, _ uten: Int) -> Double {
        var sum = 0.0
        var forrige: Maaling?
        for i in trodd.indices {
            let b = trodd[i]
            if i == uten || b.tid < fra {
                continue
            }
            if let a = forrige {
                let sek = Double(b.tid - a.tid) / 1000.0
                if sek <= r.hull {
                    sum += sek * delInne(a, b, c, radius)
                }
            }
            forrige = b
        }
        return sum
    }
}

/// Oppdiktede logger fra én time, til prøvene og til bildene av skjermene. De som prøver noe annet, tar bort eller bytter linjer.
struct Eksempel {
    var fra: Int64 = 1_000_000
    var lengde = 3605
    var puls: (Int) -> Bool = { _ in true }
    var gps: (Int) -> Bool = { _ in true }
    var feil: (Int) -> Double = { _ in 5 }
    var alder: (Int) -> Int = { _ in 40 }
    var skjerm: (Int) -> Int = { _ in 0 }
    var lader = 0
    var signal: (Int) -> String? = { "1 1 \($0 <= 6 ? 1 : 2) 60" }
    var flytt = true
    var slutt: String? = "ferdig"
    var mer: [String] = []

    var logg: [Hendelse] {
        var l = ["\(fra - 20_000) start 1700000000000 3600000 300000", "\(fra) gps 40 5", "\(fra) funnet", "\(fra) batteri 80"]
        for s in 1...lengde {
            let ms = fra + Int64(s) * 1000
            if gps(s) { l.append("\(ms) gps \(alder(s)) \(feil(s))") }
            if puls(s) { l.append("\(ms) puls \(skjerm(s)) \(lader)") }
            if flytt && s % 20 == 0 { l.append("\(ms) flytt") }
            if s % 300 == 0 && s <= 3600, let r = signal(s / 300) { l.append("\(ms) signal \(s / 300) \(ms) \(r)") }
        }
        let til = fra + Int64(lengde) * 1000
        l += mer
        l.append("\(til) batteri 74")
        if let slutt { l.append("\(til) slutt \(slutt)") }
        return lesLogg(l.joined(separator: "\n"))
    }
}

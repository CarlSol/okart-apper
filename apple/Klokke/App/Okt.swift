import CoreLocation
import HealthKit
import KlokkeKjerne

/// Treningsøkten. Den holder appen i gang med armen nede, og er det eneste som lar klokka riste da.
/// Vi ber bare om å få skrive, og om å lese pulsen når løperen har slått den på. Ingenting lagres i Trening før løperen har sagt ja.
@MainActor
final class Okt: NSObject, HKWorkoutSessionDelegate {
    private let helse = HKHealthStore()
    private var okt: HKWorkoutSession?
    private var bygger: HKLiveWorkoutBuilder?
    private var hel = false // økten har gått uten avbrudd siden start, så klokkas egne tall for turen stemmer
    private(set) var siste = "" // til prøvene
    private static let skriver: Set<HKSampleType> = [HKObjectType.workoutType(), HKSeriesType.workoutRoute()]

    private var lov: HKAuthorizationStatus? // det siste svaret. Skjermene spør hvert sekund, og Helse kan være treg
    private var lovTid = Date.distantPast
    private var spoerOmLov = false
    var maaSpoerre: Bool { friskLov(); return HKHealthStore.isHealthDataAvailable() && lov == .notDetermined }
    var nei: Bool { friskLov(); return !HKHealthStore.isHealthDataAvailable() || lov == .sharingDenied || spurt && lov == .notDetermined }
    private var spurt = false // lukker løperen spørsmålet uten å svare, er det et nei for denne gang
    private var tilstand: [ObjectIdentifier: HKWorkoutSessionState] = [:] // det øktene har meldt. Å spørre en økt som henger, låser appen
    private var starter = false
    private var hengende: [ObjectIdentifier: HKWorkoutSession] = [:] // bedt om å slutte, men ikke meldt at de har gjort det
    /// En økt lar seg ikke avslutte. Startes en ny nå, låser hele Helse seg for appen. Lagringen virker så lenge ingen gjør det.
    var henger: Bool { return !hengende.isEmpty || hangFoer }
    private lazy var hangFoer = Okt.hangSist() // også da appen gikk forrige gang. Helse kan sitte igjen med økten til klokka er slått av og på
    private static let fil = URL.applicationSupportDirectory.appendingPathComponent("okart/okt-henger")

    /// Da klokka ble slått på, i sekunder siden 1970.
    private static var slaattPaa: Int {
        var t = timeval(), n = MemoryLayout<timeval>.size
        return sysctlbyname("kern.boottime", &t, &n, nil, 0) == 0 ? Int(t.tv_sec) : 0
    }

    private static func hangSist() -> Bool {
        let t = ((try? String(contentsOf: fil, encoding: .utf8)) ?? "").split(separator: " ").compactMap { Int($0) }
        return t.count == 2 && abs(t[0] - slaattPaa) < 120 && Date().timeIntervalSince1970 - Double(t[1]) < 12 * 3600
    }

    private func husk() {
        steg("husker at en økt henger")
        try? "\(Okt.slaattPaa) \(Int(Date().timeIntervalSince1970))".write(to: Okt.fil, atomically: true, encoding: .utf8)
    }

    /// Den hang likevel ikke.
    private func glem() {
        hangFoer = false
        try? FileManager.default.removeItem(at: Okt.fil)
    }
    var gaar: Bool { return okt.map { tilstand[ObjectIdentifier($0)] == .running } ?? false }

    override init() {
        super.init()
        friskLov()
    }

    /// Spør om lov i bakgrunnen, høyst én gang i sekundet.
    private func friskLov() {
        guard !spoerOmLov, -lovTid.timeIntervalSinceNow > 1 else { return }
        spoerOmLov = true
        Task {
            let svar = try? await Okt.ute(60) { HKHealthStore().authorizationStatus(for: HKObjectType.workoutType()) }
            spoerOmLov = false
            lovTid = Date()
            if let svar { lov = svar }
        }
    }

    func spoer() async {
        guard maaSpoerre else { return }
        try? await innen(120) { try await self.helse.requestAuthorization(toShare: Okt.skriver, read: []) } // løperen må få tid til å lese
        for _ in 0..<20 where lov == .notDetermined { // svaret kan komme litt etter
            lovTid = .distantPast
            friskLov()
            try? await Task.sleep(for: .milliseconds(100))
        }
        spurt = true
    }

    /// Bare når løperen har slått på pulsen selv.
    func spoerPuls() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await innen(120) { try await self.helse.requestAuthorization(toShare: Okt.skriver, read: [HKQuantityType(.heartRate)]) }
    }

    var puls: Int? {
        guard gaar, hel, let q = bygger?.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity() else { return nil }
        return Int(q.doubleValue(for: .count().unitDivided(by: .minute())).rounded())
    }

    private var oppsett: HKWorkoutConfiguration {
        let o = HKWorkoutConfiguration()
        o.activityType = .running
        o.locationType = .outdoor
        return o
    }

    /// Kall som venter på Helse, gjøres aldri på hovedtråden. Henger ett av dem, skal løperen ikke merke det.
    private static func ute<T>(_ sekunder: Double, _ gjor: @escaping @Sendable () throws -> T) async throws -> T {
        return try await innen(sekunder) {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, any Error>) in
                DispatchQueue.global(qos: .userInitiated).async { c.resume(with: Result { try gjor() }) }
            }
        }
    }

    /// Svarer false når klokka ikke lar appen ha en økt.
    func start(_ tur: String, _ fra: Int64, videre: Bool) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), !gaar, !starter else { return gaar }
        starter = true
        defer { starter = false }
        for _ in 0..<50 where !hengende.isEmpty { try? await Task.sleep(for: .milliseconds(100)) } // vanligvis er den gamle borte etter to sekunder
        if henger { steg("den forrige økten henger, så løpet går uten"); return false }
        let helse = helse, oppsett = oppsett
        if videre, okt == nil, let gammel = try? await innen(8, { try await helse.recoverActiveWorkoutSession() }) { // appen krasjet, men klokka holdt økten i gang
            let q = try? await Okt.ute(4) { () -> (HKLiveWorkoutBuilder, HKWorkoutSessionState, Date?) in
                let b = gammel.associatedWorkoutBuilder()
                gammel.delegate = self
                b.dataSource = HKLiveWorkoutDataSource(healthStore: helse, workoutConfiguration: gammel.workoutConfiguration)
                return (b, gammel.state, b.startDate)
            }
            if let q {
                okt = gammel
                bygger = q.0
                tilstand[ObjectIdentifier(gammel)] = q.1
                hel = abs((q.2?.timeIntervalSince1970 ?? 0) - Double(fra) / 1000) < 5
                if q.1 == .running { return true }
            }
        }
        kast()
        let forSent = Flagg()
        do {
            let start = Date()
            let (ny, b) = try await Okt.ute(8) { () -> (HKWorkoutSession, HKLiveWorkoutBuilder) in
                let ny = try HKWorkoutSession(healthStore: helse, configuration: oppsett)
                let b = ny.associatedWorkoutBuilder()
                b.dataSource = HKLiveWorkoutDataSource(healthStore: helse, workoutConfiguration: oppsett)
                ny.delegate = self
                ny.startActivity(with: start)
                if forSent.paa { Okt.slipp(ny, b) } // ingen venter på den lenger
                return (ny, b)
            }
            okt = ny
            bygger = b
            do {
                try await innen(8) {
                    try await b.beginCollection(at: start)
                    try await b.addMetadata(Okt.merket(tur))
                }
                if okt === ny { hel = !videre }
            } catch is Treg { siste = "treg start" } // turen lages da av det appen selv vet
            for _ in 0..<30 where !gaar && okt === ny { try? await Task.sleep(for: .milliseconds(100)) }
            if !gaar, okt === ny { hangFoer = true; husk() }
            return gaar // kom økten aldri i gang, må posisjonen holde appen våken med armen nede
        } catch {
            forSent.paa = true
            if error is Treg { hangFoer = true; husk() }
            siste = "\(error)"
            kast()
            return false
        }
    }

    func kast() {
        if okt != nil || bygger != nil { steg("kaster økten") }
        Okt.slipp(okt, bygger)
        if let okt {
            let hvem = ObjectIdentifier(okt)
            if let t = tilstand[hvem], t != .ended, t != .notStarted {
                hengende[hvem] = okt
                Task {
                    try? await Task.sleep(for: .seconds(6))
                    if hengende[hvem] != nil { husk() }
                }
            }
            tilstand[hvem] = nil
        }
        okt = nil
        bygger = nil
        hel = false
    }

    /// Kaster og avslutter en økt. Begge kallene venter på Helse, og kan bli stående. Derfor aldri på hovedtråden, for da står hele appen.
    private nonisolated static func slipp(_ o: HKWorkoutSession?, _ b: HKLiveWorkoutBuilder?) {
        nonisolated(unsafe) let o = o, b = b
        DispatchQueue.global(qos: .userInitiated).async {
            #if DEBUG
            if Prove.henger { Thread.sleep(forTimeInterval: 90) }
            #endif
            b?.discardWorkout() // før økten avsluttes, ellers kan klokka lagre den selv
            o?.end()
        }
    }

    // ---------- lagre turen ----------
    // Helse svarer av og til sent, og en sjelden gang ikke i det hele tatt. Derfor har hvert kall en frist. Løperen ser tidene sine uansett.
    // Etter en økt som henger, kan Helse være stille en stund for alt som går gjennom den samme HKHealthStore. Alt utenom økten får derfor en ny.
    private static let kort = 10.0
    private var nyHelse: HKHealthStore? // må leve til lagringen er ferdig
    private static let lang = 30.0 // selve lagringen. Løperen venter ikke så lenge, men kommer svaret, sier klokka fra

    /// Så mange turer med dette merket ligger i Trening. En app får alltid se det den har lagret selv. nil når Helse ikke svarer.
    func antall(_ id: String) async -> Int? {
        return await antall(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id]))
    }

    #if DEBUG
    /// Alle turene appen har lagret, og hvor mange av dem som er ulike.
    func alle() async -> (Int, Int)? {
        let sok = HKSampleQueryDescriptor(predicates: [.workout(HKQuery.predicateForObjects(from: .default()))], sortDescriptors: [], limit: 1000)
        guard let t = try? await innen(Okt.kort, { try await sok.result(for: HKHealthStore()) }) else { return nil }
        return (t.count, Set(t.map { $0.metadata?[HKMetadataKeySyncIdentifier] as? String ?? $0.uuid.uuidString }).count)
    }
    #endif

    private func antall(_ hvilke: NSPredicate) async -> Int? {
        let sok = HKSampleQueryDescriptor(predicates: [.workout(hvilke)], sortDescriptors: [], limit: 100)
        do {
            return try await innen(Okt.kort) { try await sok.result(for: HKHealthStore()).count }
        } catch {
            siste = "\(error)"
            return nil
        }
    }

    /// Lagrer turen med én runde per post, og sporet når løperen har sagt ja til det også.
    /// Merket er det samme hver gang. Kommer to forsøk fram, beholder Helse bare det ene.
    func skriv(_ tur: Tur) async -> Lagresvar {
        steg("spør om lov")
        let svar = try? await Okt.ute(3) { HKHealthStore().authorizationStatus(for: HKObjectType.workoutType()) }
        if svar == nil { steg("svarer ikke om lov, bruker det forrige svaret") }
        lov = svar ?? lov
        guard lov == nil || lov == .sharingAuthorized else { siste = "ikke lov"; return .ikkeLov }
        let levende = hel ? bygger : nil, gammel = okt
        if levende == nil { kast() } // økten ble avbrutt, for eksempel fordi klokka gikk tom. Da lages turen av det appen selv vet
        okt = nil
        bygger = nil
        hel = false
        defer { if let gammel { tilstand[ObjectIdentifier(gammel)] = nil } }
        var ferdig: Klar?
        if let levende, let gammel {
            do {
                ferdig = try await avslutt(gammel, levende, tur)
            } catch { // økten henger av og til her. Ingenting er skrevet ennå, så turen lages på nytt av det appen selv vet
                siste = "\(error)"
                steg("økten henger: \(error)")
                hengende[ObjectIdentifier(gammel)] = gammel
                husk()
                Okt.slipp(gammel, levende)
            }
        }
        do {
            let q: Klar
            if let ferdig { q = ferdig } else { q = try await lagSelv(tur) }
            steg("lagrer")
            let trening = try await innen(Okt.lang) { () async throws -> HKWorkout? in
                #if DEBUG
                return try await Prove.helse { try await q.b.finishWorkout() }
                #else
                return try await q.b.finishWorkout()
                #endif
            }
            guard let trening else { siste = "klokka var låst"; return .lagret } // turen er lagret, men sporet kan ikke legges til nå
            siste = "\(Int(trening.duration)) s, \(q.runder) runder\(q.levende ? "" : ", laget selv")"
            steg("sporet")
            if (try? await innen(Okt.sporfrist(tur.spor.count), { try await self.leggSpor(tur, trening) })) == true { siste += ", spor" }
            return .lagret
        } catch {
            siste = "\(error)"
            return .feil
        }
    }

    /// En tur som er klar til å lagres.
    private struct Klar { let b: HKWorkoutBuilder; let runder: Int; let levende: Bool }

    private func avslutt(_ gammel: HKWorkoutSession, _ b: HKLiveWorkoutBuilder, _ tur: Tur) async throws -> Klar {
        let hvem = ObjectIdentifier(gammel)
        steg("avslutter økten, som er i \(tilstand[hvem]?.rawValue ?? -1)")
        #if DEBUG
        if Prove.henger, !Prove.hengt { Prove.hengt = true; throw Treg() }
        #endif
        if tilstand[hvem] != .ended { Okt.slipp(gammel, nil) }
        for _ in 0..<40 where tilstand[hvem] != .ended { try? await Task.sleep(for: .milliseconds(100)) }
        steg("økten er i \(tilstand[hvem]?.rawValue ?? -1)")
        guard tilstand[hvem] == .ended else { throw Treg() } // lagres den før den er avsluttet, svarer Helse av og til aldri
        return try await innen(6) { try await self.fyll(b, tur, true) }
    }

    private func lagSelv(_ tur: Tur) async throws -> Klar {
        let ny = HKHealthStore()
        nyHelse = ny
        let b = HKWorkoutBuilder(healthStore: ny, configuration: oppsett, device: .local())
        steg("lager turen selv")
        return try await innen(Okt.kort) {
            try await b.beginCollection(at: Date(ms: tur.start))
            return try await self.fyll(b, tur, false)
        }
    }

    private func fyll(_ b: HKWorkoutBuilder, _ tur: Tur, _ levende: Bool) async throws -> Klar {
        let slutt = Date(ms: tur.slutt)
        var runder: [HKWorkoutEvent] = [], forrige = b.startDate ?? Date(ms: tur.start)
        for t in tur.poster.map({ Date(ms: $0) }) where t > forrige && t <= slutt {
            runder.append(HKWorkoutEvent(type: .lap, dateInterval: DateInterval(start: forrige, end: t), metadata: nil))
            forrige = t
        }
        steg("runder")
        if !runder.isEmpty { try await b.addWorkoutEvents(runder) }
        steg("merket")
        if !levende || b.metadata[HKMetadataKeySyncIdentifier] as? String != tur.id { try await b.addMetadata(Okt.merket(tur.id, levende ? 1 : 2)) }
        steg("slutten")
        try await b.endCollection(at: slutt)
        return Klar(b: b, runder: runder.count, levende: levende)
    }

    /// To turer med samme merke blir til én, og den med høyest nummer vinner. Turen appen lager selv, er alltid hel.
    private static func merket(_ tur: String, _ nummer: Int = 1) -> [String: Any] { return [HKMetadataKeySyncIdentifier: tur, HKMetadataKeySyncVersion: nummer] }

    var sier: (String) -> Void = { _ in }
    private func steg(_ t: String) { sier("Helse: \(t)") }

    /// Sekunder Helse får på sporet. Et langt spor trenger mer enn et kort, ellers blir turen lagret uten.
    private static func sporfrist(_ steder: Int) -> Double { return 6 + Double(steder) / 500 }

    private func leggSpor(_ tur: Tur, _ trening: HKWorkout) async throws -> Bool {
        let helse = HKHealthStore()
        nyHelse = helse
        guard tur.spor.count > 1, try await Okt.ute(3, { helse.authorizationStatus(for: HKSeriesType.workoutRoute()) }) == .sharingAuthorized else { return false }
        let rute = HKWorkoutRouteBuilder(healthStore: helse, device: nil)
        for fra in stride(from: 0, to: tur.spor.count, by: 1000) { // litt om gangen, for et langt løp har mange tusen steder
            try await rute.insertRouteData(tur.spor[fra..<min(fra + 1000, tur.spor.count)].map {
                CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon), altitude: 0, horizontalAccuracy: $0.feil, verticalAccuracy: -1, timestamp: Date(ms: $0.punkt.tid))
            })
        }
        _ = try await rute.finishRoute(with: trening, metadata: nil)
        return true
    }

    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo ny: HKWorkoutSessionState, from foer: HKWorkoutSessionState, date: Date) {
        let hvem = ObjectIdentifier(s)
        Task { @MainActor in
            tilstand[hvem] = ny
            if ny == .ended, hengende.removeValue(forKey: hvem) != nil { tilstand[hvem] = nil; if hengende.isEmpty { glem() } }
            if ny == .running { glem() }
            steg("økten går fra \(foer.rawValue) til \(ny.rawValue)")
        }
    }
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) { // for eksempel fordi en annen treningsapp tok over
        Task { @MainActor in
            guard s === okt else { return }
            siste = "\(error)"
            hel = false
        }
    }
}

extension Date {
    init(ms: Int64) { self.init(timeIntervalSince1970: Double(ms) / 1000) }
}

private final class Flagg: @unchecked Sendable {
    var paa = false
}

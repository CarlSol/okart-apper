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

    private var status: HKAuthorizationStatus { return helse.authorizationStatus(for: HKObjectType.workoutType()) }
    var maaSpoerre: Bool { return HKHealthStore.isHealthDataAvailable() && status == .notDetermined }
    var nei: Bool { return !HKHealthStore.isHealthDataAvailable() || status == .sharingDenied || spurt && status == .notDetermined }
    private var spurt = false // lukker løperen spørsmålet uten å svare, er det et nei for denne gang
    var gaar: Bool { return okt?.state == .running }

    func spoer() async {
        guard maaSpoerre else { return }
        try? await innen(120) { try await self.helse.requestAuthorization(toShare: Okt.skriver, read: []) } // løperen må få tid til å lese
        for _ in 0..<20 where status == .notDetermined { try? await Task.sleep(for: .milliseconds(100)) } // svaret kan komme litt etter
        spurt = true
    }

    /// Bare når løperen har slått på pulsen selv.
    func spoerPuls() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await innen(120) { try await self.helse.requestAuthorization(toShare: Okt.skriver, read: [HKQuantityType(.heartRate)]) }
    }

    var puls: Int? {
        guard let q = bygger?.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity() else { return nil }
        return Int(q.doubleValue(for: .count().unitDivided(by: .minute())).rounded())
    }

    private var oppsett: HKWorkoutConfiguration {
        let o = HKWorkoutConfiguration()
        o.activityType = .running
        o.locationType = .outdoor
        return o
    }

    /// Svarer false når klokka ikke lar appen ha en økt.
    func start(_ fra: Int64, videre: Bool) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), !gaar else { return gaar }
        if videre, okt == nil, let gammel = try? await innen(Okt.kort, { try await self.helse.recoverActiveWorkoutSession() }) { // appen krasjet, men klokka holdt økten i gang
            okt = gammel
            bygger = gammel.associatedWorkoutBuilder()
            hel = abs((bygger?.startDate?.timeIntervalSince1970 ?? 0) - Double(fra) / 1000) < 5
            gammel.delegate = self
            bygger?.dataSource = HKLiveWorkoutDataSource(healthStore: helse, workoutConfiguration: gammel.workoutConfiguration)
            if gammel.state == .running { return true }
        }
        kast()
        do {
            let ny = try HKWorkoutSession(healthStore: helse, configuration: oppsett)
            let b = ny.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: helse, workoutConfiguration: oppsett)
            ny.delegate = self
            okt = ny
            bygger = b
            let start = Date()
            ny.startActivity(with: start)
            do {
                try await innen(Okt.kort) { try await b.beginCollection(at: start) }
                if okt === ny { hel = !videre }
            } catch is Treg { siste = "treg start" } // økten går likevel. Turen lages da av det appen selv vet
            return gaar || okt === ny
        } catch {
            siste = "\(error)"
            kast()
            return false
        }
    }

    func stopp() {
        okt?.end()
    }

    func kast() {
        okt?.delegate = nil
        okt?.end()
        bygger?.discardWorkout()
        okt = nil
        bygger = nil
        hel = false
    }

    // ---------- lagre turen ----------
    // Helse svarer av og til sent, og en sjelden gang ikke i det hele tatt. Derfor har hvert kall en frist.
    private static let kort = 8.0
    private static let lang = 30.0 // selve lagringen. Løperen venter ikke så lenge, men kommer svaret, sier klokka fra

    /// Så mange turer med dette merket ligger i Trening. En app får alltid se det den har lagret selv. nil når Helse ikke svarer.
    func antall(_ id: String) async -> Int? {
        return await antall(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id]))
    }

    #if DEBUG
    func alle() async -> Int? { return await antall(HKQuery.predicateForObjects(from: .default())) }
    #endif

    private func antall(_ hvilke: NSPredicate) async -> Int? {
        let sok = HKSampleQueryDescriptor(predicates: [.workout(hvilke)], sortDescriptors: [], limit: 100)
        do {
            return try await innen(Okt.kort) { try await sok.result(for: self.helse).count }
        } catch {
            siste = "\(error)"
            return nil
        }
    }

    /// Lagrer turen med én runde per post, og sporet når løperen har sagt ja til det også.
    /// Merket er det samme hver gang. Kommer to forsøk fram, beholder Helse bare det ene.
    func skriv(_ tur: Tur) async -> Lagresvar {
        guard status == .sharingAuthorized else { siste = "ikke lov"; return .ikkeLov }
        let start = Date(ms: tur.start), slutt = Date(ms: tur.slutt), levende = hel ? bygger : nil, gammel = okt
        if levende == nil { kast() } // økten ble avbrutt, for eksempel fordi klokka gikk tom. Da lages turen av det appen selv vet
        okt = nil
        bygger = nil
        hel = false
        defer { if levende != nil { gammel?.delegate = nil; gammel?.end() } }
        do {
            let b: HKWorkoutBuilder
            if let levende, let gammel {
                if gammel.state == .running || gammel.state == .paused {
                    gammel.stopActivity(with: Date())
                    for _ in 0..<30 where gammel.state != .stopped && gammel.state != .ended { try? await Task.sleep(for: .milliseconds(100)) }
                }
                b = levende
            } else {
                b = HKWorkoutBuilder(healthStore: helse, configuration: oppsett, device: .local())
                try await innen(Okt.kort) { try await b.beginCollection(at: start) }
            }
            var runder: [HKWorkoutEvent] = [], forrige = b.startDate ?? start
            for t in tur.poster.map({ Date(ms: $0) }) where t > forrige && t <= slutt {
                runder.append(HKWorkoutEvent(type: .lap, dateInterval: DateInterval(start: forrige, end: t), metadata: nil))
                forrige = t
            }
            let alle = runder
            if !alle.isEmpty { try await innen(Okt.kort) { try await b.addWorkoutEvents(alle) } }
            try await innen(Okt.kort) { try await b.addMetadata([HKMetadataKeySyncIdentifier: tur.id, HKMetadataKeySyncVersion: 1]) }
            try await innen(Okt.kort) { try await b.endCollection(at: slutt) }
            let trening = try await innen(Okt.lang) { () async throws -> HKWorkout? in
                #if DEBUG
                return try await Prove.helse { try await b.finishWorkout() }
                #else
                return try await b.finishWorkout()
                #endif
            }
            guard let trening else { siste = "klokka var låst"; return .lagret } // turen er lagret, men sporet kan ikke legges til nå
            siste = "\(Int(trening.duration)) s, \(alle.count) runder"
            if (try? await innen(Okt.kort / 2, { try await self.leggSpor(tur, trening) })) == true { siste += ", spor" }
            return .lagret
        } catch {
            siste = "\(error)"
            return .feil
        }
    }

    private func leggSpor(_ tur: Tur, _ trening: HKWorkout) async throws -> Bool {
        guard helse.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized, tur.spor.count > 1 else { return false }
        let rute = HKWorkoutRouteBuilder(healthStore: helse, device: nil)
        try await rute.insertRouteData(tur.spor.map {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon), altitude: 0, horizontalAccuracy: $0.feil, verticalAccuracy: -1, timestamp: Date(ms: $0.punkt.tid))
        })
        _ = try await rute.finishRoute(with: trening, metadata: nil)
        return true
    }

    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo ny: HKWorkoutSessionState, from foer: HKWorkoutSessionState, date: Date) {}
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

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
        try? await helse.requestAuthorization(toShare: Okt.skriver, read: [])
        for _ in 0..<20 where status == .notDetermined { try? await Task.sleep(for: .milliseconds(100)) } // svaret kan komme litt etter
        spurt = true
    }

    /// Bare når løperen har slått på pulsen selv.
    func spoerPuls() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try? await helse.requestAuthorization(toShare: Okt.skriver, read: [HKQuantityType(.heartRate)])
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
        if videre, okt == nil, let gammel = try? await helse.recoverActiveWorkoutSession() { // appen krasjet, men klokka holdt økten i gang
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
            try await b.beginCollection(at: start)
            hel = !videre
            return true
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

    /// Lagrer turen med én runde per post, og sporet når løperen har sagt ja til det også.
    func lagre(_ tur: Tur) async -> Bool {
        guard status == .sharingAuthorized else { siste = "ikke lov"; return false }
        let start = Date(ms: tur.start), slutt = Date(ms: tur.slutt)
        do {
            let b: HKWorkoutBuilder
            if hel, let levende = bygger {
                okt?.end()
                b = levende
            } else { // økten ble avbrutt, for eksempel fordi klokka gikk tom. Da lages turen av det appen selv vet
                kast()
                b = HKWorkoutBuilder(healthStore: helse, configuration: oppsett, device: .local())
                try await b.beginCollection(at: start)
            }
            var runder: [HKWorkoutEvent] = [], forrige = b.startDate ?? start
            for t in tur.poster.map({ Date(ms: $0) }) where t > forrige && t <= slutt {
                runder.append(HKWorkoutEvent(type: .lap, dateInterval: DateInterval(start: forrige, end: t), metadata: nil))
                forrige = t
            }
            if !runder.isEmpty { try await b.addWorkoutEvents(runder) }
            try await b.endCollection(at: slutt)
            let trening = try await b.finishWorkout()
            okt = nil
            bygger = nil
            hel = false
            guard let trening else { siste = "klokka var låst"; return true } // turen er lagret, men sporet kan ikke legges til nå
            siste = "\(Int(trening.duration)) s, \(runder.count) runder"
            if helse.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized, tur.spor.count > 1 {
                let rute = HKWorkoutRouteBuilder(healthStore: helse, device: nil)
                try? await rute.insertRouteData(tur.spor.map {
                    CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon), altitude: 0, horizontalAccuracy: $0.feil, verticalAccuracy: -1, timestamp: Date(ms: $0.punkt.tid))
                })
                if (try? await rute.finishRoute(with: trening, metadata: nil)) != nil { siste += ", spor" }
            }
            return true
        } catch {
            siste = "\(error)"
            return false
        }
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

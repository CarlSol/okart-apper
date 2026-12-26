import CoreLocation
import Foundation

/// GPS-en og kompasset.
@MainActor
final class Posisjon: NSObject, CLLocationManagerDelegate {
    var nytt: (CLLocation) -> Void = { _ in }
    var retning: (Double?) -> Void = { _ in }
    var feilet: (Error) -> Void = { _ in }
    private let m = CLLocationManager()
    private var vil = false
    private var svar: CheckedContinuation<Void, Never>?
    private var serEtter = false

    override init() {
        super.init()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyBest
        m.distanceFilter = kCLDistanceFilterNone
        m.activityType = .fitness
        m.headingFilter = 5
    }

    var maaSpoerre: Bool { return m.authorizationStatus == .notDetermined }
    var nei: Bool { return m.authorizationStatus == .denied || m.authorizationStatus == .restricted }
    var upresis: Bool { return !maaSpoerre && !nei && m.accuracyAuthorization == .reducedAccuracy }

    func spoer() async {
        guard maaSpoerre else { return }
        await withCheckedContinuation { c in
            svar = c
            m.requestWhenInUseAuthorization()
        }
    }

    func paa(_ v: Bool) {
        vil = v
        if v { m.startUpdatingLocation() } else { m.stopUpdatingLocation() }
    }

    /// Bare når treningsøkten ikke går: da er dette det eneste som lar appen se postene med armen nede.
    /// Appen krasjer hvis dette slås på uten at Info.plist sier at den bruker posisjon i bakgrunnen.
    func bakgrunn(_ v: Bool) {
        let kan = (Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("location") ?? false
        if kan { m.allowsBackgroundLocationUpdates = v }
    }

    func kompass(_ v: Bool) {
        guard v != serEtter, CLLocationManager.headingAvailable() else { return }
        serEtter = v
        if v { m.startUpdatingHeading() } else { m.stopUpdatingHeading(); retning(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            guard !maaSpoerre else { return }
            svar?.resume()
            svar = nil
            if vil { m.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations nye: [CLLocation]) {
        MainActor.assumeIsolated {
            for p in nye.sorted(by: { $0.timestamp < $1.timestamp }) { nytt(p) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading r: CLHeading) {
        MainActor.assumeIsolated {
            retning(r.headingAccuracy >= 0 && r.headingAccuracy <= 45 ? r.magneticHeading * .pi / 180 : nil) // nord på kartet er magnetisk nord
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { // GPS-en prøver videre selv
        MainActor.assumeIsolated { feilet(error) }
    }
}

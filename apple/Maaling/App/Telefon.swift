import AVFoundation
import CoreLocation
import LocalAuthentication
import UIKit

/// Det vi trenger å vite om telefonen. Ingenting her sier hvem som eier den.
@MainActor
enum Telefon {
    static var modell: String {
        var u = utsname()
        uname(&u)
        let navn = withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"].map { "Simulator, \($0)" } ?? navn
    }

    static var rader: [Rad] {
        let info = Bundle.main.infoDictionary
        return [
            Rad(hva: "Telefon", svar: modell),
            Rad(hva: "iOS", svar: UIDevice.current.systemVersion),
            Rad(hva: "Måleappen", svar: "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"),
            Rad(hva: "Kode på låseskjermen", svar: harKode ? "Ja" : "Nei"),
        ]
    }

    /// Simulatoren sier at den har kode, men låser aldri filene.
    static var harKode: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        #endif
    }

    static var lader: Bool {
        UIDevice.current.isBatteryMonitoringEnabled = true
        return [.charging, .full].contains(UIDevice.current.batteryState)
    }

    /// Batteriet i prosent, eller -1 når telefonen ikke sier det.
    static var batteri: Int {
        UIDevice.current.isBatteryMonitoringEnabled = true
        return UIDevice.current.batteryLevel < 0 ? -1 : Int((UIDevice.current.batteryLevel * 100).rounded())
    }

    /// Hva som må ordnes før målingen er noe verdt.
    static var maaRettes: [String] {
        var ut: [String] = []
        if lader { ut.append("Ta ut laderen. Mens telefonen lader, sparer den ikke strøm, og da teller ikke målingen.") }
        if batteri >= 0 && batteri < 25 { ut.append("Lad telefonen først. Den har \(batteri) % igjen.") }
        if AVAudioSession.sharedInstance().outputVolume < 0.3 { ut.append("Skru opp lyden med knappen på siden.") }
        return ut
    }

    /// 0 låst, 1 appen synes, 2 en annen app eller Hjem-skjermen.
    /// En iPhone sier ikke om skjermen er av, men den låser filene når den er låst. Uten kode gjør den ikke det, og da regner vi med at den er låst når appen ikke synes.
    static func skjerm(harKode: Bool) -> Int {
        if UIApplication.shared.applicationState != .background { return 1 }
        return !harKode || !UIApplication.shared.isProtectedDataAvailable ? 0 : 2
    }
}

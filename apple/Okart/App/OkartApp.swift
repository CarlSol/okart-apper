import UIKit
import UserNotifications

/// Starter appen. Selve løpet ligger i Motor og nettsiden i Skall. Motor kan gå uten at noen skjerm er åpen, når telefonen starter appen igjen midt i et løp.
@main
final class OkartApp: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Krok.start()
        Motor.den.oppstart()
        #if PROVE
        application.shortcutItems = Proveside.ikoner
        #endif
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = Vindu.self
        return c
    }

    func applicationWillTerminate(_ application: UIApplication) { Motor.den.lukkes() }

    /// Står appen på skjermen, sier siden det som skal sies.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler ferdig: @escaping (UNNotificationPresentationOptions) -> Void) { ferdig([]) }

    /// Løperen eller barnet trykket på varselet.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler ferdig: @escaping () -> Void) {
        let id = response.notification.request.identifier
        if response.actionIdentifier == Varsler.STOPP { Motor.den.tur.stopp() } else if Varsler.gjelderTrygg(id) { Vindu.skall?.apneTrygg() } else if Varsler.gjelderTur(id) { Vindu.skall?.apneTuren() } else { Vindu.skall?.apneLopet() }
        ferdig()
    }
}

/// Vinduet. Det finnes bare ett.
final class Vindu: UIResponder, UIWindowSceneDelegate {
    private(set) static weak var skall: Skall?
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let s = Skall(forst: lenke(options.userActivities.first) ?? ikon(options.shortcutItem))
        Vindu.skall = s
        window = UIWindow(windowScene: scene)
        window?.rootViewController = s
        window?.makeKeyAndVisible()
        ristprove(options.shortcutItem)
    }

    func sceneWillEnterForeground(_ scene: UIScene) { Motor.den.synes = true }
    func sceneDidEnterBackground(_ scene: UIScene) { Motor.den.synes = false }

    /// En lenke til en løype eller en innlogging, åpnet fra en annen app.
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        if let url = lenke(userActivity) { Vindu.skall?.apneHvisNy(url) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        if let url = ikon(shortcutItem) { Vindu.skall?.apneHvisNy(url) }
        ristprove(shortcutItem)
        completionHandler(true)
    }

    private func lenke(_ a: NSUserActivity?) -> String? {
        guard a?.activityType == NSUserActivityTypeBrowsingWeb, let url = a?.webpageURL?.absoluteString, vei(url, prove: Skall.PROVE) == .her else { return nil }
        return url
    }

    private func ikon(_ i: UIApplicationShortcutItem?) -> String? {
        guard Skall.PROVE, let sti = i?.type, sti.hasPrefix("/") else { return nil }
        return VAAR + sti
    }

    private func ristprove(_ i: UIApplicationShortcutItem?) {
        #if PROVE
        if i?.type == Ristprove.IKON { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Vindu.skall.map(Ristprove.start) } }
        #endif
    }
}

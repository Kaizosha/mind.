import InterfaceKit
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Appearance and haptics can also be changed on the app's page in the Settings app.
        InterfacePreferences.synchronizeWithSystemSettings()
        if !Launch.current.isTesting {
            // A button in the Live Activity can have the system start the app with no window at all. The
            // app's parts are made for it then, as a window would have made them.
            ActivityCommands.prepare = { _ = Hub.shared }
        }
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

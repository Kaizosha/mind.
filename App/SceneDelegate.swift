import InterfaceKit
import UIKit

/// The app opens the way every Kaizōsha app does: the opening, which here is the app's own mark, and the
/// first time the kit's mark above the Start sheet. From then on the opening gives way to Home. What stands
/// on the screen is built in MindInterface; this file puts it in the window, hands it what the app was
/// opened for, and tells the Hub when the app comes and goes.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var interface: MindInterface?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        // Shows for a moment past the edge of a screen that is turned. Without a color it is black.
        window.backgroundColor = .systemBackground
        if Launch.current.isTesting {
            // Hosting its own unit tests: nothing to show, and nothing to start.
            window.rootViewController = UIViewController()
        } else {
            // Opened from its icon for one thing, it goes straight to that.
            let asked = options.shortcutItem
            let interface = MindInterface(hub: Hub.shared, asked: asked != nil)
            self.interface = interface
            window.rootViewController = interface.first
            // The mark the Pilot knows this run of mind by: Apple's testing tools read a window's identifier,
            // and nothing a person sees or VoiceOver says comes of it. See PilotKey.
            window.accessibilityIdentifier = PilotKey.mark
            if let asked {
                interface.perform(asked)
            }
        }
        self.window = window
        window.makeKeyAndVisible()
        interface?.begin()
    }

    /// A quick action chosen while the app was already running.
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        completionHandler(interface?.perform(shortcutItem) ?? false)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Picks up anything changed on the app's page in the Settings app.
        InterfacePreferences.synchronizeWithSystemSettings()
        interface?.hub.cameToFront()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        interface?.hub.leftTheScreen()
    }
}

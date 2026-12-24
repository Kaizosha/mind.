import InterfaceKit
import UIKit

/// The app opens the way every Kaizōsha app does: the opening, then the mark above the Start sheet. What
/// stands on the screen is built in MindInterface; this file puts it in the window and tells the Hub when
/// the app comes and goes.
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
            let interface = MindInterface(hub: Hub.shared)
            self.interface = interface
            window.rootViewController = interface.launch
            // The mark the Pilot knows this run of mind by: Apple's testing tools read a window's identifier,
            // and nothing a person sees or VoiceOver says comes of it. See PilotKey.
            window.accessibilityIdentifier = PilotKey.mark
        }
        self.window = window
        window.makeKeyAndVisible()
        interface?.begin()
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

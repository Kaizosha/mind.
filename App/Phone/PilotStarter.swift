import UIKit

/// Starts the Pilot from the iPhone itself.
///
/// The Pilot lives in an app of its own, the one Xcode wraps a UI test in, and it begins to serve as soon
/// as that app is opened. iOS gives one app no public way to open another that has no address to be opened
/// by, so a build made on a Mac for an iPhone asks the system's own list of apps. That is not something an
/// app may ship with: a build for TestFlight or the App Store is made without it, and there the person
/// opens the Pilot from the Home Screen.
@MainActor
enum PilotStarter {
    /// The app Xcode wraps the Pilot in.
    static var identifier: String {
        (Bundle.main.bundleIdentifier ?? "org.kaizosha.mind") + ".Pilot.xctrunner"
    }

    /// Whether this build can open the Pilot's app by itself.
    nonisolated static var canOpen: Bool {
        #if DEBUG && !targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }

    /// How the Pilot comes to be running.
    enum Way: Sendable {
        /// A simulator's Pilot is a test that the Mac holds up.
        case mac
        /// mind. opens the Pilot's app itself.
        case mind
        /// The person opens the Pilot's app from the Home Screen.
        case person
    }

    /// How it comes to be running in this build. What is said about starting it goes by this, so that
    /// nobody is sent to a button their build does not have.
    nonisolated static var way: Way {
        #if targetEnvironment(simulator)
        .mac
        #else
        canOpen ? .mind : .person
        #endif
    }

    /// Opens the Pilot's app. False when iOS would not, which is also what it says when the app is not installed.
    static func open() -> Bool {
        #if DEBUG && !targetEnvironment(simulator)
        guard let kind = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type else { return false }
        let shared = NSSelectorFromString("defaultWorkspace")
        let opening = NSSelectorFromString("openApplicationWithBundleID:")
        guard kind.responds(to: shared),
              let workspace = kind.perform(shared)?.takeUnretainedValue() as? NSObject,
              workspace.responds(to: opening)
        else { return false }
        typealias Opening = @convention(c) (NSObject, Selector, NSString) -> Bool
        let method: IMP = workspace.method(for: opening)
        return unsafeBitCast(method, to: Opening.self)(workspace, opening, identifier as NSString)
        #else
        return false
        #endif
    }
}

import Foundation

/// What the app remembers of its own beginnings: whether Start has been passed, and which version's news
/// has been seen.
@MainActor
enum Startup {
    private static let passed = "startup.passedStart"
    private static let seen = "startup.seenVersion"

    /// Whether Start stands on the screen after the opening. It does once, the first time.
    static func showsStart(_ launch: Launch, store: UserDefaults = .standard) -> Bool {
        launch.start ?? !store.bool(forKey: passed)
    }

    /// The person has passed Start. A run that was told whether to show it leaves nothing behind.
    static func passStart(_ launch: Launch, version: String, store: UserDefaults = .standard) {
        guard launch.start == nil else { return }
        store.set(true, forKey: passed)
        // Whoever has just read Start is not shown what is new as well.
        store.set(version, forKey: seen)
    }

    /// Whether this version has news that the person has not been shown: they passed Start in an earlier one.
    static func owesNews(_ launch: Launch, version: String, store: UserDefaults = .standard) -> Bool {
        guard launch.start == nil, store.bool(forKey: passed) else { return false }
        return store.string(forKey: seen) != version
    }

    static func sawNews(version: String, store: UserDefaults = .standard) {
        store.set(version, forKey: seen)
    }
}

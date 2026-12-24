import Foundation

/// What the app remembers of its own beginnings: whether Start has been passed, which version's news has
/// been seen, and whether Setup has.
@MainActor
enum Startup {
    private static let passed = "startup.passedStart"
    private static let seen = "startup.seenVersion"
    private static let setUp = "startup.sawSetup"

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

    /// Whether Setup has yet to be seen. Until it has, it comes up by itself on the way to a conversation
    /// whatever is ready: it is where a person learns what there is to set up. That holds after an update
    /// as on a new install, for whoever passed Start before there was a Setup.
    static func owesSetup(_ launch: Launch, store: UserDefaults? = nil) -> Bool {
        !(store ?? choices(for: launch)).bool(forKey: setUp)
    }

    /// Setup has been on the screen. A run that was told whether to show it leaves nothing behind.
    static func sawSetup(_ launch: Launch, store: UserDefaults? = nil) {
        guard launch.setup == nil else { return }
        (store ?? choices(for: launch)).set(true, forKey: setUp)
    }

    /// Where that is remembered: with the choices, which a run may keep apart from the device's.
    private static func choices(for launch: Launch) -> UserDefaults {
        launch.forgetsChoices ? Preferences.scratch : .standard
    }
}

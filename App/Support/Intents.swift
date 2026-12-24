import AppIntents

/// What a shortcut leaves for the app to pick up once it is in front.
@MainActor
final class Summons {
    enum Kind: Equatable {
        /// Open listening.
        case listen
        /// Do this.
        case ask(String)
    }

    static let shared = Summons()

    private var waiting: Kind?

    /// Whether a shortcut has asked for something that nothing has picked up yet.
    var isWaiting: Bool { waiting != nil }

    /// Set by the app once it can answer. What was left before then is handed over at once.
    var answer: ((Kind) -> Void)? {
        didSet {
            if let answer, let waiting {
                self.waiting = nil
                answer(waiting)
            }
        }
    }

    func raise(_ kind: Kind) {
        if let answer {
            answer(kind)
        } else {
            waiting = kind
        }
    }
}

/// Opens mind with the microphone already live. Put on the Action Button, it is the one press that
/// starts a session from anywhere.
///
/// What Shortcuts shows of an action names no device. Apple reads these words when a build is uploaded,
/// and refuses a build whose description says iPhone.
struct TalkToMind: AppIntent {
    static let title: LocalizedStringResource = "Talk to mind."
    static let description: IntentDescription? = IntentDescription("Opens mind. listening, ready to be told what to do.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        Summons.shared.raise(.listen)
        return .result()
    }
}

/// Gives mind a task in words, from Shortcuts or Siri.
struct AskMind: AppIntent {
    static let title: LocalizedStringResource = "Ask mind."
    static let description: IntentDescription? = IntentDescription("Gives mind. something to do.")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Task", requestValueDialog: "What should it do?")
    var task: String

    @MainActor
    func perform() async throws -> some IntentResult {
        Summons.shared.raise(.ask(task))
        return .result()
    }
}

struct MindShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TalkToMind(),
            phrases: ["Talk to \(.applicationName)", "Open \(.applicationName) listening"],
            shortTitle: "Talk to mind.",
            systemImageName: "waveform"
        )
        AppShortcut(
            intent: AskMind(),
            phrases: ["Ask \(.applicationName)", "Ask \(.applicationName) to do something"],
            shortTitle: "Ask mind.",
            systemImageName: "hand.tap"
        )
    }
}

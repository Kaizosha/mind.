import InterfaceKit
import Observation
import UIKit

/// Every word the app shows on the kit's screens. The kit lays them out; write them here.
@MainActor
enum AppContent {
    static let name = "mind."

    /// The app's own pages. Until it has them, Kaizōsha's.
    static let terms = KaizoshaBrand.terms
    static let privacy = KaizoshaBrand.privacy

    // MARK: Start

    static func start(action: StartContent.Action) -> StartContent {
        StartContent(
            headline: ["Speak", "Your", "mind."],
            subtitle: "say it, and your \(Device.name.lowercased()) does it",
            primaryAction: action,
            secondaryAction: .init(symbol: "pencil.and.outline", title: "Preferences"),
            byline: "\(name) by",
            agreement: "By using \(name), you agree to:",
            terms: .init(title: "Terms of Service", url: terms),
            privacy: .init(title: "Privacy Policy", url: privacy)
        )
    }

    /// Start's wide action. It opens the conversation with the microphone live, and says what the
    /// microphone is doing now.
    static func speakAction(_ hub: Hub) -> StartContent.Action {
        let pilot = hub.pilot == nil ? "The Pilot is not running" : "The Pilot is ready"
        if hub.agent.isWorking {
            return .init(symbol: "ellipsis", title: "Working", value: pilot)
        }
        if hub.listener.isListening {
            return hub.listener.isResting
                ? .init(symbol: "moon.zzz", title: "Resting", value: pilot)
                : .init(symbol: "waveform", title: "Listening", value: pilot)
        }
        if hub.isMuted {
            // The session is kept and its microphone is off. A tap turns it on again.
            return .init(symbol: "mic.slash", title: "Paused", value: pilot)
        }
        return .init(symbol: "waveform", title: "Speak", value: pilot)
    }

    // MARK: Preferences

    /// Preferences, kept current: what it shows is read again each time it comes into view.
    static func preferencesScreen(_ hub: Hub) -> PreferencesViewController {
        // Search is decided when the screen is made, so it is made with its whole content.
        let screen = PreferencesViewController(content: preferences(hub))
        fill(screen, hub)
        screen.onWillAppear = { screen in
            // Back from a page: its choices are taken up, and the rows say what they are now.
            hub.adoptChoices()
            fill(screen, hub)
        }
        PilotFollower(screen: screen, hub: hub).follow()
        Task { await hub.checkPilot() }
        return screen
    }

    fileprivate static func fill(_ screen: PreferencesViewController, _ hub: Hub) {
        screen.content = preferences(hub) { [weak screen] in screen?.refresh() }
    }

    /// - Parameter refresh: Reads every switch again, for a choice that iOS has the last word on.
    static func preferences(_ hub: Hub, refresh: @escaping @MainActor () -> Void = {}) -> PreferencesContent {
        let choices = hub.preferences
        return PreferencesContent(
            title: "Preferences",
            sections: [
                .init(title: name, rows: [pilotStatus(hub)]),
                .init(title: "Make It Yours", rows: [
                    .page(title: "Model", value: choices.modelTitle, identifier: "preferences.model") { ModelPage(hub: hub) }
                        .keywords("claude anthropic api key server ollama openai apple intelligence on-device open speed screenshots"),
                    .note("Which model does the thinking: Claude, a server of your own, or one that runs on this \(Device.name)."),
                    .page(title: "Voice", value: choices.keepsListening ? "Stays Open" : "One Request", identifier: "preferences.voice") { VoicePage(hub: hub) }
                        .keywords("microphone listening wake name rest sounds speak aloud"),
                    .note("How it listens, when it rests, and whether it reads its answers aloud."),
                    .page(title: "Care", value: choices.confirms ? "Asks First" : "Does Not Ask", identifier: "preferences.care") { CarePage(hub: hub) }
                        .keywords("ask before send pay delete volume buttons stop steps"),
                    .note("What it asks before doing, and how it is stopped."),
                    .toggle(
                        title: "Live Activity",
                        identifier: "preferences.liveActivity",
                        isOn: { choices.liveActivity },
                        onChange: { on in
                            choices.liveActivity = on
                            hub.liveActivityChoiceChanged()
                        }
                    ).keywords("lock screen dynamic island"),
                    .note("Shows what it is doing on the Lock Screen and in the Dynamic Island, with buttons that stop it and turn the microphone off and on."),
                ]),
                .appearance(footer: "Use your device’s appearance, or keep \(name) light or dark."),
                // Haptics appears here on iPhone only; System Settings is always there.
                .system(hapticsNote: "Choose where \(name) uses haptic feedback. These choices stay on this device.", rows: [
                    .toggle(
                        title: "Notify When Done",
                        identifier: "preferences.notifies",
                        isOn: { choices.notifies },
                        onChange: { wanted in
                            guard wanted else {
                                choices.notifies = false
                                return
                            }
                            // Turning it on is what asks iOS for leave to post notifications.
                            Task {
                                choices.notifies = await Notifier.ask()
                                refresh()
                            }
                        }
                    ).keywords("notification answer"),
                    .note("Posts the answer as a notification when the app is not on the screen."),
                ]),
                .init(title: "Get Help", rows: [
                    .help(help),
                    .page(title: "The Pilot", identifier: "preferences.pilot") { PilotPage(hub: hub) }
                        .keywords("hands tap screen start mac restart"),
                ]),
                .init(title: "About", rows: [
                    .version(title: "App Version", content: version),
                    .webPage(title: "Terms of Service", url: terms, identifier: "preferences.terms"),
                    .webPage(title: "Privacy Policy", url: privacy, identifier: "preferences.privacy"),
                ]),
            ],
            credits: credits,
            searchPrompt: "Search Preferences"
        )
    }

    /// How the Pilot comes to be running, in this build.
    private static var pilotHint: String {
        #if targetEnvironment(simulator)
        "In the simulator it is started from the Mac, with Scripts/pilot start. The Pilot, under Get Help, says more."
        #else
        PilotStarter.canOpen
            ? "It is started when you ask for something. The Pilot, under Get Help, says more."
            : "Open mindPilot-Runner from the Home Screen to start it. The Pilot, under Get Help, says more."
        #endif
    }

    /// Whether mind. has its hands.
    private static func pilotStatus(_ hub: Hub) -> PreferencesRow {
        if hub.startingPilot {
            return .status(symbol: "hourglass", title: "Starting the Pilot", detail: "Its own app is in front for a moment, then this one comes back.", identifier: "preferences.status")
        }
        guard hub.pilotChecked else {
            return .status(symbol: "hourglass", title: "Looking for the Pilot", detail: "The Pilot is the part that looks at the screen and touches it.", identifier: "preferences.status")
        }
        if let pilot = hub.pilot {
            return .status(symbol: "checkmark.seal", title: "The Pilot Is Ready", detail: "It can see and work \(pilot.deviceName), on \(pilot.system).", identifier: "preferences.status")
        }
        return .status(
            symbol: "exclamationmark.circle",
            title: "The Pilot Is Not Running",
            detail: hub.pilotTrouble ?? pilotHint,
            identifier: "preferences.status"
        )
    }

    // MARK: How to Use

    static let help = HelpContent(
        title: "How to Use",
        searchPrompt: "Search Help",
        sections: [
            .init(title: "Getting Started", topics: [
                .init(
                    id: "start",
                    question: "How do I start?",
                    answer: "Tap Speak and say what you want, such as “Set a timer for ten minutes” or “What is on my calendar today?” \(name) opens the app it needs and works it for you, a tap at a time, then tells you what it found or did. You can type instead: the field is beneath the conversation."
                ),
                .init(
                    id: "pilot",
                    question: "What is the Pilot?",
                    answer: "\(name) is the part that listens and thinks. The Pilot is the part that looks at the screen and touches it. iOS lets no app reach into another, so the Pilot runs under Apple’s own tools for testing apps. It is an app of its own, called mindPilot-Runner on the Home Screen, which a Mac installs. \(PilotStarter.canOpen ? "It is started for you when it is needed." : "Open it from the Home Screen to start it.") After the \(Device.name) has been restarted it needs the Mac once: The Pilot, under Get Help in Preferences, says how."
                ),
                .init(
                    id: "model",
                    question: "Which model does the thinking?",
                    answer: "Choose one in Preferences, under Model. Claude is the most able and needs an API key from platform.claude.com. A server of your own can be anything that speaks OpenAI’s chat completions with tools, such as Ollama on a computer on your network. Apple Intelligence runs on this \(Device.name) with no key and no network. The models on the phone are far smaller: quick at short, plain tasks, and wrong more often on long ones."
                ),
            ]),
            .init(title: "Talking", topics: [
                .init(
                    id: "open",
                    question: "Does it keep listening?",
                    answer: "Yes, unless you turn Keep Listening off in Preferences, under Voice. One tap on Speak opens the microphone and it stays open, in other apps too. Say one thing after another, add to a task while it runs, and talk over an answer to cut it short."
                ),
                .init(
                    id: "name",
                    question: "How do I call it when it is resting?",
                    answer: "After half a minute of quiet it rests, and then it takes only what is said to it by name. Begin with “mind”, as in “mind, what time is it?”, or say “hey mind” anywhere. Because the name is an everyday word, “never mind”, “I don’t mind” and “mind you” do not wake it. What is not said to it is made out on this \(Device.name) and dropped."
                ),
                .init(
                    id: "stop",
                    question: "How do I stop it?",
                    answer: "Say “stop”, tap Stop in the conversation, or tap Stop in the Live Activity on the Lock Screen. In Preferences, under Care, you can make the volume buttons a brake as well. Coming back to \(name) while it works another app pauses it, so you can say what to change or let it carry on."
                ),
                .init(
                    id: "rest",
                    question: "How do I make it rest, or stop listening?",
                    answer: "Say “that’s all” to let it rest at once, and “stop listening” to turn the microphone off. Tapping the microphone button, or Mic Off in the Live Activity, turns it off too. That pauses the session and does not end it: the Live Activity stays, and Mic On there turns the microphone on again, from the Lock Screen as well. To end the session, touch and hold the microphone button, or tap the cross beside Mic On."
                ),
            ]),
            .init(title: "Care", topics: [
                .init(
                    id: "ask",
                    question: "What does it ask before doing?",
                    answer: "It stops and asks before it taps a control that says Send, Pay, Delete, Reset and the like. Allowing is always done by hand; saying “no” refuses. It reads those words in English only, so stay close when the phone is in another language."
                ),
                .init(
                    id: "leaves",
                    question: "What leaves this \(Device.name)?",
                    answer: "What you ask, and what is on the screen while it works, go to the model you chose: to Anthropic for Claude, to your own server for a compatible one, and nowhere for a model on this \(Device.name). An API key stays in this \(Device.name)’s keychain and goes only to the service it is for."
                ),
            ]),
            .init(title: "Shortcuts", topics: [
                .init(
                    id: "action",
                    question: "Can I start it from the Action Button?",
                    answer: "Yes. In the Settings app, under Action Button, choose Shortcut and pick Talk to \(name) One press then opens it listening, from anywhere."
                ),
                .init(
                    id: "siri",
                    question: "Can Siri or Shortcuts hand it a task?",
                    answer: "Yes. Ask \(name) takes a task in words, from the Shortcuts app or from Siri."
                ),
                .init(
                    id: "activity",
                    question: "What is the Live Activity for?",
                    answer: "While a session is on or work is under way, the Lock Screen and the Dynamic Island show what it is doing: listening, resting, thinking, or the step it is on. Stop is there, and so are Mic Off and Mic On, which pause the session and carry it on without opening \(name). Turn it off in Preferences, under Make It Yours."
                ),
            ]),
            .init(title: "Kaizōsha", topics: [
                .init(
                    id: "contact",
                    question: "How do I reach Kaizōsha?",
                    answer: "Write to support@kaizosha.org for help. Include your device, the app version and what happened."
                ),
            ]),
        ],
        expandedTopicIDs: ["start"]
    )

    // MARK: App Version

    static let version = VersionContent(
        subtitle: "What’s New in \(name)",
        menuTitle: "App Version",
        searchPrompt: "Search What’s New",
        releases: [
            .init(version: "1.0", sections: [
                .init(title: "First Release", features: [
                    .init(id: "works", title: "Works Your \(Device.name)", detail: "Say or type what you want. It opens the apps it needs, reads the screen, taps, types and scrolls, and tells you what it found or did."),
                    .init(id: "voice", title: "A Microphone That Stays Open", detail: "One tap opens it. Add to a task while it runs, talk over an answer, say “stop”. After a quiet spell it rests until it hears “mind”."),
                    .init(id: "models", title: "Your Choice of Model", detail: "Claude with your own API key, any server that speaks OpenAI’s chat completions, or a model that runs on this \(Device.name)."),
                    .init(id: "care", title: "Asks First", detail: "It stops before anything that sends, pays, deletes or resets, and waits for you to allow it by hand."),
                    .init(id: "activity", title: "Live Activity", detail: "What it is doing, on the Lock Screen and in the Dynamic Island. Stop stops the work. Mic Off pauses the session and Mic On carries it on, without opening \(name)."),
                    .init(id: "shortcuts", title: "Shortcuts", detail: "Talk to \(name) from the Action Button, and hand it tasks from Siri and the Shortcuts app."),
                ]),
            ]),
        ],
        expandedFeatureIDs: ["works"]
    )

    // MARK: Credits

    static let credits = CreditsContent.madeByKaizosha(paragraphs: [
        "Hi, I’m kon (Kaizō Konpaku). I make **mind.** on my own at **Kaizōsha**.",
        "You say what you want, and it works your \(Device.name) for you: it listens, thinks with the model you chose, and a Pilot looks at the screen and touches it.",
        "mind. is its own app. It is not made by, or connected to, *OpenAI*, *Anthropic* or *Apple*.",
    ])
}

/// Shows the Pilot as it is on a Preferences screen, for as long as that screen lives: the Pilot can be
/// started or stopped at any time. It holds itself until the first change after the screen has gone.
@MainActor
private final class PilotFollower {
    private weak var screen: PreferencesViewController?
    private let hub: Hub

    init(screen: PreferencesViewController, hub: Hub) {
        self.screen = screen
        self.hub = hub
    }

    func follow() {
        withObservationTracking {
            _ = hub.pilot == nil
            _ = hub.pilotChecked
            _ = hub.startingPilot
            _ = hub.pilotTrouble
        } onChange: {
            Task { @MainActor in
                guard let screen = self.screen else { return }
                AppContent.fill(screen, self.hub)
                self.follow()
            }
        }
    }
}

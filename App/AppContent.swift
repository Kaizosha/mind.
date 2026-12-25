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

    /// The version of this build as people read it, such as 1.0.
    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    // MARK: Start

    /// Start is shown once. Its wide action leads on to Home and into a conversation, with the microphone on.
    static let start = StartContent(
        headline: ["Speak", "Your", "mind."],
        subtitle: "say it, and your \(Device.name.lowercased()) does it",
        primaryAction: .init(symbol: "waveform", title: "Speak"),
        secondaryAction: .init(symbol: "questionmark", title: "How to Use"),
        byline: "\(name) by",
        agreement: "By using \(name), you agree to:",
        terms: .init(title: "Terms of Service", url: terms),
        privacy: .init(title: "Privacy Policy", url: privacy)
    )

    // MARK: Home

    /// The wide action beneath Home. It leads into the conversation with the microphone on, and says what
    /// the microphone and the work are doing now.
    static func homeAction(_ hub: Hub) -> (symbol: String, title: String) {
        if hub.agent.isWorking {
            return ("ellipsis", "Working")
        }
        if hub.listener.isListening {
            return hub.listener.isResting ? ("moon.zzz", "Resting") : ("waveform", "Listening")
        }
        if hub.isMuted {
            // The session is kept and its microphone is off. A tap turns it on again.
            return ("mic.slash", "Paused")
        }
        return ("waveform", "Speak")
    }

    /// What is new, as it is shown once after an update: App Version, with a button that leads on.
    static func newsScreen() -> VersionViewController {
        let screen = VersionViewController(content: version)
        screen.onContinue = { $0.dismissInterfaceSheet() }
        return screen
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
                    .page(title: "Conversations", value: choices.keepsConversations ? "Kept" : "Not Kept", identifier: "preferences.conversations") { ConversationsPage(hub: hub) }
                        .keywords("history home keep delete storage pinned"),
                    .note("Whether what you ask is kept on this \(Device.name), and the way to delete it all."),
                    .toggle(
                        title: "Live Activity",
                        identifier: "preferences.liveActivity",
                        isOn: { choices.liveActivity },
                        onChange: { on in
                            choices.liveActivity = on
                            hub.liveActivityChoiceChanged()
                        }
                    ).keywords("lock screen dynamic island"),
                    .note("Shows what it is doing on the Lock Screen and in the Dynamic Island, with buttons that stop it, turn the microphone off and on, and answer what it asks before a risky step."),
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
                    .page(title: "Setup", value: hub.readiness.summary, identifier: "preferences.setup") { SetupPage(hub: hub) }
                        .keywords("start begin first ready allow microphone speech model api key pilot"),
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
                    answer: "Tap Speak. The first time, Setup comes up: choose the model that does the thinking, allow the microphone, and see whether the Pilot is running. Then say what you want, such as “Set a timer for ten minutes” or “What is on my calendar today?” \(name) opens the app it needs and works it for you, a tap at a time, then tells you what it found or did. To type instead, tap New Conversation at the top of Home: the field is beneath the conversation."
                ),
                .init(
                    id: "setup",
                    question: "What does it take before I can ask?",
                    answer: "A model to think with, which is the one thing nothing can be asked without. The microphone and speech recognition, to speak: typing takes neither. And the Pilot, to work other apps: without it \(name) answers what you ask. Setup shows which of these are ready and leads to the rest. It comes up when Speak or Send finds something missing, and it is in Preferences, under Get Help."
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
            .init(title: "Conversations", topics: [
                .init(
                    id: "home",
                    question: "Where is what I asked before?",
                    answer: "On Home. Each conversation is kept there under the day it was last used, with what you asked and the last thing \(name) said. Tap one to read it again. Search finds a word in anything that was said, and the round button beneath Home puts them in another order, or in a list."
                ),
                .init(
                    id: "resume",
                    question: "Can I go on with an earlier conversation?",
                    answer: "Yes. Open it and ask, by voice or by typing. \(name) is told what was said before, in words. It does not see the old screens again, so it looks at the \(Device.name) afresh."
                ),
                .init(
                    id: "tidy",
                    question: "How do I pin, rename, share or delete one?",
                    answer: "Touch and hold it on Home, or open it and tap the button with three dots. A pinned conversation stays at the top. Sharing sends its words as plain text, to wherever you choose. Deleting cannot be undone."
                ),
                .init(
                    id: "keeping",
                    question: "Can I stop it keeping conversations?",
                    answer: "Yes. In Preferences, under Conversations, turn Keep Conversations off, and nothing new is kept. The same page says how much is kept and deletes it all. Conversations are kept on this \(Device.name) only, and pictures of the screen are never kept."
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
                    answer: "It stops and asks before it taps a control that says Send, Pay, Delete, Reset and the like. An answer is for that one step. In \(name) the question is a sheet. While it works another app the question comes in the Live Activity, in the Dynamic Island and on the Lock Screen, and you answer it there. When the step is at the very top of the screen, or the question is left for a quarter of a minute, \(name) opens and asks. Allow is red when the step pays, deletes or resets. Allowing is always done by hand; saying “no” refuses. It reads those words in English only, so stay close when the phone is in another language."
                ),
                .init(
                    id: "leaves",
                    question: "What leaves this \(Device.name)?",
                    answer: "What you ask, and what is on the screen while it works, go to the model you chose: to Anthropic for Claude, to your own server for a compatible one, and nowhere for a model on this \(Device.name). An API key stays in this \(Device.name)’s keychain and goes only to the service it is for. Conversations are kept on this \(Device.name) and nowhere else. When you go on with one, what was said in it goes to the model with what you ask."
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
                    answer: "While a session is on or work is under way, the Lock Screen and the Dynamic Island show what it is doing: listening, resting, thinking, or the step it is on. Stop is there, and so are Mic Off and Mic On, which pause the session and carry it on without opening \(name). A step that waits for your leave is asked about there, with Allow and Don’t Allow. Turn it off in Preferences, under Make It Yours."
                ),
            ]),
            .init(title: "Kaizōsha", topics: [
                .init(
                    id: "maker",
                    question: "Who makes \(name)?",
                    answer: "Kon, at Kaizōsha. \(name) is an app of its own: it is not made by, or connected to, Anthropic, OpenAI or Apple."
                ),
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
                    .init(id: "setup", title: "Setup", detail: "The first tap on Speak leads through Setup: a model to think with, the microphone, and the Pilot, each with how it stands and the way to put it right. It comes back when something is missing, and it is in Preferences, under Get Help."),
                    .init(id: "home", title: "Home", detail: "Every conversation is kept on this \(Device.name), under the day it was last used. Open one to go on from where it stopped, search them all, and pin, rename, share or delete any."),
                    .init(id: "voice", title: "A Microphone That Stays Open", detail: "One tap opens it. Add to a task while it runs, talk over an answer, say “stop”. After a quiet spell it rests until it hears “mind”."),
                    .init(id: "models", title: "Your Choice of Model", detail: "Claude with your own API key, any server that speaks OpenAI’s chat completions, or a model that runs on this \(Device.name)."),
                    .init(id: "care", title: "Asks First", detail: "It stops before anything that sends, pays, deletes or resets, and waits for you to allow it by hand, in \(name) or in the Live Activity. Allow is red when the step pays or deletes."),
                    .init(id: "activity", title: "Live Activity", detail: "What it is doing, on the Lock Screen and in the Dynamic Island. Stop stops the work, Mic Off pauses the session and Mic On carries it on, and Allow and Don’t Allow answer a step that waits, all without opening \(name)."),
                    .init(id: "shortcuts", title: "Shortcuts", detail: "Talk to \(name) from the Action Button, and hand it tasks from Siri and the Shortcuts app."),
                ]),
            ]),
        ],
        expandedFeatureIDs: ["works"]
    )

    // MARK: Credits

    /// A letter from Kon, as in every Kaizōsha app. The kit signs it and sets the motto beneath.
    static let credits = CreditsContent.madeByKaizosha(paragraphs: [
        "Hi, I’m kon (Kaizō Konpaku). I make **\(name)** on my own at **Kaizōsha**.",
        "I made it so you can say what’s on your mind and see it done. Speak the way you would to a person. \(name) and its Pilot open the app, read the screen, tap and type for you, and tell you how it went.",
        "It thinks with the model *you choose*, and asks before it taps Send, Pay or Delete. There’s no account and no Kaizōsha server. Your conversations are kept *on your \(Device.name)*.",
        "Thank you for using it. If something feels off or you have an idea, write to me at kon@kaizosha.org. I read every message.",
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

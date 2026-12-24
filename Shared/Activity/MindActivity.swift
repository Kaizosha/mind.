import ActivityKit
import AppIntents
import Foundation

/// What the Live Activity shows: on the Lock Screen and in the Dynamic Island, what mind is doing now.
/// This file is compiled into the app, which keeps it current, and into the extension, which draws it.
struct MindActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable {
            /// The microphone is open and taking what it hears.
            case listening
            /// The microphone is open and waiting for its name.
            case resting
            /// Something else has the microphone.
            case waiting
            case thinking
            /// Doing a step on the phone, which line says.
            case acting
            /// A step waits to be allowed, which line names. It is allowed by hand: here, or in the app.
            case asking
            case paused
            /// The person turned the microphone off and kept the session. It is turned on again from here.
            case muted

            /// Whether a piece of work is under way, as against a microphone that is only open or off.
            var isWork: Bool {
                switch self {
                case .listening, .resting, .waiting, .muted: false
                case .thinking, .acting, .asking, .paused: true
                }
            }
        }

        var phase: Phase
        /// The step being done or asked about. Empty when the phase says it all.
        var line: String
        /// When the piece of work began, for a clock that runs on its own.
        var since: Date?
        /// How many steps the work has taken on the phone.
        var steps: Int
        /// Whether the microphone is open.
        var hears: Bool
        /// The name of the question that waits, when one does. An answer given here carries it back, so that
        /// it answers the step it was shown for and no other.
        var question: String?
        /// Whether the step asked about costs money or something that was kept. Allow is drawn in red then.
        var costs: Bool

        init(phase: Phase, line: String = "", since: Date? = nil, steps: Int = 0, hears: Bool, question: String? = nil, costs: Bool = false) {
            self.phase = phase
            self.line = line
            self.since = since
            self.steps = steps
            self.hears = hears
            self.question = question
            self.costs = costs
        }

        /// An activity that an earlier version of the app left on the screen says nothing of the microphone.
        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            phase = try values.decode(Phase.self, forKey: .phase)
            line = try values.decodeIfPresent(String.self, forKey: .line) ?? ""
            since = try values.decodeIfPresent(Date.self, forKey: .since)
            steps = try values.decodeIfPresent(Int.self, forKey: .steps) ?? 0
            hears = try values.decodeIfPresent(Bool.self, forKey: .hears) ?? (phase == .listening || phase == .resting)
            question = try values.decodeIfPresent(String.self, forKey: .question)
            costs = try values.decodeIfPresent(Bool.self, forKey: .costs) ?? false
        }
    }
}

/// What the Live Activity's buttons do. The system runs them in the app, not in the extension that drew
/// them: the app sets these when it starts, and in the extension they are never called.
@MainActor
enum ActivityCommands {
    /// Makes the app's parts. The system can start the app for a button with no window, and it is the
    /// window that makes them otherwise.
    static var prepare: @MainActor () -> Void = {}
    static var stop: @MainActor () async -> Void = {}
    /// Turns the microphone off and keeps the session, or turns it on again.
    static var microphone: @MainActor (Bool) async -> Void = { _ in }
    /// Ends the session: the microphone stays off, and the Live Activity goes.
    static var end: @MainActor () async -> Void = {}
    /// Answers the question of this name, if it is the one that still waits: true allows the step.
    static var answer: @MainActor (String, Bool) async -> Void = { _, _ in }
}

/// Allows the step the Live Activity is asking about, and no other: it carries the name of the question it
/// was drawn for, and an answer to a question that no longer waits does nothing. It is offered to no one
/// but the button, so allowing stays a tap of the person's own, and the iPhone has to be unlocked for it.
struct AllowStep: LiveActivityIntent {
    static let title: LocalizedStringResource = "Allow the Step"
    static let description: IntentDescription? = IntentDescription("Allows the step mind. is asking about.")
    static let isDiscoverable = false
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    @Parameter(title: "Question")
    var question: String

    init() {}

    init(question: String) {
        self.question = question
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityCommands.prepare()
        await ActivityCommands.answer(question, true)
        return .result()
    }
}

/// Refuses the step the Live Activity is asking about. Saying no needs no unlocking.
struct RefuseStep: LiveActivityIntent {
    static let title: LocalizedStringResource = "Don’t Allow the Step"
    static let description: IntentDescription? = IntentDescription("Refuses the step mind. is asking about.")
    static let isDiscoverable = false

    @Parameter(title: "Question")
    var question: String

    init() {}

    init(question: String) {
        self.question = question
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityCommands.prepare()
        await ActivityCommands.answer(question, false)
        return .result()
    }
}

/// Stops the work that is under way. With none, turns the microphone off.
struct StopMind: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop mind."
    static let description: IntentDescription? = IntentDescription("Stops what mind. is doing.")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityCommands.prepare()
        await ActivityCommands.stop()
        return .result()
    }
}

/// Turns the microphone off without ending the session, or on again.
///
/// It is an audio recording intent for the sake of turning it on: that is the way iOS lets an app begin
/// to listen while it is not in front, and it lets it only while the app's Live Activity is up.
struct SwitchMicrophone: LiveActivityIntent, AudioRecordingIntent {
    static let title: LocalizedStringResource = "Turn the Microphone On or Off"
    static let description: IntentDescription? = IntentDescription("Turns mind.’s microphone off and keeps the session, or turns it on again.")
    static let isDiscoverable = false

    @Parameter(title: "On")
    var on: Bool

    init() {}

    init(on: Bool) {
        self.on = on
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityCommands.prepare()
        await ActivityCommands.microphone(on)
        return .result()
    }
}

/// Ends a session whose microphone is off, which takes the Live Activity away.
struct EndMind: LiveActivityIntent {
    static let title: LocalizedStringResource = "End the Session"
    static let description: IntentDescription? = IntentDescription("Ends mind.’s session and takes its Live Activity away.")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityCommands.prepare()
        await ActivityCommands.end()
        return .result()
    }
}

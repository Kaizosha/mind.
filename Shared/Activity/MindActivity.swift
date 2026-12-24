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
            /// A step waits to be allowed, which line names. It is allowed in the app, by hand.
            case asking
            case paused

            /// Whether a piece of work is under way, as against a microphone that is only open.
            var isWork: Bool {
                switch self {
                case .listening, .resting, .waiting: false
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
    }
}

/// What the Live Activity's button does. The system runs it in the app, not in the extension that drew
/// the button: the app sets stop when it starts, and in the extension it is never called.
@MainActor
enum ActivityCommands {
    static var stop: () -> Void = {}
}

/// Stops the work that is under way. With none, closes the microphone.
struct StopMind: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop mind."
    static let description: IntentDescription? = IntentDescription("Stops what mind. is doing, or closes its microphone.")
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityCommands.stop()
        return .result()
    }
}

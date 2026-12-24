import SwiftUI

/// The full stop of mind., alive. Still when nothing is happening; it swells with the voice it hears,
/// breathes while it rests, and beats while it thinks or works. One color, like everything in the kit.
struct LiveDot: View {
    enum Mood: Equatable {
        case idle
        /// The microphone is open and taking what it hears, this loud from 0 to 1.
        case listening(Double)
        case resting
        /// Something else has the microphone.
        case waiting
        case thinking
        case acting
        case asking
        case paused
        /// The person turned the microphone off and kept the session.
        case muted

        @MainActor
        init(_ hub: Hub) {
            switch hub.agent.phase {
            case .asking:
                self = .asking
            case .paused:
                self = .paused
            case .acting:
                self = .acting
            case .thinking:
                self = .thinking
            case .idle:
                if !hub.listener.isListening {
                    self = hub.isMuted ? .muted : .idle
                } else if hub.listener.waitingFor != nil {
                    self = .waiting
                } else if hub.listener.isResting {
                    self = .resting
                } else {
                    self = .listening(min(max(Double(hub.listener.level), 0), 1))
                }
            }
        }

        /// What VoiceOver says after the name.
        var spoken: String {
            switch self {
            case .idle: "ready"
            case .listening: "listening"
            case .resting: "resting until called"
            case .waiting: "waiting for the microphone"
            case .thinking: "thinking"
            case .acting: "working"
            case .asking: "waiting for you"
            case .paused: "paused"
            case .muted: "microphone off"
            }
        }

        var moves: Bool {
            switch self {
            case .resting, .thinking, .acting: true
            default: false
            }
        }

        var hollow: Bool {
            self == .asking || self == .paused || self == .waiting || self == .muted
        }
    }

    var mood: Mood
    var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !mood.moves)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            Group {
                if mood.hollow {
                    Circle().strokeBorder(lineWidth: max(size * 0.22, 1))
                } else {
                    Circle()
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(scale(at: time))
            .opacity(opacity(at: time))
        }
        .animation(.easeOut(duration: 0.12), value: mood)
        .accessibilityHidden(true)
    }

    /// A wave from 0 to 1, this many times a second.
    private func wave(_ time: TimeInterval, _ rate: Double) -> Double {
        (sin(time * rate * 2 * .pi) + 1) / 2
    }

    private func scale(at time: TimeInterval) -> CGFloat {
        switch mood {
        case .listening(let level):
            return 1 + level * 0.9
        case .acting where !reduceMotion:
            return 1 + wave(time, 1.4) * 0.4
        default:
            return 1
        }
    }

    private func opacity(at time: TimeInterval) -> Double {
        switch mood {
        case .resting:
            return reduceMotion ? 0.45 : 0.3 + wave(time, 0.25) * 0.3
        case .thinking:
            return reduceMotion ? 1 : 0.3 + wave(time, 1.1) * 0.7
        default:
            return 1
        }
    }
}

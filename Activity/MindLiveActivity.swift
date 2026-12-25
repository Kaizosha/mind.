import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct MindActivityBundle: WidgetBundle {
    var body: some Widget {
        MindLiveActivity()
    }
}

/// mind. on the Lock Screen and in the Dynamic Island: its full stop, what it is doing, the way to stop
/// it, the way to turn its microphone off and on, and a step that waits to be allowed, with its two
/// answers. One color throughout, as in the app, but for the red of allowing what costs something.
struct MindLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MindActivityAttributes.self) { context in
            Panel(state: context.state, isStale: context.isStale)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            let state = context.state
            let stale = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Wordmark(state: state, isStale: stale)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Clock(state: state, isStale: stale)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Matter(state: state, isStale: stale)
                        .padding(.horizontal, 6)
                        .padding(.top, 4)
                }
            } compactLeading: {
                Dot(state: state, isStale: stale, size: 11)
                    .padding(.leading, 3)
            } compactTrailing: {
                Image(systemName: stale ? "moon.zzz" : state.phase.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.trailing, 2)
            } minimal: {
                Dot(state: state, isStale: stale, size: 11)
            }
        }
    }
}

/// The Lock Screen's panel, and the banner on a device without a Dynamic Island.
private struct Panel: View {
    var state: MindActivityAttributes.ContentState
    var isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Wordmark(state: state, isStale: isStale)
                Spacer(minLength: 12)
                Clock(state: state, isStale: isStale)
            }
            Matter(state: state, isStale: isStale)
        }
    }
}

/// What stands beneath the name: a step that waits to be allowed, with its two answers, or else what
/// mind. is doing and the buttons for that.
private struct Matter: View {
    var state: MindActivityAttributes.ContentState
    var isStale: Bool

    var body: some View {
        if !isStale, state.phase == .asking, let question = state.question {
            Question(line: state.line, question: question, costs: state.costs)
        } else {
            HStack(alignment: .center, spacing: 12) {
                Saying(state: state, isStale: isStale)
                Spacer(minLength: 0)
                if !isStale {
                    Controls(state: state)
                }
            }
        }
    }
}

/// A step that waits to be allowed: what it is, and the two answers beneath it. They stand as they do in
/// the app's own sheet, Don’t Allow first, and are told apart by a rule: Don’t Allow is the quiet one and
/// Allow the filled one, and Allow is filled in red when the step costs money or something that was kept,
/// which is when the sheet draws it in red too.
private struct Question: View {
    var line: String
    /// The name of the question, which each answer carries back.
    var question: String
    var costs: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(verbatim: line)
                .font(.system(.subheadline, design: .serif))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Button(intent: RefuseStep(question: question)) {
                    Text(verbatim: "Don’t Allow")
                        .font(.system(.subheadline).weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.primary)
                .accessibilityLabel("Don’t allow this step")
                Button(intent: AllowStep(question: question)) {
                    Text(verbatim: "Allow")
                        .font(.system(.subheadline).weight(.semibold))
                        // The fill is the one color, which is light on a dark ground, so the word turns with it.
                        .foregroundStyle(costs || scheme == .light ? Color.white : Color.black)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(costs ? Color.red : Color.primary)
                .accessibilityLabel("Allow this step")
            }
            .buttonBorderShape(.capsule)
        }
    }
}

/// The name, with its full stop saying how it is.
private struct Wordmark: View {
    var state: MindActivityAttributes.ContentState
    var isStale: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(verbatim: "mind")
                .font(.system(.title3, design: .serif).weight(.semibold))
            Dot(state: state, isStale: isStale, size: 7)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "mind."))
    }
}

/// Full while it is at something, a ring while it waits for the person, and faint while it rests.
private struct Dot: View {
    var state: MindActivityAttributes.ContentState
    var isStale: Bool
    var size: CGFloat

    var body: some View {
        Group {
            if isStale || state.phase.waitsForPerson {
                Circle().strokeBorder(lineWidth: max(size * 0.2, 1.2))
            } else {
                Circle()
            }
        }
        .frame(width: size, height: size)
        .opacity(state.phase == .resting || isStale ? 0.5 : 1)
        .accessibilityHidden(true)
    }
}

/// What it is doing, in the app's small type.
private struct Saying: View {
    var state: MindActivityAttributes.ContentState
    var isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: isStale ? "not running" : state.phase.words)
                .font(.system(.footnote, design: .monospaced).weight(.medium))
            let detail = isStale ? "open mind. to carry on" : state.detail
            if !detail.isEmpty {
                Text(verbatim: detail)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How long the work has run, counted by the system so that it moves between updates.
private struct Clock: View {
    var state: MindActivityAttributes.ContentState
    var isStale: Bool

    var body: some View {
        if let since = state.since, state.phase.isWork, !isStale {
            Text(since, style: .timer)
                .font(.system(.footnote, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 64, alignment: .trailing)
        } else {
            Image(systemName: isStale ? "moon.zzz" : state.phase.symbol)
                .font(.system(.footnote).weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }
}

/// The buttons. Stop stops the work. Mic Off turns the microphone off and keeps the session, so the
/// activity stays to turn it on again with Mic On; only the cross beside that takes it away.
private struct Controls: View {
    var state: MindActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 8) {
            switch state.phase {
            case .muted:
                Round(intent: EndMind(), symbol: "xmark", says: "End the session")
                Wide(intent: SwitchMicrophone(on: true), title: "Mic On", symbol: "mic.fill", says: "Turn the microphone on")
            case .listening, .resting, .waiting:
                Wide(intent: SwitchMicrophone(on: false), title: "Mic Off", symbol: "mic.slash.fill", says: "Turn the microphone off")
            case .thinking, .acting, .asking, .paused:
                Round(
                    intent: SwitchMicrophone(on: !state.hears),
                    symbol: state.hears ? "mic.slash.fill" : "mic.fill",
                    says: state.hears ? "Turn the microphone off" : "Turn the microphone on"
                )
                Wide(intent: StopMind(), title: "Stop", symbol: "stop.fill", says: "Stop the work")
            }
        }
    }
}

/// A button with its word beside its symbol.
private struct Wide<Intent: AppIntent>: View {
    var intent: Intent
    var title: String
    var symbol: String
    /// What VoiceOver says of it.
    var says: String

    var body: some View {
        Button(intent: intent) {
            Label(title, systemImage: symbol)
                .font(.system(.subheadline).weight(.semibold))
                .padding(.horizontal, 4)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.primary)
        .accessibilityLabel(says)
    }
}

/// A button that is its symbol alone, for the second thing there is to do.
private struct Round<Intent: AppIntent>: View {
    var intent: Intent
    var symbol: String
    var says: String

    var body: some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.system(.subheadline).weight(.semibold))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .tint(.primary)
        .accessibilityLabel(says)
    }
}

private extension MindActivityAttributes.ContentState {
    /// The line beneath the phase: the step in hand, or what to do about it.
    var detail: String {
        switch phase {
        case .acting: steps > 1 ? "step \(steps)" : ""
        case .asking: line.isEmpty ? "open mind. to allow it" : line + " · open mind. to allow it"
        case .paused: "open mind. to carry on"
        case .resting: "say “mind” to wake it"
        case .waiting: "something else has the microphone"
        case .muted: line.isEmpty ? "the microphone is off" : line
        case .listening, .thinking: ""
        }
    }
}

private extension MindActivityAttributes.ContentState.Phase {
    var words: String {
        switch self {
        case .listening: "listening"
        case .resting: "resting"
        case .waiting: "waiting"
        case .thinking: "thinking"
        case .acting: "working"
        case .asking: "waiting for you"
        case .paused, .muted: "paused"
        }
    }

    var symbol: String {
        switch self {
        case .listening: "waveform"
        case .resting: "moon.zzz.fill"
        case .waiting: "mic.slash.fill"
        case .thinking: "ellipsis"
        case .acting: "hand.tap.fill"
        case .asking: "hand.raised.fill"
        case .paused: "pause.fill"
        case .muted: "mic.slash.fill"
        }
    }

    var waitsForPerson: Bool {
        self == .asking || self == .paused || self == .waiting || self == .muted
    }
}

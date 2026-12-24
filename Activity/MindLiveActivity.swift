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

/// mind. on the Lock Screen and in the Dynamic Island: its full stop, what it is doing, and the way to
/// stop it. One color throughout, as in the app.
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
                    HStack(alignment: .center, spacing: 12) {
                        Saying(state: state, isStale: stale)
                        Spacer(minLength: 0)
                        if !stale {
                            StopButton(state: state)
                        }
                    }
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
            HStack(alignment: .center, spacing: 12) {
                Saying(state: state, isStale: isStale)
                Spacer(minLength: 0)
                if !isStale {
                    StopButton(state: state)
                }
            }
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

private struct StopButton: View {
    var state: MindActivityAttributes.ContentState

    var body: some View {
        Button(intent: StopMind()) {
            Label(state.phase.isWork ? "Stop" : "Close", systemImage: state.phase.isWork ? "stop.fill" : "mic.slash.fill")
                .font(.system(.subheadline).weight(.semibold))
                .padding(.horizontal, 4)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.primary)
        .accessibilityLabel(state.phase.isWork ? "Stop the work" : "Close the microphone")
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
        case .paused: "paused"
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
        }
    }

    var waitsForPerson: Bool {
        self == .asking || self == .paused || self == .waiting
    }
}

import InterfaceKit
import SwiftUI

/// What stands beneath the conversation: the state of the work with the way to stop it, and the place to
/// type or speak.
struct Dock: View {
    @Environment(Hub.self) private var hub
    /// Brings back the question about a step that is waiting to be allowed.
    var review: () -> Void
    /// Does something once mind. is ready for it: Setup comes first while it is not.
    var ready: (Readiness.Purpose, @escaping () -> Void) -> Void
    /// Whether a sheet stands over the conversation.
    var covered = false

    var body: some View {
        VStack(spacing: InterfaceLayout.rowSpacing) {
            if let problem = hub.listener.problem {
                Line(words: problem)
            }
            switch hub.agent.phase {
            case .asking(let approval):
                Line(words: "Waiting for you: \(approval.action)")
                InterfaceSegmentAction("Review", symbol: "hand.raised", identifier: "session.review", action: review)
            case .paused:
                Line(words: "Paused while you are here. Say what to change, or let it carry on.")
                HStack(spacing: InterfaceLayout.rowSpacing) {
                    InterfaceSegmentAction("Stop", symbol: "stop.fill", role: .destructive, identifier: "session.stop") {
                        hub.agent.stop()
                    }
                    InterfaceSegmentAction("Continue", symbol: "play.fill", identifier: "session.continue") {
                        hub.agent.resume()
                    }
                }
            default:
                if hub.agent.isWorking {
                    Line(words: working)
                    InterfaceSegmentAction("Stop", symbol: "stop.fill", role: .destructive, identifier: "session.stop") {
                        hub.agent.stop()
                    }
                }
            }
            Composer(ready: ready, covered: covered)
        }
        .padding(.horizontal, InterfaceLayout.groupedContentInset)
        .padding(.vertical, 8)
        .frame(maxWidth: InterfaceLayout.readableContentWidth)
        .frame(maxWidth: .infinity)
        .animation(.snappy(duration: 0.25), value: hub.agent.phase)
    }

    private var working: String {
        switch hub.agent.phase {
        case .acting(let doing): doing
        case .thinking: "Thinking"
        default: "Working"
        }
    }

    /// A line of small type above the controls, set where a row's words are.
    private struct Line: View {
        var words: String

        var body: some View {
            Text(words)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, InterfaceLayout.rowContentHorizontalInset)
                .accessibilityIdentifier("session.line")
        }
    }
}

/// Where the person types or speaks. One button does what the moment calls for: it sends what is typed,
/// opens the microphone, wakes it, or turns it off. Turned off, the session is kept: the button says so,
/// and turns it on again.
private struct Composer: View {
    @Environment(Hub.self) private var hub
    @FocusState private var typing: Bool
    /// Does something once mind. is ready for it: Setup comes first while it is not.
    var ready: (Readiness.Purpose, @escaping () -> Void) -> Void
    /// Whether a sheet stands over the conversation. The button is then drawn quietly: a dark one shows
    /// through the glass of the sheet, as a smudge at its foot.
    var covered = false

    var body: some View {
        @Bindable var hub = hub
        HStack(alignment: .bottom, spacing: InterfaceLayout.rowSpacing) {
            ZStack(alignment: .leading) {
                // Always there to type in. While the microphone is taking words, they are shown over it.
                TextField(showsHeard ? "" : prompt, text: $hub.draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($typing)
                    .onChange(of: typing) {
                        if typing { hub.warm() }
                    }
                    .submitLabel(.send)
                    .onSubmit(send)
                    .accessibilityIdentifier("session.field")
                if showsHeard {
                    Text(hub.listener.isHeld ? "Speaking…" : (hub.listener.heard.isEmpty ? "Listening…" : hub.listener.heard))
                        .foregroundStyle(hub.listener.heard.isEmpty || hub.listener.isHeld ? .secondary : .primary)
                        .lineLimit(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("session.heard")
                }
            }
            .padding(.horizontal, InterfaceLayout.rowContentHorizontalInset)
            .padding(.vertical, 15)
            .frame(minHeight: InterfaceLayout.rowMinimumHeight)
            .glassEffect(.regular, in: .rect(cornerRadius: InterfaceLayout.rowMinimumHeight / 2))

            Button(action: act) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 28, height: 30)
                    .symbolEffect(.variableColor.iterative, isActive: awake)
            }
            .kaizoshaGlassButtonStyle(.init(surface: awake || resting || covered ? .regular : .prominent, borderShape: .circle))
            .controlSize(.large)
            .contextMenu {
                if hub.listener.isListening {
                    if !hub.listener.isResting, hub.preferences.keepsListening {
                        Button("Rest Until Called", systemImage: "moon.zzz") {
                            hub.restMicrophone()
                        }
                    }
                    // A tap turns the microphone off and keeps the session. This is the way to end it.
                    Button(hub.preferences.keepsListening ? "End the Session" : "Close the Microphone", systemImage: "xmark", role: .destructive) {
                        hub.endSession()
                    }
                } else if hub.isMuted {
                    Button("End the Session", systemImage: "xmark", role: .destructive) {
                        hub.endSession()
                    }
                }
            }
            .accessibilityLabel(label)
            .accessibilityIdentifier("session.action")
        }
    }

    /// Whether the microphone is open and taking what it hears. Resting, or waiting to get the microphone
    /// back, it leaves the place free to type in.
    private var awake: Bool {
        hub.listener.isListening && !hub.listener.isResting && hub.listener.waitingFor == nil
    }

    private var resting: Bool {
        hub.listener.isListening && !awake
    }

    /// Whether what the microphone hears is shown where the typing goes.
    private var showsHeard: Bool {
        awake && hub.draft.isEmpty && !typing
    }

    private var sends: Bool {
        !hub.draft.trimmed.isEmpty
    }

    private var symbol: String {
        if sends {
            return "arrow.up"
        }
        guard hub.listener.isListening else { return hub.isMuted ? "mic.slash.fill" : "mic.fill" }
        if hub.listener.waitingFor != nil {
            return "mic.slash.fill"
        }
        return hub.listener.isResting ? "moon.zzz.fill" : "waveform"
    }

    private var label: String {
        if sends {
            return "Send"
        }
        guard hub.listener.isListening else { return hub.isMuted ? "Turn the microphone on" : "Speak" }
        if hub.listener.isResting {
            return "Wake mind."
        }
        return hub.preferences.keepsListening ? "Turn the microphone off" : "Close the microphone"
    }

    private var prompt: String {
        if hub.listener.isListening {
            if hub.listener.waitingFor != nil {
                return "Waiting for the microphone"
            }
            return hub.listener.isResting ? "Say “mind”, or type" : "Type, or just say it"
        }
        if hub.agent.isWorking {
            return "Add something"
        }
        return hub.isMuted ? "Mic off. Type, or tap to speak" : "Ask mind."
    }

    private func act() {
        if sends {
            send()
            return
        }
        typing = false
        if hub.listener.isListening {
            // Waking it and turning it off take no setting up.
            hub.toggleListening()
        } else {
            ready(.speak) { hub.toggleListening() }
        }
    }

    /// What is typed stays in the field until it is asked, so it is still there after Setup.
    private func send() {
        ready(.type) { hub.submit() }
    }
}

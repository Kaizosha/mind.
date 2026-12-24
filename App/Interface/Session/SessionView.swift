import InterfaceKit
import SwiftUI

/// The conversation: what has been said and done, and the place to ask for more. It stands in a kit sheet
/// above Start, and brings its own bar.
struct SessionView: View {
    @Environment(Hub.self) private var hub
    @Environment(\.dismissInterfaceSheet) private var close
    @State private var showsPreferences = false
    @State private var showsApproval = false
    /// The step being asked about, kept while its sheet closes.
    @State private var asked: Approval?

    var body: some View {
        NavigationStack {
            Group {
                if hub.agent.entries.isEmpty {
                    Welcome()
                } else {
                    Transcript(entries: hub.agent.entries)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Dock(review: { showsApproval = true })
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { close?() }
                        .accessibilityIdentifier("session.close")
                }
                ToolbarItem(placement: .principal) {
                    Wordmark()
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("New Conversation", systemImage: "square.and.pencil") { hub.startOver() }
                        .disabled(hub.agent.entries.isEmpty)
                        .accessibilityIdentifier("session.new")
                    Button("Preferences", systemImage: "pencil.and.outline") { showsPreferences = true }
                        .accessibilityIdentifier("session.preferences")
                }
            }
        }
        .interfaceSheet(isPresented: $showsPreferences, onDismiss: preferencesClosed) {
            InterfaceScreen { AppContent.preferencesScreen(hub) }
        }
        .interfaceSheet(isPresented: $showsApproval, onDismiss: approvalClosed, configuration: .init(detents: [.medium])) {
            if let asked {
                ApprovalSheet(approval: asked) { allowed in
                    hub.agent.decide(allowed)
                }
            }
        }
        .onChange(of: asking, initial: true) { _, approval in
            guard let approval else {
                showsApproval = false
                return
            }
            asked = approval
            if showsPreferences {
                // One sheet at a time: Preferences closes, and its closing raises the question.
                showsPreferences = false
            } else {
                showsApproval = true
            }
        }
    }

    /// The step that is waiting to be allowed, if one is.
    private var asking: Approval? {
        if case .asking(let approval) = hub.agent.phase {
            return approval
        }
        return nil
    }

    private func preferencesClosed() {
        hub.adoptChoices()
        if asking != nil {
            showsApproval = true
        }
    }

    /// Closed without an answer, by a swipe: that is a refusal. Allowing is only ever done by its button.
    private func approvalClosed() {
        if let asked, asking?.id == asked.id {
            hub.agent.decide(false)
        }
    }
}

/// The name in the bar. Its full stop is alive: it says what mind. is doing.
struct Wordmark: View {
    @Environment(Hub.self) private var hub

    var body: some View {
        let mood = LiveDot.Mood(hub)
        HStack(alignment: .firstTextBaseline, spacing: 1.5) {
            Text(verbatim: "mind")
                .font(.system(.headline, design: .serif))
            LiveDot(mood: mood, size: 6)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "mind., \(mood.spoken)"))
        .accessibilityIdentifier("session.wordmark")
    }
}

/// What is shown before anything has been asked.
private struct Welcome: View {
    @Environment(Hub.self) private var hub

    private let ideas = [
        "Set a timer for ten minutes",
        "What is on my calendar today?",
        "Find coffee near me in Maps",
        "What is on the screen in Safari?",
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: InterfaceLayout.sectionSpacing) {
                VStack(spacing: 10) {
                    Text("What should I do?")
                        .font(.system(.largeTitle, design: .serif))
                        .multilineTextAlignment(.center)
                    Text(verbatim: status)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("session.status")
                }
                .padding(.top, 36)
                .padding(.horizontal, InterfaceLayout.contentInset)

                VStack(spacing: InterfaceLayout.rowSpacing) {
                    if hub.pilotChecked, hub.pilot == nil, PilotStarter.canOpen {
                        KitRow(
                            title: hub.startingPilot ? "Starting the Pilot" : "Start the Pilot",
                            value: nil,
                            destination: .externalApplication,
                            identifier: "session.startPilot"
                        ) {
                            guard !hub.startingPilot else { return }
                            Task { await hub.startPilot() }
                        }
                    }
                    ForEach(Array(ideas.enumerated()), id: \.offset) { index, idea in
                        KitRow(title: idea, value: nil, destination: .externalApplication, identifier: "session.idea.\(index)") {
                            hub.ask(idea)
                        }
                    }
                }
                .padding(.horizontal, InterfaceLayout.groupedContentInset)
                .frame(maxWidth: InterfaceLayout.readableContentWidth)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, InterfaceLayout.sectionSpacing)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    /// One line, in the kit's small type, about what it has to work with.
    private var status: String {
        let pilot: String
        if hub.startingPilot {
            pilot = "starting the pilot"
        } else if !hub.pilotChecked {
            pilot = "looking for the pilot"
        } else {
            pilot = hub.pilot == nil ? "the pilot is not running" : "pilot ready"
        }
        return pilot + " · " + hub.preferences.modelTitle.lowercased()
    }
}

private struct Transcript: View {
    var entries: [Agent.Entry]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(entries) { entry in
                    EntryRow(entry: entry)
                }
            }
            .padding(.horizontal, InterfaceLayout.contentInset)
            .padding(.vertical, InterfaceLayout.groupedContentInset)
            .frame(maxWidth: InterfaceLayout.readableContentWidth)
            .frame(maxWidth: .infinity)
        }
        // A short conversation starts at the top. A long one stays at its newest line as it grows.
        .defaultScrollAnchor(.top, for: .alignment)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .interfaceScrollHaptics()
    }
}

/// One thing said or done. What the person said is set as speech, in the serif; what was done on the
/// phone is the small monospaced line beneath it.
private struct EntryRow: View {
    var entry: Agent.Entry

    var body: some View {
        switch entry.kind {
        case .person:
            Text(verbatim: "“\(entry.text)”")
                .font(.system(.title3, design: .serif))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 10)
        case .reply:
            Text(entry.text)
                .font(.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .step:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.caption2.weight(.semibold))
                Text(entry.text)
                    .font(.system(.footnote, design: .monospaced))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        case .note:
            Text(entry.text)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
        case .problem:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                Text(entry.text)
                    .textSelection(.enabled)
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

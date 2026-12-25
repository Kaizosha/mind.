import InterfaceKit
import SwiftUI

/// The conversation: what has been said and done, and the place to ask for more. It stands in a kit sheet
/// above Home, and brings its own bar.
struct SessionView: View {
    @Environment(Hub.self) private var hub
    @Environment(\.dismissInterfaceSheet) private var close
    @State private var showsPreferences = false
    @State private var showsApproval = false
    @State private var showsRename = false
    @State private var showsDelete = false
    @State private var showsSetup = false
    /// What the person set out to do when Setup came up.
    @State private var waiting = Waiting()
    /// The step being asked about, kept while its sheet closes.
    @State private var asked: Approval?

    var body: some View {
        NavigationStack {
            Group {
                if hub.agent.entries.isEmpty {
                    Welcome(prefix: "session") { idea in
                        ready(for: .type) { hub.ask(idea) }
                    }
                } else {
                    Transcript(entries: hub.agent.entries)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A bar, as the kit's sheets have: what scrolls beneath it fades.
            .safeAreaBar(edge: .bottom, spacing: 0) {
                Dock(review: { showsApproval = true }, ready: ready, covered: covered)
            }
            // The sheet is the kit's, and is seen as it is: a navigation stack would paint over it.
            .containerBackground(.clear, for: .navigation)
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
                    more
                }
            }
        }
        .interfaceSheet(isPresented: $showsPreferences, onDismiss: preferencesClosed) {
            InterfaceScreen { AppContent.preferencesScreen(hub) }
        }
        .interfaceSheet(isPresented: $showsSetup, onDismiss: setupClosed) {
            InterfaceScreen {
                SetupPage(hub: hub) { page in
                    waiting.confirmed = true
                    page.dismissInterfaceSheet()
                }
            }
        }
        .interfaceNameSheet(isPresented: $showsRename) {
            kept.map { TalkSheets.rename($0, in: hub.library, prefix: "session") }
        }
        .interfaceActionSheet(isPresented: $showsDelete) {
            kept.map { talk in
                TalkSheets.delete(talk, prefix: "session") {
                    // It is gone, and there is nothing left here to look at: back to Home.
                    hub.remove([talk.id])
                    close?()
                }
            }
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
            } else if showsSetup {
                showsSetup = false
            } else {
                showsApproval = true
            }
        }
    }

    /// This conversation as it is kept, which it is once something has been asked in it.
    private var kept: Talk? {
        hub.library[hub.talk.id]
    }

    /// What can be done with this conversation, and the way to Preferences.
    private var more: some View {
        Menu {
            if let kept {
                Button(kept.pinned ? "Unpin" : "Pin", systemImage: kept.pinned ? "pin.slash" : "pin") {
                    hub.library.pin(kept.id, !kept.pinned)
                }
                .accessibilityIdentifier("session.pin")
                Button("Rename", systemImage: "pencil") { showsRename = true }
                    .accessibilityIdentifier("session.rename")
                ShareLink(item: TalkWords(talk: kept), preview: SharePreview(kept.title)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive) { showsDelete = true }
                    .accessibilityIdentifier("session.delete")
                Divider()
            }
            Button("Preferences", systemImage: "pencil.and.outline") { showsPreferences = true }
                .accessibilityIdentifier("session.preferences")
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .accessibilityIdentifier("session.more")
    }

    /// Whether a sheet stands over the conversation.
    private var covered: Bool {
        showsPreferences || showsApproval || showsRename || showsDelete || showsSetup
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

    /// Does something once mind. is ready for it. While it is not, Setup rises above the conversation,
    /// and the thing is done when the person goes on from there.
    private func ready(for purpose: Readiness.Purpose, then work: @escaping () -> Void) {
        guard hub.setsUpFirst(for: purpose) else {
            work()
            return
        }
        waiting.work = work
        waiting.confirmed = false
        // The keyboard would stand in front of the sheet.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        showsSetup = true
    }

    /// Setup has gone. What waited for it is done if the person went on from it, and dropped if they closed it.
    private func setupClosed() {
        hub.adoptChoices()
        let work = waiting.confirmed ? waiting.work : nil
        waiting.work = nil
        waiting.confirmed = false
        if asking != nil {
            // A step came to be asked about meanwhile. It comes first.
            showsApproval = true
        } else {
            work?()
        }
    }

    /// Closed without an answer, by a swipe: that is a refusal. Allowing is only ever done by its button.
    private func approvalClosed() {
        if let asked, asking?.id == asked.id {
            hub.agent.decide(false)
        }
    }
}

/// What waits for Setup, above a conversation, to be gone on from. Kept apart from what the screen is drawn
/// from: nothing is drawn again when it changes.
@MainActor
private final class Waiting {
    var work: (() -> Void)?
    var confirmed = false
}

/// The name in the bar. Its full stop is alive: it says what mind. is doing.
struct Wordmark: View {
    @Environment(Hub.self) private var hub
    var identifier = "session.wordmark"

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
        .accessibilityIdentifier(identifier)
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
        // The newest line is at the bottom, just above where the next is written, and a conversation grows
        // upward from there: a short one rests on the composer, and a long one stays at its newest line.
        .defaultScrollAnchor(.bottom)
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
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

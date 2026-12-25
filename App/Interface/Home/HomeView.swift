import InterfaceKit
import SwiftUI
import UIKit

/// Home: the conversations that were kept, and the way into a new one. It is the whole screen once the
/// opening has played. The conversation, Preferences and every question stand above it in a sheet.
struct HomeView: View {
    @Environment(Hub.self) private var hub
    @Environment(Stage.self) private var stage
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage private var order: Shelving.Order
    @AppStorage private var rows: Bool
    @State private var search = ""
    @State private var searching = false
    @State private var width: CGFloat = 0
    /// The conversation a sheet is asking about. With none, the question about stopping is for a new one.
    @State private var subject: Talk?
    @State private var showsRename = false
    @State private var showsDelete = false
    @State private var showsStop = false

    /// - Parameter choices: Where the order and the arrangement are saved.
    init(choices: UserDefaults = .standard) {
        _order = AppStorage(wrappedValue: .newest, Shelving.orderKey, store: choices)
        _rows = AppStorage(wrappedValue: false, Shelving.rowsKey, store: choices)
    }

    var body: some View {
        NavigationStack {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .containerBackground(.clear, for: .navigation)
                .navigationBarTitleDisplayMode(.inline)
                // A sheet at half height is glass, and the bar would show through it.
                .toolbarVisibility(sheetIsUp ? .hidden : .automatic, for: .bottomBar)
                .toolbar { bars }
                // Bindings to state, and not ones made anew on each pass: the field takes a new one for a
                // change. It has no microphone of the kit's: the app's own may be open.
                .searchable(text: $search, isPresented: $searching, prompt: Text("Search Conversations"))
                .searchToolbarBehavior(.minimize)
                .onChange(of: searching) { _, on in
                    if !on, !search.isEmpty {
                        search = ""
                    }
                }
        }
        .interfaceSheet(isPresented: showing(.session), onDismiss: sheetClosed) {
            SessionView().environment(hub).environment(stage)
        }
        .interfaceSheet(isPresented: showing(.preferences), onDismiss: sheetClosed) {
            InterfaceScreen { AppContent.preferencesScreen(hub) }
        }
        .interfaceSheet(isPresented: showing(.news), onDismiss: newsClosed) {
            InterfaceScreen { AppContent.newsScreen() }
        }
        .interfaceSheet(isPresented: showing(.setup), onDismiss: setupClosed) {
            InterfaceScreen {
                SetupPage(hub: hub) { _ in
                    // What was chosen here is taken up before anything is asked with it.
                    hub.adoptChoices()
                    stage.confirmSetup()
                }
            }
        }
        .interfaceNameSheet(isPresented: $showsRename) {
            subject.map { TalkSheets.rename($0, in: hub.library, prefix: "home") }
        }
        .interfaceActionSheet(isPresented: $showsDelete) {
            subject.map { talk in
                TalkSheets.delete(talk, prefix: "home") { hub.remove([talk.id]) }
            }
        }
        .interfaceActionSheet(isPresented: $showsStop) {
            InterfaceActionSheet(
                title: Text("Stop the Work?"),
                message: Text(verbatim: "\(AppContent.name) is still at work in another conversation. \(subject == nil ? "Beginning a new one" : "Opening this one") stops that work."),
                action: subject == nil ? "Stop and Begin" : "Stop and Open",
                symbol: "stop.fill",
                identifier: "home.stop"
            ) {
                if let subject {
                    hub.open(subject.id)
                } else {
                    hub.startOver()
                }
                stage.show(.session)
            }
        }
    }

    // MARK: The page

    @ViewBuilder private var page: some View {
        let words = search.trimmed
        let talks = words.isEmpty ? hub.library.talks : hub.library.matching(words)
        let sections = Shelving.sections(of: talks, order: order, found: !words.isEmpty)
        if !hub.library.isOpen {
            // What was kept is still being read, which takes a moment and no more.
            Color.clear
        } else if !sections.isEmpty {
            shelves(sections)
        } else if words.isEmpty {
            Welcome(prefix: "home", footnote: "What you ask is kept here, on this \(Device.name).") { idea in
                begin(idea)
            }
        } else {
            ContentUnavailableView.search(text: words)
        }
    }

    private func shelves(_ sections: [Shelving.Section]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: InterfaceLayout.sectionSpacing) {
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: Shelving.title(of: section.heading))
                            Text(verbatim: "\(section.talks.count)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .font(.headline)
                        .padding(.horizontal, 6)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)

                        Columns(spacing: 12, single: rows || typeSize.isAccessibilitySize) {
                            ForEach(section.talks) { talk in
                                card(talk)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, InterfaceLayout.groupedContentInset)
            .padding(.top, 8)
            .padding(.bottom, InterfaceLayout.sectionSpacing)
            .frame(maxWidth: InterfaceLayout.maximumContentWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .scrollDismissesKeyboard(.immediately)
        .interfaceScrollHaptics()
    }

    private func card(_ talk: Talk) -> some View {
        Button {
            open(talk)
        } label: {
            TalkCard(talk: talk, row: rows, live: hub.talk.id == talk.id && hub.isLive)
        }
        .buttonStyle(.plain)
        // Named before the glass goes behind it. An element that holds glass keeps the size it was made
        // with, and its frame would no longer fit the card once Home is arranged another way or turned.
        .accessibilityIdentifier("home.conversation")
        .accessibilityLabel(Text(verbatim: talk.title))
        .accessibilityValue(Text(verbatim: TalkCard.spoken(talk)))
        .accessibilityHint("Opens the conversation")
        .accessibilityAction(named: Text(talk.pinned ? "Unpin" : "Pin")) { hub.library.pin(talk.id, !talk.pinned) }
        .accessibilityAction(named: Text("Rename")) { rename(talk) }
        .accessibilityAction(named: Text("Delete")) { delete(talk) }
        // Still glass. Glass that answers a touch keeps the first touch after the menu opens to itself,
        // and the menu would have to be tapped twice.
        .background {
            Color.clear.glassEffect(.regular, in: .rect(cornerRadius: TalkCard.corner))
        }
        .contentShape(.contextMenuPreview, .rect(cornerRadius: TalkCard.corner))
        .contextMenu {
            Button(talk.pinned ? "Unpin" : "Pin", systemImage: talk.pinned ? "pin.slash" : "pin") {
                hub.library.pin(talk.id, !talk.pinned)
            }
            Button("Rename", systemImage: "pencil") { rename(talk) }
            ShareLink(item: TalkWords(talk: talk), preview: SharePreview(talk.title)) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { delete(talk) }
        }
    }

    private func rename(_ talk: Talk) {
        subject = talk
        showsRename = true
    }

    private func delete(_ talk: Talk) {
        subject = talk
        showsDelete = true
    }

    // MARK: The bars

    @ToolbarContentBuilder private var bars: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("New Conversation", systemImage: "square.and.pencil", action: compose)
                .accessibilityIdentifier("home.new")
        }
        ToolbarItem(placement: .principal) {
            Wordmark(identifier: "home.wordmark")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Preferences", systemImage: "pencil.and.outline") {
                stage.show(.preferences)
            }
            .accessibilityIdentifier("home.preferences")
        }
        // How they are arranged, the way into a conversation in the middle, and the system's search as a
        // button. The first two bring their own glass.
        homeBarItem {
            BarRoundButton(
                symbol: "line.3.horizontal.decrease",
                label: "Arrange",
                identifier: "home.arrange",
                menuKey: "\(order.rawValue) \(rows)",
                menu: arrangeMenu
            )
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        homeBarItem {
            SpeakAction(width: HomeBar.actionWidth(in: width), action: speak)
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        DefaultToolbarItem(kind: .search, placement: .bottomBar)
    }

    /// The order the conversations stand in, and whether they are cards or a list.
    private func arrangeMenu() -> UIMenu {
        let orders = Shelving.Order.allCases.map { choice in
            UIAction(title: choice.name, state: choice == order ? .on : .off) { _ in
                order = choice
            }
        }
        let layouts = [
            UIAction(title: "Cards", image: UIImage(systemName: "square.grid.2x2"), state: rows ? .off : .on) { _ in
                rows = false
            },
            UIAction(title: "List", image: UIImage(systemName: "list.bullet"), state: rows ? .on : .off) { _ in
                rows = true
            },
        ]
        return UIMenu(children: [
            UIMenu(options: .displayInline, children: orders),
            UIMenu(options: .displayInline, children: layouts),
        ])
    }

    // MARK: What the person does

    private func showing(_ sheet: Stage.Sheet) -> Binding<Bool> {
        Binding {
            stage.sheet == sheet
        } set: { on in
            if on {
                stage.sheet = sheet
            } else if stage.sheet == sheet {
                stage.sheet = nil
            }
        }
    }

    /// Whether anything stands above Home.
    private var sheetIsUp: Bool {
        stage.sheet != nil || showsRename || showsDelete || showsStop
    }

    private func sheetClosed() {
        hub.adoptChoices()
        stage.closed()
    }

    /// Setup has gone: on to what the person set out to do, or back to Home.
    private func setupClosed() {
        hub.adoptChoices()
        stage.setupClosed()
    }

    /// What is new has been shown, and is not shown again for this version.
    private func newsClosed() {
        if !hub.launch.news {
            Startup.sawNews(version: AppContent.installedVersion)
        }
        stage.closed()
    }

    /// The wide action: into the conversation with the microphone on. With a session or work under way
    /// it goes back to that. Otherwise it begins a new conversation. Setup comes first while something
    /// that speaking takes is missing.
    private func speak() {
        stage.speak(hub)
    }

    /// A new conversation, to type in. Work under way in another is asked about first: this stops it.
    private func compose() {
        guard hub.agent.isWorking else {
            hub.startOver()
            stage.show(.session)
            return
        }
        subject = nil
        showsStop = true
    }

    private func open(_ talk: Talk) {
        guard hub.agent.isWorking, hub.talk.id != talk.id else {
            hub.open(talk.id)
            stage.show(.session)
            return
        }
        subject = talk
        showsStop = true
    }

    /// One of the things to try, from Home before anything is kept. Setup comes first while there is no
    /// model to ask.
    private func begin(_ idea: String) {
        let ask: @MainActor () -> Void = {
            if !hub.agent.isWorking {
                hub.startOver()
            }
            stage.show(.session)
            hub.ask(idea)
        }
        if hub.setsUpFirst(for: .type) {
            stage.setUp(then: ask)
        } else {
            ask()
        }
    }
}

/// The wide action beneath Home. It says what the microphone and the work are doing, so it is drawn by
/// itself: Home is not drawn again each time they change.
private struct SpeakAction: View {
    @Environment(Hub.self) private var hub
    var width: CGFloat
    var action: () -> Void

    var body: some View {
        let words = AppContent.homeAction(hub)
        BarAction(title: words.title, symbol: words.symbol, identifier: "home.speak", width: width, action: action)
    }
}

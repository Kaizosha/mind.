import InterfaceKit
import Observation
import SwiftUI
import UIKit

/// Builds mind. from the shared Kaizōsha interface and keeps it current. The opening plays each time. The
/// first time, the mark and Start follow it. Once Start has been passed, the opening gives way to Home,
/// and the conversation and Preferences stand above Home in sheets.
@MainActor
final class MindInterface {
    /// What a touch held on the app's icon can ask for. The names are the ones in Info.plist.
    enum QuickAction: String {
        /// Into a conversation with the microphone on.
        case speak = "org.kaizosha.mind.speak"
        /// A new conversation, to type in.
        case compose = "org.kaizosha.mind.new"
    }

    let hub: Hub
    let stage = Stage()
    let launch: LaunchViewController
    private lazy var home = HomeViewController(hub: hub, stage: stage)

    /// How far the app has come since it was opened.
    private enum Step {
        /// The opening is playing.
        case opening
        /// Start stands on the screen, as it does once.
        case start
        /// Home is taking the screen.
        case arriving
        case home
    }

    private var step = Step.opening
    /// What waits for Home to be on the screen.
    private var waiting: [@MainActor (MindInterface) -> Void] = []

    /// - Parameter asked: Whether the app was opened to do one thing at once, by a quick action.
    init(hub: Hub, asked: Bool = false) {
        self.hub = hub
        // Asked for from elsewhere, by a shortcut, a quick action or a trial run, it keeps nobody waiting:
        // no opening is played, and Home is there at once.
        let direct = asked || hub.launch.autorun != nil || hub.launch.listens || hub.launch.asks != nil || Summons.shared.isWaiting
        launch = LaunchViewController(
            content: AppContent.start,
            opening: direct ? .none : .quotation(accessibilityLabel: AppContent.name)
        )
        // One switch for the status bar: statusBarHidden in app.json sets UIStatusBarHidden, and the kit
        // then keeps it hidden in every sheet too.
        launch.keepsStatusBarHidden = Bundle.main.object(forInfoDictionaryKey: "UIStatusBarHidden") as? Bool ?? false
        launch.onPrimaryAction = { [weak self] _ in self?.passStart() }
        launch.onSecondaryAction = { start in
            start.presentInterfaceSheet(root: HelpViewController(content: AppContent.help))
        }
        launch.onStartShown = { [weak self] _ in self?.startShown() }
        if direct || !Startup.showsStart(hub.launch) {
            // Start has been seen, or there is no time for it now: Home follows the opening.
            launch.onOpeningFinished = { [weak self] _ in self?.arrive() }
        }
        hub.showSession = { [weak self] in
            self?.whenHome { $0.stage.show(.session) }
        }
        // The choices are the app's own, so the reset on its page in the Settings app restores them too.
        InterfacePreferences.resetAppChoices = { [weak hub] in
            hub?.preferences.restoreDefaults()
            Shelving.restoreChoices()
        }
    }

    /// Called once the window is on the screen.
    func begin() {
        watch()
        hub.watchPilot()
        hub.followActivity()
        Task { await hub.runAtLaunch() }
    }

    // MARK: From the opening to Home

    private func startShown() {
        // Start rises again each time it is swiped away. Only the first rising is news.
        guard step == .opening else { return }
        step = .start
        if !waiting.isEmpty {
            arrive()
        }
    }

    /// Start's wide action. Start is passed for good, Home takes the screen, and a new conversation opens
    /// above it with the microphone on.
    private func passStart() {
        guard step == .start else { return }
        Startup.passStart(hub.launch, version: AppContent.installedVersion)
        whenHome { interface in
            interface.stage.show(.session)
            interface.hub.openMicrophone()
        }
    }

    /// Runs work once Home is the screen. Start gives way to Home for it, and an opening that is still
    /// playing then leads to Home.
    func whenHome(_ work: @escaping @MainActor (MindInterface) -> Void) {
        switch step {
        case .home:
            work(self)
        case .arriving:
            waiting.append(work)
        case .start:
            waiting.append(work)
            arrive()
        case .opening:
            waiting.append(work)
            if launch.onOpeningFinished == nil {
                // Start is not shown this time. It has not been passed, so it is shown the next.
                launch.onOpeningFinished = { [weak self] _ in self?.arrive() }
            }
        }
    }

    /// Puts Home on the screen in place of the opening, or of Start.
    private func arrive() {
        guard step == .opening || step == .start else { return }
        let start = step == .start ? launch.start : nil
        step = .arriving
        let reveal = { [weak self] in
            guard let self else { return }
            self.launch.reveal(self.home) { [weak self] in self?.arrived() }
        }
        if let start {
            // How to Use, or a page from one of Start's links, may stand above it. That closes first.
            start.returnToStart(then: reveal)
        } else {
            reveal()
        }
    }

    private func arrived() {
        step = .home
        let work = waiting
        waiting = []
        for item in work {
            item(self)
        }
        // What is new is shown once after an update, to whoever opened the app with nothing else in mind.
        if work.isEmpty, stage.sheet == nil, hub.launch.news || Startup.owesNews(hub.launch, version: AppContent.installedVersion) {
            stage.show(.news)
        }
    }

    // MARK: State

    private func watch() {
        withObservationTracking {
            _ = hub.agent.phase
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.phaseChanged()
                self?.watch()
            }
        }
    }

    private func phaseChanged() {
        switch hub.agent.phase {
        case .asking, .paused:
            // A step that waits to be allowed, and work that is paused, are answered in the conversation.
            whenHome { $0.stage.show(.session) }
        default:
            break
        }
    }

    // MARK: Quick actions

    /// Does what was asked for from the app's icon. False when it is nothing this build knows.
    @discardableResult
    func perform(_ item: UIApplicationShortcutItem) -> Bool {
        guard let action = QuickAction(rawValue: item.type) else { return false }
        whenHome { interface in
            let hub = interface.hub
            switch action {
            case .speak:
                if !hub.isLive {
                    hub.startOver()
                }
                interface.stage.show(.session)
                hub.openMicrophone()
            case .compose:
                // Work that is under way is not stopped from outside the app: the conversation it is in opens.
                if !hub.agent.isWorking {
                    hub.startOver()
                }
                interface.stage.show(.session)
            }
        }
        return true
    }
}

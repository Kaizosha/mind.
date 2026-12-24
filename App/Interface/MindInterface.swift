import InterfaceKit
import Observation
import SwiftUI
import UIKit

/// Builds mind. from the shared Kaizōsha interface and keeps it current: the opening and Start, the
/// conversation that stands above Start, and Preferences.
@MainActor
final class MindInterface {
    let hub: Hub
    let launch: LaunchViewController

    /// Whether the conversation is standing above Start.
    private var sessionIsOpen = false
    /// What Start's wide action says now, so that it is set only when it changes.
    private var spoken = ""

    init(hub: Hub) {
        self.hub = hub
        // Asked for from elsewhere, by a shortcut or a trial run, it opens straight into the conversation.
        let direct = hub.launch.autorun != nil || hub.launch.listens || Summons.shared.isWaiting
        launch = LaunchViewController(
            content: AppContent.start(action: AppContent.speakAction(hub)),
            opening: direct ? .none : .quotation(accessibilityLabel: AppContent.name)
        )
        launch.startRisesAnimated = !direct
        // One switch for the status bar: statusBarHidden in app.json sets UIStatusBarHidden, and the kit
        // then keeps it hidden in every sheet too.
        launch.keepsStatusBarHidden = Bundle.main.object(forInfoDictionaryKey: "UIStatusBarHidden") as? Bool ?? false
        launch.onPrimaryAction = { [weak self] _ in self?.openSession(speaking: true) }
        launch.onSecondaryAction = { [weak self] start in self?.showPreferences(from: start) }
        launch.onStartShown = { [weak self] _ in self?.stateChanged() }
        hub.showSession = { [weak self] in self?.openSession(speaking: false, animated: false) }
        // The choices are the app's own, so the reset on its page in the Settings app restores them too.
        InterfacePreferences.resetAppChoices = { [weak hub] in hub?.preferences.restoreDefaults() }
    }

    /// Called once the window is on the screen.
    func begin() {
        watch()
        hub.watchPilot()
        hub.followActivity()
        Task { await hub.runAtLaunch() }
    }

    // MARK: State

    /// Start's wide action says what the microphone and the Pilot are doing.
    private func watch() {
        withObservationTracking {
            _ = AppContent.speakAction(hub)
            _ = hub.agent.phase
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.stateChanged()
                self?.watch()
            }
        }
    }

    private func stateChanged() {
        let action = AppContent.speakAction(hub)
        let words = [action.symbol, action.title, action.value ?? ""].joined(separator: "|")
        if words != spoken {
            spoken = words
            launch.setPrimaryAction(action)
        }
        // A step that waits to be allowed, and work that is paused, are answered in the conversation.
        switch hub.agent.phase {
        case .asking, .paused:
            if !sessionIsOpen {
                openSession(speaking: false)
            }
        default:
            break
        }
    }

    // MARK: Actions

    /// Raises the conversation above Start, closing whatever else is open there first. speaking opens the
    /// microphone as well, which is what Start's wide action is for.
    func openSession(speaking: Bool, animated: Bool = true) {
        launch.whenStartIsReady { [weak self] start in
            guard let self else { return }
            guard !self.sessionIsOpen else {
                if speaking { self.hub.openMicrophone() }
                return
            }
            start.returnToStart { [weak self] in
                guard let self, !self.sessionIsOpen else { return }
                self.sessionIsOpen = true
                let hub = self.hub
                let session = InterfaceHostingController { SessionView().environment(hub) }
                start.presentInterfaceSheet(session, animated: animated, onDismiss: { [weak self] in
                    self?.sessionIsOpen = false
                    hub.adoptChoices()
                })
                if speaking { hub.openMicrophone() }
            }
        }
    }

    private func showPreferences(from start: StartViewController) {
        start.presentInterfaceSheet(root: AppContent.preferencesScreen(hub), onDismiss: { [weak hub] in hub?.adoptChoices() })
    }
}

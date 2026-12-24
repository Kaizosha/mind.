import InterfaceKit
import Observation
import UIKit

/// Setup: what mind. takes before it can be asked anything, how much of that it has, and the way to the
/// rest. A model to think with comes first, since nothing can be asked without one. Then the microphone,
/// which speaking takes and typing does not. Then the Pilot, which working other apps takes.
///
/// It comes up by itself on the way to a conversation: once whatever is ready, until it has been seen, and
/// after that whenever Speak or Send is stopped by something that is missing. There it stands in a sheet of
/// its own, with a button in its bar that leads on once there is a model. It is also a page of
/// Preferences, under Get Help, and there it has no such button.
final class SetupPage: SettingsPageViewController {
    private let hub: Hub
    /// Called when the person goes on from a Setup that stands in a sheet of its own. The handler closes it.
    private let onContinue: ((SetupPage) -> Void)?
    /// Where it thinks and what that takes: the rows of Preferences' Model page.
    private lazy var model = ModelSections(hub: hub, prefix: "setup", page: self) { [weak self] in self?.showChosen() }
    private var pickerView: UIView?
    private var chosenView: UIView?
    private var voiceView: UIView?
    private var pilotView: UIView?
    /// Whether iOS is asking the person about the microphone right now.
    private var asking = false

    /// - Parameter onContinue: Given when Setup stands in a sheet of its own, on the way to something.
    init(hub: Hub, onContinue: ((SetupPage) -> Void)? = nil) {
        self.hub = hub
        self.onContinue = onContinue
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Setup"
        view.accessibilityIdentifier = "setup.sheet"
        scrollView.accessibilityIdentifier = "setup.content"
        if onContinue != nil {
            let close = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.dismissInterfaceSheet() })
            close.accessibilityIdentifier = "setup.close"
            navigationItem.leftBarButtonItem = close
        }
        model.changed = { [weak self] in self?.showState() }
        watchPilot()
        // Back from the Settings app, where the microphone is allowed once it has been refused.
        NotificationCenter.default.addObserver(self, selector: #selector(cameBack), name: UIApplication.didBecomeActiveNotification, object: nil)
        Task { await hub.checkPilot() }
    }

    /// Everything is read again each time the page comes into view: a page that was pushed from it may
    /// have changed any of it.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showPicker()
        showChosen()
        showVoice()
        showPilot()
        showState()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        hub.sawSetup()
    }

    @objc private func cameBack() {
        guard isViewLoaded, view.window != nil else { return }
        showVoice()
        if hub.preferences.provider == .apple {
            // Apple Intelligence is switched on in the Settings app too.
            showChosen()
        }
        showState()
    }

    /// Puts a section where the one it replaces stood, or where it belongs when there was none: the
    /// sections stand in the order they are asked for.
    private func put(_ section: UIView, inPlaceOf old: UIView?, after earlier: [UIView?]) {
        var index = contentStack.arrangedSubviews.count
        if let old, let place = contentStack.arrangedSubviews.firstIndex(of: old) {
            index = place
            old.removeFromSuperview()
        } else if let before = earlier.compactMap({ $0 }).last, let place = contentStack.arrangedSubviews.firstIndex(of: before) {
            index = place + 1
        } else {
            index = 0
        }
        contentStack.insertArrangedSubview(section, at: min(index, contentStack.arrangedSubviews.count))
    }

    // MARK: A model

    private func showPicker() {
        let section = model.picker()
        put(section, inPlaceOf: pickerView, after: [])
        pickerView = section
    }

    private func showChosen() {
        let section = model.chosen()
        put(section, inPlaceOf: chosenView, after: [pickerView])
        chosenView = section
    }

    // MARK: The microphone

    private func showVoice() {
        let voice = hub.readiness.voice
        var rows: [UIView] = [GlassValueRow(title: "Microphone", value: voice.title, identifier: "setup.microphone")]
        let footer: String
        switch voice {
        case .allowed:
            footer = "A tap on Speak opens it, and it stays open until you turn it off. After a quiet spell it rests until it hears “mind”."
        case .unasked:
            rows.append(ActionButton(title: "Allow the Microphone", symbol: "mic.fill", style: .quiet, identifier: "setup.allowMicrophone") { [weak self] in
                self?.allow()
            })
            footer = "iOS asks twice: for speech recognition, which makes out your words, and for the microphone. Typing takes neither."
        case .refused:
            rows.append(GlassRowButton(title: "Allow in Settings", destination: .externalApplication, identifier: "setup.settings") {
                guard let settings = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(settings)
            })
            footer = "The microphone or speech recognition was refused, and only the Settings app can allow it again: turn both on there, under \(AppContent.name) Typing takes neither."
        case .off:
            footer = "This run was started with the microphone off."
        }
        let section = SettingsSectionView(title: "Hearing You", footer: footer, rows: rows)
        put(section, inPlaceOf: voiceView, after: [pickerView, chosenView])
        voiceView = section
    }

    /// Has iOS ask the person, which it does once. What they said is shown when they have.
    private func allow() {
        guard !asking else { return }
        asking = true
        Task { [weak self] in
            guard let self else { return }
            await self.hub.allowListening()
            self.asking = false
            self.showVoice()
            self.showState()
        }
    }

    // MARK: The Pilot

    /// The Pilot is made again whenever what it says has changed: it can be started or stopped at any time.
    private func watchPilot() {
        withObservationTracking {
            _ = hub.pilot == nil
            _ = hub.pilotChecked
            _ = hub.startingPilot
            _ = hub.pilotTrouble
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.pilotView != nil {
                    self.showPilot()
                }
                self.watchPilot()
            }
        }
    }

    private func showPilot() {
        let value: String
        let footer: String
        if let pilot = hub.pilot {
            value = "Ready"
            footer = "It can see and work \(pilot.deviceName), on \(pilot.system)."
        } else {
            value = hub.startingPilot ? "Starting" : (hub.pilotChecked ? "Not Running" : "Looking")
            footer = hub.pilotTrouble ?? "The Pilot is the part that looks at the screen and touches it, which is how \(AppContent.name) works other apps. It is an app of its own, called mindPilot-Runner, which a Mac installs. \(Self.starting) Without it \(AppContent.name) answers what you ask, and works no other app."
        }
        var rows: [UIView] = [GlassRowButton(title: "The Pilot", value: value, destination: .pushedPage, identifier: "setup.pilot") { [weak self] in
            guard let self else { return }
            self.navigationController?.pushViewController(PilotPage(hub: self.hub), animated: true)
        }]
        if hub.pilot == nil, PilotStarter.canOpen, !hub.startingPilot {
            rows.append(ActionButton(title: "Start the Pilot", symbol: "play.fill", style: .quiet, identifier: "setup.startPilot") { [weak self] in
                guard let self else { return }
                Task { await self.hub.startPilot() }
            })
        }
        let section = SettingsSectionView(title: "Working Other Apps", footer: footer, rows: rows)
        put(section, inPlaceOf: pilotView, after: [pickerView, chosenView, voiceView])
        pilotView = section
    }

    /// How the Pilot comes to be running, in this build.
    private static var starting: String {
        switch PilotStarter.way {
        case .mac: "In the simulator it is started from the Mac."
        case .mind: "It is started for you when you ask for something that takes it."
        case .person: "Open it from the Home Screen to start it."
        }
    }

    // MARK: How it stands

    /// Says how it stands beneath the title, and shows the button that leads on once there is a model.
    private func showState() {
        let state = hub.readiness
        navigationItem.subtitle = state.summary
        guard onContinue != nil else { return }
        let leadsOn = state.model == .ready
        if leadsOn, navigationItem.rightBarButtonItem == nil {
            let item = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.goOn() })
            item.style = .prominent
            item.accessibilityLabel = "Continue"
            item.accessibilityIdentifier = "setup.continue"
            navigationItem.setRightBarButton(item, animated: view.window != nil)
        } else if !leadsOn, navigationItem.rightBarButtonItem != nil {
            navigationItem.setRightBarButton(nil, animated: view.window != nil)
        }
    }

    private func goOn() {
        view.endEditing(true)
        onContinue?(self)
    }
}

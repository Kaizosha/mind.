import InterfaceKit
import Observation
import UIKit

/// Explains the Pilot, says how it is, and starts it.
final class PilotPage: SettingsPageViewController {
    private let hub: Hub
    private var status: UIView?

    init(hub: Hub) {
        self.hub = hub
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "The Pilot"
        showStatus()
        contentStack.addArrangedSubview(SettingsSectionView(title: "What It Is", rows: [
            SupportingTextView("mind. is the part that listens and thinks. The Pilot is the part that looks at the screen and touches it. iOS lets no app reach into another, so the Pilot runs under Apple’s own tools for testing apps, the one thing on an \(Device.name) that may tap anywhere."),
            SupportingTextView("It is an app of its own, called mindPilot-Runner on the Home Screen. It cannot come from the App Store or TestFlight: a Mac installs it."),
        ]))
        #if targetEnvironment(simulator)
        contentStack.addArrangedSubview(SettingsSectionView(title: "Starting It", rows: [
            SupportingTextView("In the simulator the Pilot is started from the Mac. In Terminal, in the mind folder, run Scripts/pilot start."),
        ]))
        #else
        if PilotStarter.canOpen {
            contentStack.addArrangedSubview(SettingsSectionView(title: "Starting It", rows: [
                SupportingTextView("It is started for you when you ask for something and it is not running. The screen shows the Pilot’s empty window for a moment, then comes back here."),
                SupportingTextView("Opening mindPilot-Runner from the Home Screen starts it too. Once started it stays in the background. Swiping it away in the app switcher stops it."),
            ]))
        } else {
            contentStack.addArrangedSubview(SettingsSectionView(title: "Starting It", rows: [
                SupportingTextView("Open mindPilot-Runner from the Home Screen. Its empty window shows for a moment, then mind. comes back to the front."),
                SupportingTextView("Once started it stays in the background. Swiping it away in the app switcher stops it."),
            ]))
        }
        contentStack.addArrangedSubview(SettingsSectionView(title: "When It Needs the Mac", rows: [
            SupportingTextView("To be installed, and again after this \(Device.name) has been restarted: a Mac loads Apple’s testing tools onto an \(Device.name), and a restart unloads them. And when its signing has run out: a year after it was installed with a paid developer account, a week with a free one."),
            SupportingTextView("For any of these, unlock the \(Device.name), have it on the same Wi-Fi as the Mac or on a cable, and in Terminal in the mind folder run Scripts/pilot start phone. Developer Mode has to be on: Settings, Privacy & Security, Developer Mode."),
        ]))
        #endif
        contentStack.addArrangedSubview(SettingsSectionView(title: "While It Works", rows: [
            SupportingTextView("It works in other apps while mind. stays in the background. Come back here to pause it. It asks before anything that sends, pays or deletes."),
        ]))
        watch()
        Task { await hub.checkPilot() }
    }

    /// The status section is made again whenever what it says has changed.
    private func watch() {
        withObservationTracking {
            _ = hub.pilot == nil
            _ = hub.pilotChecked
            _ = hub.startingPilot
            _ = hub.pilotTrouble
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.showStatus()
                self?.watch()
            }
        }
    }

    private func showStatus() {
        var rows: [UIView] = []
        var footer: String?
        if let pilot = hub.pilot {
            rows.append(GlassValueRow(title: "The Pilot", value: "Ready", identifier: "pilot.status"))
            footer = "It can see and work \(pilot.deviceName), on \(pilot.system)."
        } else {
            rows.append(GlassValueRow(title: "The Pilot", value: hub.startingPilot ? "Starting" : (hub.pilotChecked ? "Not Running" : "Looking"), identifier: "pilot.status"))
            if PilotStarter.canOpen, !hub.startingPilot {
                rows.append(ActionButton(title: "Start the Pilot", symbol: "play.fill", identifier: "pilot.start") { [weak self] in
                    guard let self else { return }
                    Task { await self.hub.startPilot() }
                })
            }
            footer = hub.pilotTrouble ?? "This page follows it: start it, and it shows here."
        }
        let section = SettingsSectionView(title: "How It Is", footer: footer, rows: rows)
        if let status, let index = contentStack.arrangedSubviews.firstIndex(of: status) {
            status.removeFromSuperview()
            contentStack.insertArrangedSubview(section, at: index)
        } else {
            contentStack.insertArrangedSubview(section, at: 0)
        }
        status = section
    }
}

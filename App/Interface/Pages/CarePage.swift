import InterfaceKit
import UIKit

/// What it asks before doing, how it is stopped, and how far it may go on its own.
final class CarePage: SettingsPageViewController {
    private let hub: Hub
    private var choices: Preferences { hub.preferences }

    init(hub: Hub) {
        self.hub = hub
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Care"

        let asks = GlassSwitchRow(title: "Ask Before Risky Taps", identifier: "care.confirms") { [weak self] on in
            self?.choices.confirms = on
        }
        asks.isOn = choices.confirms
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Asking First",
            footer: "It stops and asks before it taps anything that sends, pays, deletes or resets: a control that says Send, Pay, Delete, Reset and the like. An answer is for that one step. Allowing is done by hand; saying “no” refuses. It reads those words in English only, so stay close when the phone is in another language.",
            rows: [asks]
        ))

        let brake = GlassSwitchRow(title: "Volume Buttons Stop the Work", identifier: "care.volumeStops") { [weak self] on in
            self?.choices.volumeStops = on
        }
        brake.isOn = choices.volumeStops
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Stopping",
            footer: "With the volume buttons as a brake, pressing either one while it is working another app stops it. Saying “stop” and the Stop buttons always do.",
            rows: [brake]
        ))

        let steps = GlassRowButton(title: "Steps a Request", value: "\(choices.maxSteps)", destination: .menu, identifier: "care.maxSteps")
        steps.rowMenu = stepsMenu(for: steps)
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "How Far It Goes",
            footer: "How many times the model may be asked in one piece of work before it stops and says where it got to. A model on this \(Device.name) is kept to twenty.",
            rows: [steps]
        ))
    }

    private func stepsMenu(for row: GlassRowButton) -> UIMenu {
        let chosen = choices.maxSteps
        return UIMenu(children: stride(from: 10, through: 120, by: 10).map { count in
            UIAction(title: "\(count)", state: count == chosen ? .on : .off) { [weak self, weak row] _ in
                guard let self, let row else { return }
                self.choices.maxSteps = count
                row.rowValue = "\(count)"
                row.rowMenu = self.stepsMenu(for: row)
            }
        })
    }
}

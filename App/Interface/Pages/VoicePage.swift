import InterfaceKit
import UIKit

/// How it listens, when it rests, and whether it reads its answers aloud.
final class VoicePage: SettingsPageViewController {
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
        title = "Voice"

        let quiet = GlassRowButton(title: "After a Quiet Spell", value: Self.title(of: choices.afterQuiet), destination: .menu, identifier: "voice.afterQuiet")
        quiet.rowMenu = quietMenu(for: quiet)
        quiet.isEnabled = choices.keepsListening
        let sounds = GlassSwitchRow(title: "Sounds", identifier: "voice.sounds") { [weak self] on in
            self?.choices.voiceSounds = on
        }
        sounds.isOn = choices.voiceSounds
        sounds.isEnabled = choices.keepsListening
        let keeps = GlassSwitchRow(title: "Keep Listening", identifier: "voice.keepsListening") { [weak self, weak quiet, weak sounds] on in
            self?.choices.keepsListening = on
            quiet?.isEnabled = on
            sounds?.isEnabled = on
        }
        keeps.isOn = choices.keepsListening
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Listening",
            footer: "One tap opens the microphone and it stays open, in other apps too. Add to a task while it runs, talk over an answer, and say “stop” to halt the work. With Keep Listening off, each tap takes one request.",
            rows: [keeps, quiet, sounds]
        ))

        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Its Name",
            footer: "After half a minute of quiet it rests, and then takes only what begins with “mind” or has “hey mind” in it. “Never mind” and “mind you” do not wake it. What is not said to it is made out on this \(Device.name) and dropped.",
            rows: [GlassValueRow(title: "It Answers To", value: "mind", identifier: "voice.name")]
        ))

        let aloud = GlassSwitchRow(title: "Read Answers Aloud", identifier: "voice.speaksAnswers") { [weak self] on in
            self?.choices.speaksAnswers = on
        }
        aloud.isOn = choices.speaksAnswers
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Answers",
            footer: "It says what it found or did. Speak while it is talking and it stops to listen.",
            rows: [aloud]
        ))
    }

    private static func title(of choice: Attention.AfterQuiet) -> String {
        switch choice {
        case .name: "Wait for “mind”"
        case .everything: "Keep Taking Everything"
        case .close: "Close the Microphone"
        }
    }

    private func quietMenu(for row: GlassRowButton) -> UIMenu {
        let chosen = choices.afterQuiet
        return UIMenu(children: Attention.AfterQuiet.allCases.map { choice in
            UIAction(title: Self.title(of: choice), state: choice == chosen ? .on : .off) { [weak self, weak row] _ in
                guard let self, let row else { return }
                self.choices.afterQuiet = choice
                row.rowValue = Self.title(of: choice)
                row.rowMenu = self.quietMenu(for: row)
            }
        })
    }
}

import InterfaceKit
import UIKit

/// Which model does the thinking, how hard it thinks, and what it is shown.
final class ModelPage: SettingsPageViewController {
    private let hub: Hub
    private var choices: Preferences { hub.preferences }
    /// Where it thinks and what that takes, which Setup shows too.
    private lazy var model = ModelSections(hub: hub, prefix: "model", page: self) { [weak self] in self?.fill() }
    /// Everything beneath the choice of provider, which is made again when that choice changes.
    private var sections: [UIView] = []

    init(hub: Hub) {
        self.hub = hub
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Model"
        contentStack.addArrangedSubview(model.picker())
        fill()
    }

    private func fill() {
        sections.forEach { $0.removeFromSuperview() }
        sections = [model.chosen()]
        if choices.provider != .apple {
            sections += [speed(), seeing()]
        }
        let used = hub.agent.usage.input + hub.agent.usage.output
        if used > 0 {
            sections.append(SettingsSectionView(title: "This Conversation", rows: [
                GlassValueRow(title: "Tokens", value: used.formatted(), identifier: "model.tokens"),
            ]))
        }
        sections.forEach(contentStack.addArrangedSubview)
    }

    // MARK: Speed and seeing

    private func speed() -> UIView {
        let speeds = Speed.allCases
        let picker = GlassSegmentedRow(titles: speeds.map(\.title), identifier: "model.speed") { [weak self] index in
            self?.choices.speed = speeds[index]
        }
        picker.selectedIndex = speeds.firstIndex(of: choices.speed) ?? 0
        return SettingsSectionView(
            title: "Speed",
            footer: "Fastest thinks least before each step. Choose Careful for tasks that keep going wrong.",
            rows: [picker]
        )
    }

    private func seeing() -> UIView {
        let sharper = GlassSwitchRow(title: "Sharper Screenshots", identifier: "model.sharpPictures") { [weak self] on in
            self?.choices.sharpPictures = on
        }
        sharper.isOn = choices.sharpPictures
        sharper.isEnabled = choices.pictures
        let pictures = GlassSwitchRow(title: "Send Screenshots", identifier: "model.pictures") { [weak self, weak sharper] on in
            self?.choices.pictures = on
            sharper?.isEnabled = on
        }
        pictures.isOn = choices.pictures
        return SettingsSectionView(
            title: "Seeing",
            footer: "The model always gets a list of what is on screen. A screenshot lets it see pictures and layout as well. Turn screenshots off for a model that cannot see. Sharper ones cost four times as much to read.",
            rows: [pictures, sharper]
        )
    }
}

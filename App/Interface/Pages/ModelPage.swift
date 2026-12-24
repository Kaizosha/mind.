import InterfaceKit
import SwiftUI
import UIKit

/// Which model does the thinking, how hard it thinks, and what it is shown.
final class ModelPage: SettingsPageViewController {
    private let hub: Hub
    private var choices: Preferences { hub.preferences }
    /// Everything beneath the choice of provider, which is made again when that choice changes.
    private var sections: [UIView] = []
    private var lookupTrouble: String?
    private var looking = false

    init(hub: Hub) {
        self.hub = hub
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Model"
        let providers = Provider.allCases
        let picker = GlassSegmentedRow(titles: providers.map(\.title), identifier: "model.provider") { [weak self] index in
            guard let self else { return }
            self.choices.provider = providers[index]
            self.lookupTrouble = nil
            self.fill()
        }
        picker.selectedIndex = providers.firstIndex(of: choices.provider) ?? 0
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Where It Thinks",
            footer: "Claude is the most able. A server can be one of your own. A model on this \(Device.name) needs no key and no network.",
            rows: [picker]
        ))
        fill()
    }

    private func fill() {
        sections.forEach { $0.removeFromSuperview() }
        switch choices.provider {
        case .claude:
            sections = [claude(), speed(), seeing()]
        case .compatible:
            sections = [server(), speed(), seeing()]
        case .apple:
            sections = [apple()]
        }
        let used = hub.agent.usage.input + hub.agent.usage.output
        if used > 0 {
            sections.append(SettingsSectionView(title: "This Conversation", rows: [
                GlassValueRow(title: "Tokens", value: used.formatted(), identifier: "model.tokens"),
            ]))
        }
        sections.forEach(contentStack.addArrangedSubview)
    }

    // MARK: Claude

    private func claude() -> UIView {
        let model = GlassRowButton(title: "Model", value: Preferences.title(ofClaude: choices.claudeModel), destination: .menu, identifier: "model.claudeModel")
        model.rowMenu = claudeMenu(for: model)
        return SettingsSectionView(
            title: "Claude",
            footer: "The key stays in this \(Device.name)’s keychain and goes only to Anthropic. Make one at platform.claude.com. If Claude declines a request, another Claude model is asked in its place. Claude Opus 5.6 needs 30-day data retention on the account.",
            rows: [model] + keyRows(for: .claude, identifier: "model.claudeKey")
        )
    }

    private func claudeMenu(for row: GlassRowButton) -> UIMenu {
        let known = Preferences.claudeModels
        let chosen = choices.claudeModel
        let all = known.contains(chosen) ? known : known + [chosen]
        return UIMenu(children: all.map { name in
            UIAction(title: Preferences.title(ofClaude: name), state: name == chosen ? .on : .off) { [weak self, weak row] _ in
                guard let self, let row else { return }
                self.choices.claudeModel = name
                row.rowValue = Preferences.title(ofClaude: name)
                row.rowMenu = self.claudeMenu(for: row)
            }
        })
    }

    /// A field that takes a new key, and a row that removes the one that is kept. The key itself is never
    /// shown again once it is saved: the field only says that there is one.
    private func keyRows(for provider: Provider, identifier: String) -> [UIView] {
        let has = !Keychain.read(provider.keyName).isEmpty
        let field = GlassTextFieldRow(
            placeholder: has ? "Key saved. Type another to replace it" : (provider == .claude ? "API key" : "API key, if it needs one"),
            isSecure: true,
            identifier: identifier
        )
        field.field.textContentType = .password
        field.field.autocorrectionType = .no
        field.field.autocapitalizationType = .none
        field.field.returnKeyType = .done
        field.onChange = { text in
            // An empty field leaves the saved key alone; removing it has a row of its own.
            guard !text.trimmed.isEmpty else { return }
            Keychain.write(text, for: provider.keyName)
        }
        field.onSubmit = { [weak self] in
            self?.view.endEditing(true)
            self?.fill()
        }
        guard has else { return [field] }
        let remove = GlassRowButton(title: "Remove the Saved Key", destination: .sheet, identifier: identifier + ".remove") { [weak self] in
            self?.presentInterfaceActionSheet(InterfaceActionSheet(
                title: Text("Remove the Key?"),
                message: Text("The key is taken out of this \(Device.name)’s keychain. It still works wherever else you keep it."),
                action: "Remove Key",
                identifier: identifier + ".remove.confirm"
            ) { [weak self] in
                Keychain.write("", for: provider.keyName)
                self?.fill()
            })
        }
        return [field, remove]
    }

    // MARK: A server

    private func server() -> UIView {
        let address = GlassTextFieldRow(placeholder: "Server address", identifier: "model.serverAddress")
        address.text = choices.compatibleBase
        address.field.keyboardType = .URL
        address.field.autocorrectionType = .no
        address.field.autocapitalizationType = .none
        address.onChange = { [weak self] text in self?.choices.compatibleBase = text }

        let name = GlassTextFieldRow(placeholder: "Model", identifier: "model.serverModel")
        name.text = choices.compatibleModel
        name.field.autocorrectionType = .no
        name.field.autocapitalizationType = .none
        name.onChange = { [weak self] text in self?.choices.compatibleModel = text }

        let look = GlassRowButton(
            title: "Look Up Models",
            value: looking ? "Looking" : nil,
            destination: .pushedPage,
            identifier: "model.lookUp"
        ) { [weak self] in
            self?.lookUp()
        }

        let effort = GlassSwitchRow(title: "Tell It How Hard to Think", identifier: "model.effort") { [weak self] on in
            self?.choices.compatibleTakesEffort = on
        }
        effort.isOn = choices.compatibleTakesEffort

        return SettingsSectionView(
            title: "Server",
            footer: lookupTrouble ?? "Any server that speaks OpenAI’s chat completions with tools: OpenAI, OpenRouter, Gemini’s compatible address, or Ollama on a computer on your network. Give the address up to its /v1.",
            rows: [address] + keyRows(for: .compatible, identifier: "model.serverKey") + [name, look, effort]
        )
    }

    /// Asks the server what models it has, and offers them on a page of choices.
    private func lookUp() {
        guard !looking else { return }
        view.endEditing(true)
        guard let base = URL(string: choices.compatibleBase.trimmed), base.host != nil else {
            lookupTrouble = "That is not a web address."
            fill()
            return
        }
        looking = true
        lookupTrouble = nil
        fill()
        Task { [weak self] in
            let key = Keychain.read(Provider.compatible.keyName)
            var names: [String] = []
            var trouble: String?
            do {
                names = try await ChatEngine.models(base: base, key: key)
            } catch {
                trouble = error.localizedDescription
            }
            guard let self else { return }
            self.looking = false
            if trouble == nil, names.isEmpty {
                trouble = "The server listed no models."
            }
            self.lookupTrouble = trouble
            self.fill()
            guard trouble == nil else { return }
            let page = SelectionPageViewController(
                title: "Models on the Server",
                options: names.enumerated().map { SelectionOption(value: $0.element, title: $0.element, identifier: "\($0.offset)") },
                identifier: "model.serverModels",
                selection: { [weak self] in self?.choices.compatibleModel ?? "" },
                onSelect: { [weak self] name in
                    self?.choices.compatibleModel = name
                    self?.fill()
                }
            )
            self.navigationController?.pushViewController(page, animated: true)
        }
    }

    // MARK: On this iPhone

    private func apple() -> UIView {
        let trouble = AppleEngine.trouble
        return SettingsSectionView(
            title: "Apple Intelligence",
            footer: trouble ?? "The model Apple Intelligence keeps on this \(Device.name). It needs no key and no network, costs nothing, and what it reads never leaves the phone. It is far smaller than Claude: quick at short, plain tasks, and wrong more often on long ones. It works from the list of what is on screen, and is not shown screenshots.",
            rows: [GlassValueRow(title: "On This \(Device.name)", value: trouble == nil ? "Ready" : "Not Ready", identifier: "model.apple")]
        )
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

import InterfaceKit
import SwiftUI
import UIKit

/// The rows that say where mind. thinks and give that what it takes: the choice of Claude, a server or the
/// model on the device, and the key, the address or the name that goes with it. Preferences shows them on
/// its Model page and Setup shows them first, so a model is chosen in the same way in both.
@MainActor
final class ModelSections {
    private let hub: Hub
    private var choices: Preferences { hub.preferences }
    /// Begins the names the rows are found by: "model" on the Model page, "setup" in Setup.
    private let prefix: String
    /// The page the rows stand on, which their sheets and pages open from.
    private weak var page: UIViewController?
    /// Makes the rows again: another provider was chosen, a key was saved or removed, or the server answered.
    private let remake: () -> Void
    /// Called when something was chosen or typed that the model may have been waiting for.
    var changed: () -> Void = {}
    private var lookupTrouble: String?
    private var looking = false

    /// Where a key for Claude is made.
    private static let keysPage = URL(string: "https://platform.claude.com/keys/api-keys")

    init(hub: Hub, prefix: String, page: UIViewController, remake: @escaping () -> Void) {
        self.hub = hub
        self.prefix = prefix
        self.page = page
        self.remake = remake
    }

    /// The choice of where it thinks.
    func picker() -> UIView {
        let providers = Provider.allCases
        let picker = GlassSegmentedRow(titles: providers.map(\.title), identifier: "\(prefix).provider") { [weak self] index in
            guard let self else { return }
            self.choices.provider = providers[index]
            self.lookupTrouble = nil
            self.remake()
            self.changed()
        }
        picker.selectedIndex = providers.firstIndex(of: choices.provider) ?? 0
        return SettingsSectionView(
            title: "Where It Thinks",
            footer: "Claude is the most able. A server can be one of your own. A model on this \(Device.name) needs no key and no network.",
            rows: [picker]
        )
    }

    /// What the one that was chosen takes.
    func chosen() -> UIView {
        switch choices.provider {
        case .claude: claude()
        case .compatible: server()
        case .apple: apple()
        }
    }

    // MARK: Claude

    private func claude() -> UIView {
        let model = GlassRowButton(title: "Model", value: Preferences.title(ofClaude: choices.claudeModel), destination: .menu, identifier: "\(prefix).claudeModel")
        model.rowMenu = claudeMenu(for: model)
        return SettingsSectionView(
            title: "Claude",
            footer: "The key stays in this \(Device.name)’s keychain and goes only to Anthropic. Make one at platform.claude.com. If Claude declines a request, another Claude model is asked in its place. Claude Opus 5.6 needs 30-day data retention on the account.",
            rows: [model] + keyRows(for: .claude, identifier: "\(prefix).claudeKey")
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

    /// A field that takes a new key, and beneath it the way to get one, or a row that removes the one
    /// that is kept. The key itself is never shown again once it is saved: the field only says that there is one.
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
        field.onChange = { [weak self] text in
            // An empty field leaves the saved key alone; removing it has a row of its own.
            guard !text.trimmed.isEmpty else { return }
            Keychain.write(text, for: provider.keyName)
            self?.changed()
        }
        field.onSubmit = { [weak self] in
            self?.page?.view.endEditing(true)
            self?.remake()
            self?.changed()
        }
        guard has else {
            guard provider == .claude, let keysPage = Self.keysPage else { return [field] }
            let get = GlassRowButton(title: "Get an API Key", destination: .webPage, identifier: identifier + ".get") { [weak self] in
                self?.page?.presentWebPage(keysPage)
            }
            return [field, get]
        }
        let remove = GlassRowButton(title: "Remove the Saved Key", destination: .sheet, identifier: identifier + ".remove") { [weak self] in
            self?.page?.presentInterfaceActionSheet(InterfaceActionSheet(
                title: Text("Remove the Key?"),
                message: Text("The key is taken out of this \(Device.name)’s keychain. It still works wherever else you keep it."),
                action: "Remove Key",
                identifier: identifier + ".remove.confirm"
            ) { [weak self] in
                Keychain.write("", for: provider.keyName)
                self?.remake()
                self?.changed()
            })
        }
        return [field, remove]
    }

    // MARK: A server

    private func server() -> UIView {
        let address = GlassTextFieldRow(placeholder: "Server address", identifier: "\(prefix).serverAddress")
        address.text = choices.compatibleBase
        address.field.keyboardType = .URL
        address.field.autocorrectionType = .no
        address.field.autocapitalizationType = .none
        address.onChange = { [weak self] text in
            self?.choices.compatibleBase = text
            self?.changed()
        }

        let name = GlassTextFieldRow(placeholder: "Model", identifier: "\(prefix).serverModel")
        name.text = choices.compatibleModel
        name.field.autocorrectionType = .no
        name.field.autocapitalizationType = .none
        name.onChange = { [weak self] text in
            self?.choices.compatibleModel = text
            self?.changed()
        }

        let look = GlassRowButton(
            title: "Look Up Models",
            value: looking ? "Looking" : nil,
            destination: .pushedPage,
            identifier: "\(prefix).lookUp"
        ) { [weak self] in
            self?.lookUp()
        }

        let effort = GlassSwitchRow(title: "Tell It How Hard to Think", identifier: "\(prefix).effort") { [weak self] on in
            self?.choices.compatibleTakesEffort = on
        }
        effort.isOn = choices.compatibleTakesEffort

        return SettingsSectionView(
            title: "Server",
            footer: lookupTrouble ?? "Any server that speaks OpenAI’s chat completions with tools: OpenAI, OpenRouter, Gemini’s compatible address, or Ollama on a computer on your network. Give the address up to its /v1.",
            rows: [address] + keyRows(for: .compatible, identifier: "\(prefix).serverKey") + [name, look, effort]
        )
    }

    /// Asks the server what models it has, and offers them on a page of choices.
    private func lookUp() {
        guard !looking else { return }
        page?.view.endEditing(true)
        guard let base = URL(string: choices.compatibleBase.trimmed), base.host != nil else {
            lookupTrouble = "That is not a web address."
            remake()
            return
        }
        looking = true
        lookupTrouble = nil
        remake()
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
            self.remake()
            guard trouble == nil else { return }
            let list = SelectionPageViewController(
                title: "Models on the Server",
                options: names.enumerated().map { SelectionOption(value: $0.element, title: $0.element, identifier: "\($0.offset)") },
                identifier: "\(self.prefix).serverModels",
                selection: { [weak self] in self?.choices.compatibleModel ?? "" },
                onSelect: { [weak self] name in
                    self?.choices.compatibleModel = name
                    self?.remake()
                    self?.changed()
                }
            )
            self.page?.navigationController?.pushViewController(list, animated: true)
        }
    }

    // MARK: On this iPhone

    private func apple() -> UIView {
        let trouble = AppleEngine.trouble
        return SettingsSectionView(
            title: "Apple Intelligence",
            footer: trouble ?? "The model Apple Intelligence keeps on this \(Device.name). It needs no key and no network, costs nothing, and what it reads never leaves the phone. It is far smaller than Claude: quick at short, plain tasks, and wrong more often on long ones. It works from the list of what is on screen, and is not shown screenshots.",
            rows: [GlassValueRow(title: "On This \(Device.name)", value: trouble == nil ? "Ready" : "Not Ready", identifier: "\(prefix).apple")]
        )
    }
}

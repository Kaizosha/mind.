import InterfaceKit
import SwiftUI
import UIKit

/// Whether conversations are kept, how much there is of them, and the way to delete them all.
final class ConversationsPage: SettingsPageViewController {
    private let hub: Hub
    private let count = GlassValueRow(title: "Kept", value: "0", identifier: "conversations.count")
    private let size = GlassValueRow(title: "Storage", value: "", identifier: "conversations.size")
    private var deleting: GlassRowButton?

    init(hub: Hub) {
        self.hub = hub
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Conversations"

        let keeps = GlassSwitchRow(title: "Keep Conversations", identifier: "conversations.keeps") { [weak self] on in
            self?.hub.preferences.keepsConversations = on
        }
        keeps.isOn = hub.preferences.keepsConversations
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Keeping",
            footer: "What you ask and what it answers is kept on this \(Device.name), so you can read it again on Home and go on from where it stopped. Pictures of the screen are never kept. Turned off, nothing new is kept, and what is already here stays until you delete it.",
            rows: [keeps]
        ))

        contentStack.addArrangedSubview(SettingsSectionView(
            title: "On This \(Device.name)",
            footer: "Conversations are in \(AppContent.name)’s own storage. One leaves it only when you share it.",
            rows: [count, size]
        ))

        let deleting = GlassRowButton(title: "Delete All Conversations", destination: .sheet, identifier: "conversations.deleteAll") { [weak self] in
            self?.askToDeleteAll()
        }
        self.deleting = deleting
        contentStack.addArrangedSubview(SettingsSectionView(
            title: "Deleting",
            footer: "One conversation is deleted on Home: touch and hold it. Deleting cannot be undone.",
            rows: [deleting]
        ))
        refresh()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refresh()
    }

    /// Says how many there are and how much room they take, now.
    private func refresh() {
        let kept = hub.library.talks.filter { !$0.lines.isEmpty }.count
        count.value = "\(kept)"
        deleting?.isEnabled = kept > 0
        Task { [weak self, library = hub.library] in
            let bytes = await library.size()
            self?.size.value = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        }
    }

    private func askToDeleteAll() {
        let kept = hub.library.talks.filter { !$0.lines.isEmpty }.count
        guard kept > 0 else { return }
        presentInterfaceActionSheet(InterfaceActionSheet(
            title: Text("Delete All Conversations?"),
            message: Text(verbatim: kept == 1
                ? "The one conversation kept on this \(Device.name) is deleted. This cannot be undone."
                : "All \(kept) conversations kept on this \(Device.name) are deleted. This cannot be undone."),
            action: "Delete All",
            identifier: "conversations.deleteAll.confirm"
        ) { [weak self] in
            self?.hub.removeAll()
            self?.refresh()
        })
    }
}

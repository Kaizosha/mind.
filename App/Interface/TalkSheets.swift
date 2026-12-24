import InterfaceKit
import SwiftUI

/// The sheets that ask about a kept conversation. Home and the conversation itself ask in the same words.
@MainActor
enum TalkSheets {
    /// Asks for a name. Saved empty, the conversation goes back to being called by what was first asked.
    /// - Parameter prefix: The screen that asks, which begins the names its controls are found by.
    static func rename(_ talk: Talk, in library: Library, prefix: String) -> InterfaceNameSheet {
        InterfaceNameSheet(
            title: "Rename Conversation",
            prompt: "Name",
            initialName: talk.asked > 0 || !talk.name.trimmed.isEmpty ? talk.title : "",
            allowsEmpty: true,
            fieldIdentifier: "\(prefix).rename.field",
            saveIdentifier: "\(prefix).rename.save"
        ) { name in
            library.rename(talk.id, to: name)
        }
    }

    /// Asks before a conversation is deleted, which cannot be undone.
    static func delete(_ talk: Talk, prefix: String, perform: @escaping () -> Void) -> InterfaceActionSheet {
        InterfaceActionSheet(
            title: Text("Delete Conversation?"),
            message: Text(verbatim: "\(TalkCard.heading(of: talk).clipped(to: 90)) is deleted from this \(Device.name). This cannot be undone."),
            action: "Delete Conversation",
            identifier: "\(prefix).delete.confirm",
            perform: perform
        )
    }
}

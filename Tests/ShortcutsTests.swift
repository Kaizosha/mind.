import Foundation
import Testing
@testable import mind

/// The words Shortcuts and Siri show for what the app can be asked to do. Apple reads them when a build is
/// uploaded, and refuses the build when a description names a device: 1.0 (3) was refused for saying
/// "on this iPhone", and reached no one.
///
/// They are read where Apple reads them, in the list Xcode puts into the app and into its Live Activity, so
/// an action that is added later is looked at too.
@Suite struct ShortcutsTests {
    private func actions() throws -> [JSON.Member] {
        let app = Bundle.main.bundleURL
        return try [app, app.appending(path: "PlugIns/mindActivity.appex")].flatMap { place in
            let list = try Data(contentsOf: place.appending(path: "Metadata.appintents/extract.actionsdata"))
            return try #require(try JSON(parsing: list)["actions"]?.members)
        }
    }

    private func title(_ action: JSON) -> String {
        action["title"]?["key"]?.string ?? ""
    }

    private func description(_ action: JSON) -> String {
        action["descriptionMetadata"]?["descriptionText"]?["key"]?.string ?? ""
    }

    @Test func everyActionSaysWhatItDoes() throws {
        let actions = try actions()
        #expect(actions.contains { $0.key == "AskMind" })
        for action in actions {
            #expect(!title(action.value).isEmpty && !description(action.value).isEmpty,
                    "\(action.key) is missing its title or its description")
        }
    }

    /// Apple's check named "iphone". An iPad is the same kind of word, and the app runs on both.
    @Test func noActionNamesADevice() throws {
        for action in try actions() {
            for device in ["iphone", "ipad"] {
                #expect(![title(action.value), description(action.value)].contains { $0.localizedCaseInsensitiveContains(device) },
                        "\(action.key) says \(device). Apple refuses such a build: say what it does without the device.")
            }
        }
    }
}

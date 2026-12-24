import AppIntents
import Foundation
import Testing
@testable import mind

/// The words Shortcuts and Siri show for what the app can be asked to do. Apple reads them when a build is
/// uploaded, and refuses the build when a description names a device: 1.0 (3) was refused for saying
/// "on this iPhone", and reached no one.
@Suite struct ShortcutsTests {
    private struct Shown {
        var name: String
        var title: LocalizedStringResource
        var description: IntentDescription?

        var words: [String] {
            [String(localized: title), description.map { String(localized: $0.descriptionText) } ?? ""]
        }
    }

    /// Every action that is declared, the app's own and the Live Activity's.
    private var shown: [Shown] {
        [
            Shown(name: "TalkToMind", title: TalkToMind.title, description: TalkToMind.description),
            Shown(name: "AskMind", title: AskMind.title, description: AskMind.description),
            Shown(name: "AllowStep", title: AllowStep.title, description: AllowStep.description),
            Shown(name: "RefuseStep", title: RefuseStep.title, description: RefuseStep.description),
            Shown(name: "StopMind", title: StopMind.title, description: StopMind.description),
            Shown(name: "SwitchMicrophone", title: SwitchMicrophone.title, description: SwitchMicrophone.description),
            Shown(name: "EndMind", title: EndMind.title, description: EndMind.description),
        ]
    }

    @Test func everyActionSaysWhatItDoes() {
        for action in shown {
            #expect(action.words.allSatisfy { !$0.isEmpty }, "\(action.name) is missing its title or its description")
        }
    }

    /// Apple's check named "iphone". An iPad is the same kind of word, and the app runs on both.
    @Test func noActionNamesADevice() {
        for action in shown {
            for device in ["iphone", "ipad"] {
                #expect(!action.words.contains { $0.localizedCaseInsensitiveContains(device) }, "\(action.name) says \(device)")
            }
        }
    }
}

import XCTest

/// Walks the screens and keeps a picture of each, for looking at a change before it ships.
///
/// Skipped unless a folder is named for the pictures:
///
///     TEST_RUNNER_MIND_PICTURES=/tmp/mind-pictures xcodebuild test ... -only-testing:mindUITests/ScreenTour
@MainActor
final class ScreenTour: XCTestCase {
    private var folder = ""

    override func setUp() async throws {
        continueAfterFailure = true
        folder = ProcessInfo.processInfo.environment["MIND_PICTURES"] ?? ""
        guard !folder.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_MIND_PICTURES to a folder to take the pictures.")
        }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        XCUIDevice.shared.orientation = .portrait
    }

    private func keep(_ name: String) {
        // Whatever is moving comes to rest first.
        Thread.sleep(forTimeInterval: 1.2)
        let picture = XCUIScreen.main.screenshot().pngRepresentation
        try? picture.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    private func launched(_ environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = environment.merging(["MIND_VOICE": "0", "MIND_SPEAKS": "0"]) { given, _ in given }
        app.launch()
        return app
    }

    func testTour() {
        var app = launched([:])
        func element(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier] }

        XCTAssertTrue(element("start.primary").waitForExistence(timeout: 30))
        keep("01-start")

        element("start.primary").tap()
        XCTAssertTrue(element("session.close").waitForExistence(timeout: 5))
        keep("02-conversation")

        element("session.preferences").tap()
        XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5))
        keep("03-preferences")
        app.swipeUp()
        keep("04-preferences-more")
        app.swipeUp()
        keep("05-preferences-end")
        app.swipeDown()
        app.swipeDown()

        for (row, name) in [("preferences.model", "06-model"), ("preferences.voice", "07-voice"), ("preferences.care", "08-care"), ("preferences.pilot", "09-pilot")] {
            element(row).tap()
            Thread.sleep(forTimeInterval: 0.6)
            keep(name)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5))
        }
        element("preferences.help").tap()
        XCTAssertTrue(element("help.close").waitForExistence(timeout: 5))
        keep("10-how-to-use")

        // A request that cannot be asked, to see the conversation with words in it.
        app = launched(["MIND_PROVIDER": "compatible", "MIND_BASE": "nowhere", "MIND_AUTORUN": "What is on my calendar today?"])
        XCTAssertTrue(element("session.close").waitForExistence(timeout: 30))
        keep("11-conversation-said")

        // The question before a step that cannot be taken back, with nothing behind it.
        app = launched(["MIND_ASKS": "Tap “Delete Contact”|Contacts"])
        XCTAssertTrue(element("approval.allow").waitForExistence(timeout: 30))
        keep("12-approval")
        element("approval.refuse").tap()
        keep("13-refused")
    }
}

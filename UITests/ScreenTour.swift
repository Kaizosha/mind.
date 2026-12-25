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

    /// Nothing is heard, said or sent, and nothing is read from the simulator or left on it.
    private func launched(_ environment: [String: String]) -> XCUIApplication {
        let app = XCUIApplication()
        let quiet = [
            "MIND_VOICE": "0", "MIND_SPEAKS": "0", "MIND_SOUNDS": "0", "MIND_PROVIDER": "compatible", "MIND_BASE": "nowhere",
            "MIND_LIBRARY": "none", "MIND_CHOICES": "none", "MIND_START": "0", "MIND_SETUP": "0",
        ]
        app.launchEnvironment = environment.merging(quiet) { given, _ in given }
        app.launch()
        return app
    }

    func testTour() {
        var app = launched(["MIND_START": "1"])
        func element(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier] }
        func choose(_ title: String) {
            let item = app.buttons[title].firstMatch
            XCTAssertTrue(item.comes(), "\(title) is in the menu")
            item.tap()
        }
        /// Closes a menu without choosing from it: a touch on the bar at the top, where no menu reaches.
        func leaveMenu() {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
            Thread.sleep(forTimeInterval: 0.6)
        }

        // A new install: Start, How to Use, and on to Home with a conversation above it.
        XCTAssertTrue(element("start.primary").comes(within: 30))
        keep("01-start")
        element("start.secondary").tap()
        XCTAssertTrue(element("help.close").comes())
        keep("02-how-to-use")
        element("help.close").tap()
        XCTAssertTrue(element("start.primary").comes())
        element("start.primary").tap()
        XCTAssertTrue(element("session.close").comes(within: 10))
        keep("03-conversation-new")
        element("session.close").tap()
        XCTAssertTrue(element("home.speak").comes())
        keep("04-home-empty")

        // Home with conversations on it, which are made up.
        app = launched(["MIND_LIBRARY": "sample"])
        XCTAssertTrue(element("home.speak").comes(within: 30))
        keep("05-home")
        element("home.arrange").tap()
        keep("06-home-arrange")
        choose("List")
        keep("07-home-list")
        element("home.arrange").tap()
        choose("Cards")
        Thread.sleep(forTimeInterval: 0.6)
        let cards = app.buttons.matching(identifier: "home.conversation")
        cards.firstMatch.press(forDuration: 0.8)
        keep("08-home-menu")
        choose("Rename")
        XCTAssertTrue(element("home.rename.field").comes())
        keep("09-rename")
        element("home.rename.save.cancel").tap()
        XCTAssertTrue(element("home.speak").comes())
        cards.firstMatch.press(forDuration: 0.8)
        choose("Delete")
        XCTAssertTrue(element("home.delete.confirm").comes())
        keep("10-delete")
        element("home.delete.confirm.cancel").tap()
        XCTAssertTrue(element("home.speak").comes())
        app.buttons["Search"].firstMatch.tap()
        if app.searchFields.firstMatch.comes() {
            app.searchFields.firstMatch.typeText("coffee")
        }
        keep("11-home-search")

        // A kept conversation, taken up again, and what can be done with it.
        app = launched(["MIND_LIBRARY": "sample"])
        XCTAssertTrue(element("home.speak").comes(within: 30))
        app.buttons.matching(identifier: "home.conversation").element(boundBy: 1).tap()
        XCTAssertTrue(element("session.more").comes())
        keep("12-conversation-kept")
        element("session.more").tap()
        keep("13-conversation-more")
        choose("Preferences")
        XCTAssertTrue(element("preferences.close").comes())
        keep("14-preferences")
        app.swipeUp()
        keep("15-preferences-more")
        app.swipeUp()
        keep("16-preferences-end")
        // Held, the mark at the end opens the letter from the maker.
        element("preferences.logo").press(forDuration: 0.8)
        XCTAssertTrue(element("credits.close").comes())
        // It is written as it opens.
        Thread.sleep(forTimeInterval: 2)
        keep("30-made-by")
        element("credits.close").tap()
        XCTAssertTrue(element("preferences.close").comes())
        app.swipeDown()
        app.swipeDown()

        let pages = [
            ("preferences.model", "17-model"), ("preferences.voice", "18-voice"), ("preferences.care", "19-care"),
            ("preferences.conversations", "20-conversations"), ("preferences.pilot", "21-pilot"),
        ]
        for (row, name) in pages {
            element(row).tap()
            Thread.sleep(forTimeInterval: 0.6)
            keep(name)
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(element("preferences.close").comes())
        }

        // What is new, as it is shown once after an update.
        app = launched(["MIND_NEWS": "1"])
        XCTAssertTrue(element("version.continue").comes(within: 30))
        keep("22-news")

        // A request that cannot be asked, to see the conversation with words in it.
        app = launched(["MIND_AUTORUN": "What is on my calendar today?"])
        XCTAssertTrue(element("session.close").comes(within: 30))
        keep("23-conversation-said")

        // The question before a step that cannot be taken back, with nothing behind it.
        app = launched(["MIND_ASKS": "Tap “Delete Contact”|Contacts"])
        XCTAssertTrue(element("approval.allow").comes(within: 30))
        keep("24-approval")
        element("approval.refuse").tap()
        keep("25-refused")

        // Setup, as the first tap on Speak finds it on a new install, and as it stands with a model.
        app = launched(["MIND_START": "1", "MIND_SETUP": "", "MIND_PROVIDER": "claude"])
        XCTAssertTrue(element("start.primary").comes(within: 30))
        element("start.primary").tap()
        XCTAssertTrue(element("setup.close").comes(within: 10))
        keep("26-setup")
        app.swipeUp()
        keep("27-setup-more")
        app = launched(["MIND_SETUP": "1", "MIND_BASE": "http://127.0.0.1:9/v1", "MIND_MODEL": "none"])
        XCTAssertTrue(element("home.speak").comes(within: 30))
        element("home.speak").tap()
        XCTAssertTrue(element("setup.continue").comes(within: 10))
        keep("28-setup-ready")
    }

    /// A conversation longer than the screen, moved a little, so that its words pass beneath the bar at the top
    /// and what stands at the bottom.
    func testLongConversation() {
        let app = launched(["MIND_LIBRARY": "sample"])
        let long = app.buttons.matching(identifier: "home.conversation").matching(NSPredicate(format: "label CONTAINS 'headline'")).firstMatch
        XCTAssertTrue(long.comes(within: 30))
        long.tap()
        XCTAssertTrue(app.descendants(matching: .any)["session.more"].comes())
        Thread.sleep(forTimeInterval: 0.6)
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 130)), withVelocity: .slow, thenHoldForDuration: 0.3)
        keep("29-conversation-long")
    }
}

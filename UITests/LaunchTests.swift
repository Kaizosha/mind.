import XCTest

/// The checks every Kaizōsha app starts with: the opening, Start, Preferences and the kit's turning
/// rules. Then mind.'s own: the conversation above Start, the pages of Preferences, and the mark the
/// Pilot knows the app by.
@MainActor
final class LaunchTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        // The screens are what is checked here. The microphone stays closed, so nothing asks for it and
        // nothing is heard; nothing is said aloud, which in a simulator would come out of the Mac; and the
        // model is a server with no address, so nothing is sent anywhere.
        app.launchEnvironment["MIND_VOICE"] = "0"
        app.launchEnvironment["MIND_SPEAKS"] = "0"
        app.launchEnvironment["MIND_PROVIDER"] = "compatible"
        app.launchEnvironment["MIND_BASE"] = "nowhere"
        app.launch()
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// How long Start is given to come up. A simulator on a busy Mac takes its time over the opening.
    private static let patience: TimeInterval = 30

    private func openConversation() {
        XCTAssertTrue(element("start.primary").waitForExistence(timeout: Self.patience))
        element("start.primary").tap()
        XCTAssertTrue(element("session.close").waitForExistence(timeout: 5))
    }

    // MARK: The kit's rules

    func testOpeningShowsTheMarkAboveStart() {
        let mark = element("launch.kaizosha"), primary = element("start.primary")
        XCTAssertTrue(primary.waitForExistence(timeout: Self.patience))
        XCTAssertTrue(mark.waitForExistence(timeout: 5))
        XCTAssertTrue(element("start.secondary").isHittable)
        XCTAssertTrue(element("start.privacy").isHittable)
        if !isPad { XCTAssertLessThan(mark.frame.maxY, primary.frame.minY) }
    }

    func testPreferencesOpensItsPagesAndCloses() {
        XCTAssertTrue(element("start.secondary").waitForExistence(timeout: Self.patience))
        element("start.secondary").tap()
        XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5))
        XCTAssertFalse(element("start.primary").exists, "Start is hidden from VoiceOver while covered.")
        XCTAssertTrue(element("preferences.status").exists)
        let pages = [
            ("preferences.model", "model.provider"),
            ("preferences.voice", "voice.keepsListening"),
            ("preferences.care", "care.confirms"),
            ("preferences.pilot", "pilot.status"),
        ]
        for (row, control) in pages {
            element(row).tap()
            XCTAssertTrue(element(control).waitForExistence(timeout: 5), "\(row) opens its page")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5), "back from \(row)")
        }
        element("preferences.close").tap()
        XCTAssertTrue(element("start.primary").waitForExistence(timeout: 5))
    }

    /// Every device turns. From iOS 27 Start stays beneath the mark on its side, never beside it, and it
    /// is still there after Preferences opens and closes.
    func testTurningFollowsTheKit() throws {
        guard #available(iOS 27, *) else {
            throw XCTSkip("Before iOS 27 an iPhone keeps Start upright.")
        }
        let mark = element("launch.kaizosha"), primary = element("start.primary")
        XCTAssertTrue(primary.waitForExistence(timeout: Self.patience))
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        let beneath = NSPredicate { _, _ in
            window.frame.width > window.frame.height && mark.frame.midY < primary.frame.minY && primary.isHittable
        }
        wait(for: [expectation(for: beneath, evaluatedWith: nil)], timeout: 10)
        element("start.secondary").tap()
        XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5))
        element("preferences.close").tap()
        wait(for: [expectation(for: beneath, evaluatedWith: nil)], timeout: 10)
    }

    // MARK: mind.

    func testSpeakOpensTheConversationAndItCloses() {
        openConversation()
        XCTAssertTrue(element("session.field").exists)
        XCTAssertTrue(element("session.action").exists)
        XCTAssertTrue(element("session.idea.0").exists)
        XCTAssertFalse(element("start.primary").exists, "Start is hidden from VoiceOver while covered.")
        element("session.close").tap()
        XCTAssertTrue(element("start.primary").waitForExistence(timeout: 5))
    }

    /// What is typed is asked, and when it cannot be, the conversation says why in its own words.
    func testWhatIsTypedIsAskedAndTroubleIsSaid() {
        openConversation()
        let field = element("session.field")
        field.tap()
        field.typeText("What time is it?")
        element("session.action").tap()
        let asked = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "What time is it?")).firstMatch
        XCTAssertTrue(asked.waitForExistence(timeout: 5))
        let trouble = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "not a web address")).firstMatch
        XCTAssertTrue(trouble.waitForExistence(timeout: 10))
        // A new conversation clears it.
        element("session.new").tap()
        XCTAssertTrue(element("session.idea.0").waitForExistence(timeout: 5))
    }

    func testPreferencesOpensAboveTheConversation() {
        openConversation()
        element("session.preferences").tap()
        XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5))
        XCTAssertTrue(element("preferences.status").exists)
        element("preferences.close").tap()
        XCTAssertTrue(element("session.close").waitForExistence(timeout: 5))
    }

    // MARK: Asking first

    /// Starts the app again with a step to ask about. Nothing stands behind the question.
    private func askAboutAStep() {
        app.terminate()
        app.launchEnvironment["MIND_ASKS"] = "Tap “Delete Contact”|Contacts"
        app.launch()
        XCTAssertTrue(element("approval.allow").waitForExistence(timeout: Self.patience))
    }

    private func said(_ words: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// A step that cannot be taken back is put to the person, and No is one tap.
    func testARiskyStepIsAskedAboutAndCanBeRefused() {
        askAboutAStep()
        XCTAssertTrue(element("approval.action").label.contains("Delete Contact"))
        XCTAssertTrue(element("approval.action").label.contains("Contacts"))
        XCTAssertTrue(element("approval.refuse").isHittable)
        element("approval.refuse").tap()
        XCTAssertTrue(said("Not allowed: Tap “Delete Contact”.").waitForExistence(timeout: 5))
        XCTAssertFalse(element("approval.allow").exists)
    }

    /// Allowing takes a tap on Allow, and nothing else.
    func testARiskyStepIsAllowedByHand() {
        askAboutAStep()
        element("approval.allow").tap()
        XCTAssertTrue(said("Allowed: Tap “Delete Contact”.").waitForExistence(timeout: 5))
    }

    /// Closing the question any other way is a refusal: pulling the sheet down must never allow.
    func testClosingTheQuestionRefuses() {
        askAboutAStep()
        let top = app.navigationBars["Allow This?"].firstMatch
        XCTAssertTrue(top.waitForExistence(timeout: 5))
        let from = top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        from.press(forDuration: 0.05, thenDragTo: low, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(said("Not allowed: Tap “Delete Contact”.").waitForExistence(timeout: 8))
        XCTAssertFalse(said("Allowed: Tap").exists)
    }

    /// The Pilot knows this run of the app by a mark on its window, and has to find it whatever sheet stands
    /// on the screen.
    func testThePilotsMarkStaysReadable() {
        let marked = app.windows.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mind.key."))
        XCTAssertTrue(element("start.primary").waitForExistence(timeout: Self.patience))
        XCTAssertEqual(marked.count, 1, "on Start")
        openConversation()
        XCTAssertEqual(marked.count, 1, "under the conversation")
        element("session.preferences").tap()
        XCTAssertTrue(element("preferences.close").waitForExistence(timeout: 5))
        XCTAssertEqual(marked.count, 1, "under Preferences")
    }
}

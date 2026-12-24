import XCTest

/// The Live Activity's buttons, pressed where a person presses them: in the list that is pulled down over
/// the Home Screen, with the app behind. Mic Off pauses the session and does not end it: the activity
/// stays, and Mic On carries on from there.
///
/// The microphone is only acted out (MIND_VOICE=pretend), so nothing is heard and nothing asks to be.
@MainActor
final class LiveActivityTests: XCTestCase {
    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var folder = ""

    private static let patience: TimeInterval = 30

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        folder = ProcessInfo.processInfo.environment["MIND_PICTURES"] ?? ""
        app = XCUIApplication()
        app.launchEnvironment["MIND_VOICE"] = "pretend"
        app.launchEnvironment["MIND_LISTEN"] = "1"
        app.launchEnvironment["MIND_SPEAKS"] = "0"
        app.launchEnvironment["MIND_SOUNDS"] = "0"
        app.launchEnvironment["MIND_PROVIDER"] = "compatible"
        app.launchEnvironment["MIND_BASE"] = "nowhere"
        app.launchEnvironment["MIND_LIBRARY"] = "none"
        app.launch()
        // The conversation is up above Home and, as far as the screen knows, listening.
        XCTAssertTrue(app.descendants(matching: .any)["session.heard"].waitForExistence(timeout: Self.patience))
    }

    override func tearDown() async throws {
        // Nothing of the session is left for the next test: its activity would be taken up as a pause.
        if end.exists {
            end.tap()
        }
        app.terminate()
        XCUIDevice.shared.press(.home)
    }

    private var off: XCUIElement { springboard.buttons["Turn the microphone off"].firstMatch }
    private var on: XCUIElement { springboard.buttons["Turn the microphone on"].firstMatch }
    private var end: XCUIElement { springboard.buttons["End the session"].firstMatch }

    private func says(_ words: String) -> XCUIElement {
        springboard.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// Leaves the app and pulls the list of notifications down, where the Live Activity is whole.
    private func showTheList() {
        XCUIDevice.shared.press(.home)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.0))
        let low = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.8))
        top.press(forDuration: 0.05, thenDragTo: low)
    }

    private func gone(_ element: XCUIElement, within seconds: TimeInterval = 10) -> Bool {
        let leaves = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        return XCTWaiter().wait(for: [leaves], timeout: seconds) == .completed
    }

    private func keep(_ name: String) {
        guard !folder.isEmpty else { return }
        Thread.sleep(forTimeInterval: 0.8)
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    func testMicOffPausesTheSessionAndMicOnCarriesItOn() {
        showTheList()
        XCTAssertTrue(off.waitForExistence(timeout: 15), "the Live Activity is up while it listens")
        XCTAssertTrue(says("listening").exists)
        keep("20-activity-listening")
        off.tap()

        // Paused and not gone: the activity stays, with the way to carry on and the way to end.
        XCTAssertTrue(on.waitForExistence(timeout: 10), "Mic Off keeps the activity")
        XCTAssertTrue(end.exists)
        XCTAssertTrue(says("paused").exists)
        XCTAssertTrue(says("the microphone is off").exists)
        XCTAssertFalse(off.exists)
        keep("21-activity-paused")

        on.tap()
        XCTAssertTrue(off.waitForExistence(timeout: 10), "Mic On carries the session on")
        XCTAssertTrue(says("listening").exists)

        // And the cross ends it for good.
        off.tap()
        XCTAssertTrue(end.waitForExistence(timeout: 10))
        end.tap()
        XCTAssertTrue(gone(on), "End takes the activity away")
    }

    /// A paused session is still there after the app has been ended. The system starts the app again for
    /// the button alone, with no window, and with nothing on its command line: the microphone is real
    /// then, and on a simulator the app has no leave to open it. It says so, and stays paused.
    func testAPausedSessionOutlivesTheApp() {
        showTheList()
        XCTAssertTrue(off.waitForExistence(timeout: 15))
        off.tap()
        XCTAssertTrue(on.waitForExistence(timeout: 10))

        app.terminate()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(on.exists, "ending the app leaves the paused session on the screen")

        on.tap()
        XCTAssertTrue(says("open mind. to turn it on").waitForExistence(timeout: 20), "the app was started for the button, and answered")
        XCTAssertTrue(on.exists)
        keep("22-activity-trouble")

        end.tap()
        XCTAssertTrue(gone(on), "End works with the app started for it too")
    }

    /// The app's own microphone button pauses as well, and says so.
    func testTheAppsOwnButtonPausesToo() {
        let button = app.descendants(matching: .any)["session.action"]
        XCTAssertEqual(button.label, "Turn the microphone off")
        button.tap()
        let paused = NSPredicate(format: "label == %@", "Turn the microphone on")
        wait(for: [expectation(for: paused, evaluatedWith: button)], timeout: 5)
        keep("23-conversation-paused")

        showTheList()
        XCTAssertTrue(on.waitForExistence(timeout: 15), "the activity is still up, and paused")
        XCTAssertTrue(says("paused").exists)
    }
}

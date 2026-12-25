import XCTest

/// The checks every Kaizōsha app starts with: the opening, Start and the kit's turning rules. Then
/// mind.'s own: Home and what it keeps, the conversation above it, the pages of Preferences, and the
/// mark the Pilot knows the app by.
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
        app.launchEnvironment["MIND_SOUNDS"] = "0"
        app.launchEnvironment["MIND_PROVIDER"] = "compatible"
        app.launchEnvironment["MIND_BASE"] = "nowhere"
        // Nothing is read from the simulator and nothing is left on it: Home begins empty each time, and
        // arranged as on a new install, and the choices are a new install's too.
        app.launchEnvironment["MIND_LIBRARY"] = "none"
        app.launchEnvironment["MIND_CHOICES"] = "none"
        // Setup is passed over, as it is once there is a model: what is behind it is what most of these
        // check. The checks of Setup itself let it come up.
        app.launchEnvironment["MIND_SETUP"] = "0"
        // So is the opening, which would be waited for each time. The checks of what it leads to play it.
        app.launchEnvironment["MIND_OPENING"] = "0"
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// How long the first screen is given to come up. A simulator on a busy Mac takes its time over the opening.
    private static let patience: TimeInterval = 30

    /// Starts the app as on a new install, with Start, or as on every day after, with Home.
    private func launch(start: Bool, _ more: [String: String] = [:]) {
        app.launchEnvironment["MIND_START"] = start ? "1" : "0"
        for (name, value) in more {
            app.launchEnvironment[name] = value
        }
        app.launch()
    }

    private func openHome(_ more: [String: String] = [:]) {
        launch(start: false, more)
        XCTAssertTrue(element("home.speak").comes(within: Self.patience))
    }

    private var conversations: XCUIElementQuery {
        app.buttons.matching(identifier: "home.conversation")
    }

    /// A conversation on Home whose title has these words in it.
    private func conversation(_ words: String) -> XCUIElement {
        conversations.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    private func said(_ words: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
    }

    /// Chooses from a menu that is open.
    private func choose(_ title: String) {
        let item = app.buttons[title].firstMatch
        XCTAssertTrue(item.comes(), "\(title) is in the menu")
        item.tap()
    }

    /// Lets Setup come up as it does for a person: while something is missing, and once whatever is ready.
    /// The choices of these runs are their own, so each begins as a new install does, with Setup unseen.
    private static let withSetup = ["MIND_SETUP": ""]

    /// The opening is played, as it is for a person.
    private static let withOpening = ["MIND_OPENING": "1"]

    /// A model the app takes for ready: a server with an address and a name. Nothing is asked of it by
    /// the checks that use it, and nothing answers there if something were.
    private static let aModel = ["MIND_BASE": "http://127.0.0.1:9/v1", "MIND_MODEL": "none"]

    /// Writes over what a field holds.
    private func write(_ words: String, in field: XCUIElement) {
        field.tap()
        // An empty field gives its prompt for its value: deleting that many letters from nothing does nothing.
        let held = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: held.count) + words)
    }

    // MARK: The kit's rules

    func testOpeningShowsTheMarkAboveStart() {
        launch(start: true, Self.withOpening)
        let mark = element("launch.kaizosha"), primary = element("start.primary")
        XCTAssertTrue(primary.comes(within: Self.patience))
        XCTAssertTrue(mark.comes())
        XCTAssertTrue(element("start.secondary").isHittable)
        XCTAssertTrue(element("start.privacy").isHittable)
        if !isPad { XCTAssertLessThan(mark.frame.maxY, primary.frame.minY) }
    }

    func testHowToUseOpensFromStartAndCloses() {
        launch(start: true)
        XCTAssertTrue(element("start.secondary").comes(within: Self.patience))
        element("start.secondary").tap()
        XCTAssertTrue(element("help.close").comes())
        XCTAssertTrue(element("start.primary").goes(), "Start is hidden from VoiceOver while covered.")
        element("help.close").tap()
        XCTAssertTrue(element("start.primary").comes())
    }

    /// Every device turns. From iOS 27 Start stays beneath the mark on its side, never beside it, and it
    /// is still there after How to Use opens and closes.
    func testTurningFollowsTheKit() throws {
        guard #available(iOS 27, *) else {
            throw XCTSkip("Before iOS 27 an iPhone keeps Start upright.")
        }
        launch(start: true)
        let mark = element("launch.kaizosha"), primary = element("start.primary")
        XCTAssertTrue(primary.comes(within: Self.patience))
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let window = app.windows.firstMatch
        func isBeneath() -> Bool {
            window.frame.width > window.frame.height && mark.frame.midY < primary.frame.minY && primary.isHittable
        }
        XCTAssertTrue(holds(within: 10, isBeneath))
        element("start.secondary").tap()
        XCTAssertTrue(element("help.close").comes())
        element("help.close").tap()
        XCTAssertTrue(holds(within: 10, isBeneath))
    }

    // MARK: From Start to Home

    /// The first time, Start leads on to Setup. With no model it says what is missing and has nothing
    /// that leads on. Closed, it leaves Home, and Start does not come back.
    func testStartLeadsOnToSetup() {
        launch(start: true, Self.withSetup)
        XCTAssertTrue(element("start.primary").comes(within: Self.patience))
        element("start.primary").tap()
        XCTAssertTrue(element("setup.close").comes(within: 10))
        for name in ["setup.provider", "setup.serverAddress", "setup.serverModel", "setup.microphone", "setup.pilot"] {
            XCTAssertTrue(element(name).exists, name)
        }
        XCTAssertEqual(element("setup.microphone").value as? String, "Off for This Run")
        XCTAssertFalse(element("setup.continue").exists, "Nothing leads on while there is no model.")
        XCTAssertFalse(element("session.close").exists)
        XCTAssertTrue(element("start.primary").goes())
        element("setup.close").tap()
        XCTAssertTrue(element("home.speak").comes())
        XCTAssertTrue(element("home.idea.0").exists)
        XCTAssertFalse(element("start.primary").exists, "Start does not come back.")
    }

    /// With a model, Setup leads on to the conversation the person was on the way to. After that it is
    /// not in the way again.
    func testSetupLeadsOnToTheConversation() {
        launch(start: true, Self.aModel.merging(Self.withSetup) { $1 })
        let marked = app.windows.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mind.key."))
        XCTAssertTrue(element("start.primary").comes(within: Self.patience))
        element("start.primary").tap()
        XCTAssertTrue(element("setup.continue").comes(within: 10), "The first time it comes whatever is ready.")
        XCTAssertEqual(marked.count, 1, "The Pilot's mark is readable under Setup.")
        element("setup.continue").tap()
        XCTAssertTrue(element("session.close").comes(within: 10))
        XCTAssertTrue(element("session.idea.0").exists)
        XCTAssertTrue(element("setup.close").goes())
        element("session.close").tap()
        XCTAssertTrue(element("home.speak").comes())
        element("home.speak").tap()
        XCTAssertTrue(element("session.close").comes(), "With a model, Speak goes straight on.")
        XCTAssertFalse(element("setup.close").exists)
    }

    /// Whoever passed Start before there was a Setup is shown it once all the same, with everything
    /// ready. Closed without going on, it leaves Home, and is not in the way again.
    func testSetupComesOnceByItself() {
        openHome(Self.aModel.merging(Self.withSetup) { $1 })
        element("home.speak").tap()
        XCTAssertTrue(element("setup.continue").comes(within: 10))
        XCTAssertFalse(element("session.close").exists)
        element("setup.close").tap()
        XCTAssertTrue(element("home.speak").comes())
        XCTAssertFalse(element("session.close").comes(within: 1), "Closed, Setup leads nowhere.")
        element("home.speak").tap()
        XCTAssertTrue(element("session.close").comes(within: 10))
        XCTAssertTrue(element("setup.close").goes())
    }

    /// Speak waits while there is no model: Setup comes up in place of the conversation. What the model
    /// takes is typed there, the button that leads on appears, and it leads to the conversation.
    func testSpeakWaitsForAModel() {
        openHome(Self.withSetup)
        element("home.speak").tap()
        XCTAssertTrue(element("setup.serverAddress").comes())
        XCTAssertFalse(element("setup.continue").exists)
        XCTAssertFalse(element("session.close").exists)
        write("http://127.0.0.1:9/v1", in: element("setup.serverAddress"))
        XCTAssertFalse(element("setup.continue").exists, "An address is not yet a model.")
        write("none", in: element("setup.serverModel"))
        XCTAssertTrue(element("setup.continue").comes())
        element("setup.continue").tap()
        XCTAssertTrue(element("session.close").comes(within: 10))
        XCTAssertTrue(element("session.field").exists)
        XCTAssertTrue(element("setup.close").goes())
    }

    /// What is typed waits too. Setup comes up above the conversation; closed, it leaves what was typed
    /// where it was, and gone on from, it asks it.
    func testWhatIsTypedWaitsForAModel() {
        openHome(Self.withSetup)
        element("home.new").tap()
        let field = element("session.field")
        XCTAssertTrue(field.comes())
        field.tap()
        field.typeText("Which planet is largest?")
        element("session.action").tap()
        XCTAssertTrue(element("setup.close").comes())
        element("setup.close").tap()
        XCTAssertTrue(element("session.close").comes())
        XCTAssertFalse(said("“Which planet is largest?”").comes(within: 1), "Nothing was asked.")
        XCTAssertEqual(field.value as? String, "Which planet is largest?")

        element("session.action").tap()
        XCTAssertTrue(element("setup.serverAddress").comes())
        write("http://127.0.0.1:9/v1", in: element("setup.serverAddress"))
        write("none", in: element("setup.serverModel"))
        XCTAssertTrue(element("setup.continue").comes())
        element("setup.continue").tap()
        XCTAssertTrue(said("“Which planet is largest?”").comes(within: 10), "Gone on from, Setup asks what was typed.")
        XCTAssertTrue(element("setup.close").goes())
    }

    /// Setup passed over, Start's wide action leads on to a conversation, Preferences opens above that, and
    /// Home is behind them. The Pilot knows this run of the app by a mark on its window, and has to find it
    /// whatever stands on the screen.
    func testStartLeadsOnToHomeAndTheMarkStaysReadable() {
        launch(start: true)
        let marked = app.windows.matching(NSPredicate(format: "identifier BEGINSWITH %@", "mind.key."))
        XCTAssertTrue(element("start.primary").comes(within: Self.patience))
        XCTAssertEqual(marked.count, 1, "on Start")
        element("start.primary").tap()
        XCTAssertTrue(element("session.more").comes(within: 10))
        XCTAssertTrue(element("session.idea.0").exists)
        XCTAssertTrue(element("start.primary").goes())
        XCTAssertEqual(marked.count, 1, "under the conversation, with Home behind it")
        element("session.more").tap()
        choose("Preferences")
        XCTAssertTrue(element("preferences.close").comes())
        XCTAssertEqual(marked.count, 1, "under Preferences")
        element("preferences.close").tap()
        XCTAssertTrue(element("session.close").comes())
        element("session.close").tap()
        XCTAssertTrue(element("home.speak").comes())
        XCTAssertTrue(element("home.idea.0").exists)
        XCTAssertFalse(element("start.primary").exists, "Start does not come back.")
        XCTAssertEqual(marked.count, 1, "on Home")
    }

    /// From then on the opening gives way to Home, which is empty until something is asked.
    func testTheOpeningGivesWayToHome() {
        openHome(Self.withOpening)
        XCTAssertFalse(element("start.primary").exists)
        for name in ["home.new", "home.preferences", "home.arrange", "home.wordmark", "home.idea.0", "home.status", "home.footnote"] {
            XCTAssertTrue(element(name).exists, name)
        }
        XCTAssertEqual(element("home.speak").label, "Speak")
        XCTAssertEqual(conversations.count, 0)
    }

    /// What is new is shown once after an update, above Home, and leads on.
    func testWhatIsNewLeadsOnToHome() {
        launch(start: false, ["MIND_NEWS": "1"])
        XCTAssertTrue(element("version.continue").comes(within: Self.patience))
        element("version.continue").tap()
        XCTAssertTrue(element("home.speak").comes())
    }

    // MARK: Home

    /// Speak opens a conversation above Home. Closed, it leaves Home where it was, for VoiceOver too, which
    /// had it where it stands beneath the conversation. One of the things to try is then asked in a
    /// conversation of its own.
    func testSpeakAndAnIdeaOpenAConversation() {
        openHome()
        let idea = element("home.idea.0")
        let place = idea.frame
        element("home.speak").tap()
        XCTAssertTrue(element("session.close").comes())
        XCTAssertTrue(element("session.field").exists)
        XCTAssertTrue(element("session.action").exists)
        XCTAssertTrue(element("session.idea.0").exists)
        XCTAssertTrue(element("home.new").goes(), "Home is hidden from VoiceOver while covered.")
        element("session.close").tap()
        XCTAssertTrue(idea.comes())
        XCTAssertEqual(idea.frame.midY, place.midY, accuracy: 1)
        XCTAssertEqual(idea.frame.width, place.width, accuracy: 1)
        let words = idea.label
        idea.tap()
        XCTAssertTrue(element("session.close").comes())
        XCTAssertTrue(said("not a web address").comes(within: 10))
        element("session.close").tap()
        XCTAssertTrue(conversation(String(words.prefix(12))).comes())
    }

    /// What is typed is asked, and when it cannot be, the conversation says why in its own words. Home
    /// keeps it, and it is taken up again from there.
    func testWhatIsTypedIsAskedAndKept() {
        openHome()
        element("home.new").tap()
        let field = element("session.field")
        XCTAssertTrue(field.comes())
        field.tap()
        field.typeText("Which planet is largest?")
        element("session.action").tap()
        XCTAssertTrue(said("Which planet is largest?").comes())
        XCTAssertTrue(said("not a web address").comes(within: 10))
        // A new conversation clears the screen, and the old one is on Home.
        element("session.new").tap()
        XCTAssertTrue(element("session.idea.0").comes())
        element("session.close").tap()
        let kept = conversation("Which planet is largest?")
        XCTAssertTrue(kept.comes())
        XCTAssertEqual(conversations.count, 1)
        XCTAssertTrue(element("home.idea.0").goes())
        // Taken up again, it shows what was said.
        kept.tap()
        XCTAssertTrue(said("not a web address").comes())
        XCTAssertTrue(element("session.idea.0").goes())
    }

    /// Conversations that were made up stand under their days, and search finds what was said in one.
    func testSearchFindsWhatWasSaid() {
        openHome(["MIND_LIBRARY": "sample"])
        XCTAssertTrue(conversation("Set a timer").comes())
        XCTAssertGreaterThan(conversations.count, 3)
        XCTAssertTrue(said("Pinned").exists)
        app.buttons["Search"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.comes())
        // A word from an answer, and not from the title.
        field.typeText("kissa")
        XCTAssertTrue(said("Found").comes())
        XCTAssertTrue(holds { conversations.count == 1 })
        XCTAssertTrue(conversation("Find coffee").exists)
        field.typeText(" zebra")
        XCTAssertTrue(conversation("Find coffee").goes(within: 8))
        XCTAssertEqual(conversations.count, 0)
    }

    /// Renamed from the conversation's own menu, pinned and deleted from Home.
    func testAConversationIsRenamedPinnedAndDeleted() {
        openHome(["MIND_LIBRARY": "sample"])
        let timer = conversation("Set a timer")
        XCTAssertTrue(timer.comes())
        timer.tap()
        XCTAssertTrue(element("session.more").comes())
        element("session.more").tap()
        choose("Rename")
        let name = element("session.rename.field")
        XCTAssertTrue(name.comes())
        name.tap()
        name.typeText(" twice")
        element("session.rename.save").tap()
        XCTAssertTrue(element("session.close").comes())
        element("session.close").tap()
        let renamed = conversation("twice")
        XCTAssertTrue(renamed.comes())

        // Pinned, it stands with the one that was pinned already.
        XCTAssertTrue(app.staticTexts["Pinned, 1"].exists)
        renamed.press(forDuration: 0.8)
        choose("Pin")
        XCTAssertTrue(app.staticTexts["Pinned, 2"].comes())

        // Deleting asks first, and Cancel keeps it.
        let before = conversations.count
        conversation("twice").press(forDuration: 0.8)
        choose("Delete")
        XCTAssertTrue(element("home.delete.confirm").comes())
        element("home.delete.confirm.cancel").tap()
        XCTAssertTrue(element("home.speak").comes())
        XCTAssertEqual(conversations.count, before)
        conversation("twice").press(forDuration: 0.8)
        choose("Delete")
        XCTAssertTrue(element("home.delete.confirm").comes())
        element("home.delete.confirm").tap()
        XCTAssertTrue(conversation("twice").goes(within: 8))
        XCTAssertTrue(app.staticTexts["Pinned, 1"].comes())
    }

    /// Home is put in a list and under one heading by title, and back. A card's frame, which is what
    /// VoiceOver draws around it, follows each time.
    func testHomeIsArranged() {
        openHome(["MIND_LIBRARY": "sample"])
        let timer = conversation("Set a timer")
        XCTAssertTrue(timer.comes())
        func arrange(_ choice: String) {
            element("home.arrange").tap()
            choose(choice)
            XCTAssertTrue(app.buttons["Oldest First"].firstMatch.goes(within: 8), "the menu closes")
        }
        func heading(_ words: String) -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
        }
        XCTAssertTrue(heading("Today").exists)
        let narrow = timer.frame
        arrange("List")
        XCTAssertTrue(holds { timer.frame.width > narrow.width * 1.4 && timer.frame.height < narrow.height })
        arrange("Title")
        XCTAssertTrue(heading("Conversations").comes())
        XCTAssertTrue(heading("Today").goes())
        arrange("Newest First")
        XCTAssertTrue(heading("Today").comes())
        arrange("Cards")
        XCTAssertTrue(holds { abs(timer.frame.width - narrow.width) <= 1 && abs(timer.frame.height - narrow.height) <= 1 })
    }

    /// The quick actions under the app's icon. The system starts the app for one with nothing given to
    /// it, so this is the app as a person has it. It asks nothing, and New Conversation opens no microphone.
    func testTheIconsQuickActionBeginsAConversation() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.terminate()
        XCUIDevice.shared.press(.home)
        let icon = springboard.icons["mind."].firstMatch
        var pages = 0
        while !(icon.exists && icon.isHittable), pages < 4 {
            springboard.swipeLeft()
            pages += 1
        }
        guard icon.exists, icon.isHittable else {
            throw XCTSkip("The app's icon is not on a page of the Home Screen that was reached.")
        }
        icon.press(forDuration: 1.2)
        let action = springboard.buttons["New Conversation"].firstMatch
        XCTAssertTrue(action.comes(), "New Conversation is under the icon")
        XCTAssertTrue(springboard.buttons["Speak"].firstMatch.exists, "Speak is under the icon")
        action.tap()
        XCTAssertTrue(element("session.field").comes(within: Self.patience))
        XCTAssertFalse(element("start.primary").exists, "It goes straight to the conversation.")
        // The system opened the app, so nothing here waited for the sheet to finish rising, and a tap that
        // comes while it rises lands where the button is not yet. A finger would find it there and tap again.
        element("session.close").tap()
        if !element("home.speak").comes(within: 3), element("session.close").exists {
            element("session.close").tap()
        }
        XCTAssertTrue(element("home.speak").comes())
        app.terminate()
    }

    // MARK: Preferences

    func testPreferencesOpensItsPagesAndCloses() {
        openHome()
        element("home.preferences").tap()
        XCTAssertTrue(element("preferences.close").comes())
        XCTAssertTrue(element("preferences.status").exists)
        let pages = [
            ("preferences.model", "model.provider"),
            ("preferences.voice", "voice.keepsListening"),
            ("preferences.care", "care.confirms"),
            ("preferences.conversations", "conversations.keeps"),
            ("preferences.setup", "setup.provider"),
            ("preferences.pilot", "pilot.status"),
        ]
        for (row, control) in pages {
            element(row).tap()
            XCTAssertTrue(element(control).comes(), "\(row) opens its page")
            app.navigationBars.buttons.firstMatch.tap()
            XCTAssertTrue(element("preferences.close").comes(), "back from \(row)")
        }
        element("preferences.close").tap()
        XCTAssertTrue(element("home.speak").comes())
    }

    /// Every kept conversation is deleted from its page in Preferences, after a question.
    func testAllConversationsAreDeletedFromPreferences() {
        openHome(["MIND_LIBRARY": "sample"])
        XCTAssertTrue(conversation("Set a timer").comes())
        element("home.preferences").tap()
        XCTAssertTrue(element("preferences.conversations").comes())
        element("preferences.conversations").tap()
        XCTAssertTrue(element("conversations.deleteAll").comes())
        element("conversations.deleteAll").tap()
        XCTAssertTrue(element("conversations.deleteAll.confirm").comes())
        element("conversations.deleteAll.confirm").tap()
        XCTAssertTrue(element("conversations.keeps").comes())
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(element("preferences.close").comes())
        element("preferences.close").tap()
        XCTAssertTrue(element("home.idea.0").comes())
        XCTAssertEqual(conversations.count, 0)
    }

    // MARK: Asking first

    /// Starts the app with a step to ask about. Nothing stands behind the question.
    private func askAboutAStep() {
        launch(start: false, ["MIND_ASKS": "Tap “Delete Contact”|Contacts"])
        XCTAssertTrue(element("approval.allow").comes(within: Self.patience))
    }

    /// A step that cannot be taken back is put to the person, and No is one tap.
    func testARiskyStepIsAskedAboutAndCanBeRefused() {
        askAboutAStep()
        XCTAssertTrue(element("approval.action").label.contains("Delete Contact"))
        XCTAssertTrue(element("approval.action").label.contains("Contacts"))
        XCTAssertTrue(element("approval.refuse").isHittable)
        element("approval.refuse").tap()
        XCTAssertTrue(said("Not allowed: Tap “Delete Contact”.").comes())
        XCTAssertTrue(element("approval.allow").goes())
    }

    /// Allowing takes a tap on Allow, and nothing else.
    func testARiskyStepIsAllowedByHand() {
        askAboutAStep()
        element("approval.allow").tap()
        XCTAssertTrue(said("Allowed: Tap “Delete Contact”.").comes())
    }

    /// Closing the question any other way is a refusal: pulling the sheet down must never allow.
    func testClosingTheQuestionRefuses() {
        askAboutAStep()
        let top = app.navigationBars["Allow This?"].firstMatch
        XCTAssertTrue(top.comes())
        // A Mac with other work to do can cut a pull short. The sheet then comes back up with the question
        // still open, and is pulled again, as a person would.
        for _ in 1...3 where top.exists {
            let from = top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
            from.press(forDuration: 0.05, thenDragTo: low, withVelocity: .fast, thenHoldForDuration: 0)
            _ = top.goes(within: 3)
        }
        XCTAssertTrue(said("Not allowed: Tap “Delete Contact”.").comes(within: 8))
        XCTAssertFalse(said("Allowed: Tap").exists)
    }
}

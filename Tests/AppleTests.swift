import Foundation
import Testing
@testable import mind

/// The model on the phone is small, so what it is asked is cut to its size and what it answers is held to
/// what makes sense. None of this needs the model: these are the parts around it.
@Suite struct AppleTests {
    private static let settings = """
    Screen: Settings (com.apple.Preferences), 420 by 912 pixels.
    1 text "Settings" (210,80)
    2 search-field "Search" (210,130) 380x36
    3 switch "Airplane Mode" =0 (350,210) 51x31
    4 button "Wi-Fi" =Home (210,260) 380x44
    5 button "Bluetooth" =On (210,310) 380x44
    """

    private static let moment = "\n\n(It is Wednesday, 23 December 2026 at 20:00. This is an iPhone, running iOS 27.3.1.)"

    private static func view(_ text: String) -> ScreenView {
        ScreenView(text: text, image: nil)
    }

    private static func done(_ text: String, failed: Bool = false) -> ToolOutcome {
        ToolOutcome(id: UUID().uuidString, name: "tap", text: text, failed: failed)
    }

    private static func brief(_ turns: [Turn], room: Int = 8192) -> AppleBrief {
        AppleBrief.make(from: EngineRequest(system: "", tools: [], turns: turns), room: room)
    }

    @Test func theScreenIsCutDownToWhatASmallModelNeeds() {
        let screen = AppleBrief.Screen(Self.settings, limit: 50)
        #expect(screen.text.hasPrefix("Screen now: Settings."))
        #expect(!screen.text.contains("com.apple.Preferences"))
        #expect(!screen.text.contains("pixels"))
        #expect(!screen.text.contains("(350,210)"))
        #expect(!screen.text.contains("51x31"))
        #expect(screen.text.contains("3 switch \"Airplane Mode\" =0"))
        #expect(screen.items == 5)
        #expect(screen.values["switch \"Airplane Mode\""] == "0")
        #expect(screen.values["button \"Wi-Fi\""] == "Home")
        #expect(!screen.hasKeys)
        #expect(!screen.takesTyping)
    }

    @Test func aLongScreenSaysHowMuchOfItIsLeftOut() {
        let screen = AppleBrief.Screen(Self.settings, limit: 3)
        #expect(screen.items == 3)
        #expect(screen.lines.count == 3)
        #expect(screen.text.contains("(2 more items follow further down."))
        #expect(!screen.text.contains("Bluetooth"))
    }

    @Test func onlyTheMovesThatMakeSenseOnTheScreenAreOffered() {
        let blind = Self.brief([.person("Open Settings" + Self.moment, screen: Self.view("Screen: mind, which is this app. Nothing in it is to be worked."))])
        #expect(blind.moves == [.openApp, .openURL, .answer])
        #expect(blind.items == 0)

        let list = Self.brief([.person("Turn on airplane mode" + Self.moment, screen: Self.view(Self.settings))])
        #expect(list.moves == [.tap, .scroll, .wait, .openApp, .openURL, .answer])

        let typing = Self.brief([.person("Search for cats" + Self.moment, screen: Self.view("""
        Screen: Safari (com.apple.mobilesafari), 420 by 912 pixels, keyboard up with a return key that says go.
        1 text-field "Address" (210,60) 300x36 focused
        """))])
        #expect(typing.moves.contains(.type))
        #expect(typing.moves.contains(.press))
        #expect(!typing.moves.contains(.tapMany))

        let keys = Self.brief([.person("What is 7 times 6" + Self.moment, screen: Self.view("""
        Screen: Calculator (com.apple.calculator), 420 by 912 pixels.
        1 text "0" (300,300)
        2 key "7" (60,500) 80x80
        3 key "multiply" (340,500) 80x80
        """))])
        #expect(keys.moves.contains(.tapMany))
        #expect(!keys.moves.contains(.type))
    }

    @Test func theWorkInHandBeginsAtTheLastThingAsked() {
        let brief = Self.brief([
            .person("Open Settings" + Self.moment, screen: nil),
            .model(text: "", calls: [ToolCall(id: "a", name: "open_app", input: ["name": "Settings"])], provider: nil),
            .outcomes([Self.done("Opened Settings.")], screen: Self.view(Self.settings), said: nil),
            .model(text: "Settings is open.", calls: [], provider: nil),
            .person("Turn on airplane mode" + Self.moment, screen: Self.view(Self.settings)),
        ])
        #expect(brief.prompt.contains("Earlier: They asked: Open Settings You answered: Settings is open."))
        #expect(brief.prompt.contains("Task: Turn on airplane mode"))
        #expect(brief.prompt.contains("Steps already done: none."))
        #expect(!brief.prompt.contains("1. Opened Settings."))
        #expect(brief.task == "Turn on airplane mode")
        #expect(brief.steps.isEmpty)
    }

    /// "Open Settings and …": mind. has opened the app before the model is asked, and says so after the words.
    @Test func anAppOpenedBeforeTheAskingIsAStepDone() {
        let words = "Open Settings and turn on airplane mode" + Self.moment
        let brief = Self.brief([.person(words + "\n\n" + Prompt.opened("Settings"), screen: Self.view(Self.settings))])
        #expect(brief.prompt.contains("Task: " + words + "\nSteps already done:\n1. Opened Settings.\n"))
        #expect(!brief.prompt.contains("mind has opened"))
        #expect(brief.task == "Open Settings and turn on airplane mode")
        #expect(brief.steps == ["Opened Settings."])
        // There is more to do than to open it.
        #expect(brief.finished == nil)

        #expect(Prompt.opened(in: words) == nil)
        #expect(Prompt.opened(in: "one\n\ntwo" + Self.moment + "\n\n" + Prompt.opened("Voice Memos"))?.app == "Voice Memos")
    }

    @Test func whatWasDoneAndWhatWasAddedAreSaid() {
        let brief = Self.brief([
            .person("Open Settings" + Self.moment, screen: nil),
            .outcomes([Self.done("Opened Settings.")], screen: Self.view(Self.settings), said: "and turn on airplane mode"),
            .outcomes([Self.done("There is no item 9.", failed: true)], screen: Self.view(Self.settings), said: nil),
        ])
        #expect(brief.prompt.contains("The person added: and turn on airplane mode"))
        #expect(brief.prompt.contains("Steps already done:\n1. Opened Settings.\n2. Did not work: There is no item 9."))
        #expect(brief.task == "Open Settings and turn on airplane mode")
        // The same screen twice running: the last step did nothing.
        #expect(brief.prompt.contains("Your last step changed nothing on the screen."))
    }

    @Test func aSwitchThatChangedIsPointedOut() {
        let after = Self.settings.replacingOccurrences(of: "\"Airplane Mode\" =0", with: "\"Airplane Mode\" =1")
        let brief = Self.brief([
            .person("Turn on airplane mode" + Self.moment, screen: Self.view(Self.settings)),
            .outcomes([Self.done("Tapped switch \"Airplane Mode\".")], screen: Self.view(after), said: nil),
        ])
        #expect(brief.prompt.contains("Your last step changed this: switch \"Airplane Mode\" was =0 and is now =1."))
        #expect(brief.change?.name == "Airplane Mode")
        #expect(brief.change?.now == "1")
        // One thing was to be switched, and it has been. The model is not asked at all.
        #expect(brief.finished == "Airplane Mode is on now.")
    }

    @Test func aSwitchThatWentTheWrongWayIsNotCalledFinished() {
        let before = Self.settings.replacingOccurrences(of: "\"Airplane Mode\" =0", with: "\"Airplane Mode\" =1")
        let brief = Self.brief([
            .person("Turn on airplane mode" + Self.moment, screen: Self.view(before)),
            .outcomes([Self.done("Tapped switch \"Airplane Mode\".")], screen: Self.view(Self.settings), said: nil),
        ])
        #expect(brief.finished == nil)
    }

    @Test func anAppThatIsAlreadyInFrontIsNotOpenedAgain() {
        let clock = "Screen: Clock (com.apple.mobiletimer), 420 by 912 pixels.\n1 button \"Edit\" (376,108)\n2 tab \"World Clock\" (88,1040)"
        #expect(Self.brief([.person("Open the clock" + Self.moment, screen: Self.view(clock))]).finished == "Clock is already open.")
        #expect(Self.brief([.person("Open the Clock app." + Self.moment, screen: Self.view(clock))]).finished == "Clock is already open.")
        // Another app is asked for, or more than opening: the model is asked.
        #expect(Self.brief([.person("Open Notes" + Self.moment, screen: Self.view(clock))]).finished == nil)
        #expect(Self.brief([.person("Open the clock and add an alarm" + Self.moment, screen: Self.view(clock))]).finished == nil)
    }

    @Test func theClockAnswersWhatNeedsNoScreen() {
        let then = Date(timeIntervalSince1970: 1_798_000_000)
        #expect(AppleBrief.clock("What time is it?", now: then) == "It is \(then.formatted(date: .omitted, time: .shortened)).")
        #expect(AppleBrief.clock("what's the time now", now: then) != nil)
        #expect(AppleBrief.clock("What’s the time?", now: then) != nil)
        #expect(AppleBrief.clock("What day is it today?", now: then) == "Today is \(then.formatted(date: .complete, time: .omitted)).")
        #expect(AppleBrief.clock("what is today's date", now: then) != nil)
        // Anything more than the bare question is the phone's to answer.
        #expect(AppleBrief.clock("What time is my alarm set for?", now: then) == nil)
        #expect(AppleBrief.clock("What time is it in Tokyo?", now: then) == nil)
        #expect(AppleBrief.clock("What day is my flight?", now: then) == nil)
        // Asked of a whole brief, it is answered with no model.
        #expect(Self.brief([.person("What time is it?" + Self.moment, screen: Self.view(Self.settings))]).finished?.hasPrefix("It is ") == true)
    }

    @Test func openingAnAppIsFinishedOnceItIsOpen() {
        func after(_ task: String, _ step: String) -> AppleBrief {
            Self.brief([
                .person(task + Self.moment, screen: nil),
                .outcomes([Self.done(step)], screen: Self.view("Screen: Notes (com.apple.mobilenotes), 420 by 912 pixels.\n1 button \"New Note\" (380,860) 44x44"), said: nil),
            ])
        }
        #expect(after("Open Notes", "Opened Notes.").finished == "Notes is open.")
        #expect(after("Please open the Notes app.", "Opened Notes.").finished == "Notes is open.")
        #expect(after("Open Notes and write hello", "Opened Notes.").finished == nil)
        #expect(after("Open Settings", "Opened Notes.").finished == nil)
        #expect(after("Open Notes", "Tapped button \"Notes\".").finished == nil)
    }

    @Test func aSwitchIsNotTappedTwiceOrUnasked() throws {
        let on = Self.settings.replacingOccurrences(of: "\"Airplane Mode\" =0", with: "\"Airplane Mode\" =1")
        let tapSwitch = try JSON(parsing: #"{"next":{"tool":"tap","element":3}}"#)
        let tapButton = try JSON(parsing: #"{"next":{"tool":"tap","element":4}}"#)

        // Already the way the task wants it.
        let already = Self.brief([.person("Turn on airplane mode" + Self.moment, screen: Self.view(on))])
        #expect(already.objection(to: tapSwitch) == "\"Airplane Mode\" is already on")
        #expect(already.objection(to: tapButton) == nil)

        // The other way about, it is to be tapped.
        let off = Self.brief([.person("Turn off airplane mode" + Self.moment, screen: Self.view(on))])
        #expect(off.objection(to: tapSwitch) == nil)

        // Never asked to switch anything.
        let unasked = Self.brief([.person("Show me the Wi-Fi page" + Self.moment, screen: Self.view(Self.settings))])
        #expect(unasked.objection(to: tapSwitch)?.contains("did not ask for anything to be switched") == true)

        // Tapped once for this task already.
        let again = Self.brief([
            .person("Turn on airplane mode" + Self.moment, screen: Self.view(Self.settings)),
            .outcomes([Self.done("Tapped switch \"Airplane Mode\".")], screen: Self.view(Self.settings), said: nil),
        ])
        #expect(again.objection(to: tapSwitch)?.contains("already tapped") == true)

        // Unless the task itself asks for it twice.
        let twice = Self.brief([
            .person("Turn airplane mode on and then off again" + Self.moment, screen: Self.view(Self.settings)),
            .outcomes([Self.done("Tapped switch \"Airplane Mode\".")], screen: Self.view(on), said: nil),
        ])
        #expect(twice.objection(to: tapSwitch) == nil)
    }

    @Test func aTapOnTheLineThatHoldsTheAnswerIsTakenAsTheAnswer() throws {
        let about = """
        Screen: Settings (com.apple.Preferences), 420 by 912 pixels.
        1 button "General" (60,80) 80x44
        2 cell "Name, My iPhone" (210,200) 380x44
        3 cell "iOS Version, 27.3.1" (210,250) 380x44
        4 switch "Airplane Mode" =0 (350,300) 51x31
        5 button "Wi-Fi" =Home (210,350) 380x44
        6 cell "Storage, 1 update" (210,400) 380x44
        7 key "7" (60,500) 80x80
        """
        func tap(_ number: Int) throws -> JSON {
            try JSON(parsing: #"{"next":{"tool":"tap","element":\#(number)}}"#)
        }
        let version = Self.brief([.person("Open Settings and tell me the iOS version" + Self.moment, screen: Self.view(about))])
        #expect(version.asks)
        // The line it reached for names what was asked about, and holds a figure.
        #expect(version.reading(in: try tap(3)) == "It says: iOS Version, 27.3.1.")
        // A way to the answer is not the answer: nothing on it to read.
        #expect(version.reading(in: try tap(1)) == nil)
        // A figure, but about something that was not asked.
        #expect(version.reading(in: try tap(6)) == nil)
        // Keys are for pressing.
        #expect(version.reading(in: try tap(7)) == nil)
        #expect(version.reading(in: try JSON(parsing: #"{"next":{"tool":"scroll","direction":"down"}}"#)) == nil)

        let wifi = Self.brief([.person("Which Wi-Fi am I on?" + Self.moment, screen: Self.view(about))])
        #expect(wifi.reading(in: try tap(5)) == "Wi-Fi is Home.")

        let airplane = Self.brief([.person("Is airplane mode on?" + Self.moment, screen: Self.view(about))])
        #expect(airplane.reading(in: try tap(4)) == "Airplane Mode is off.")

        // When something is to be done and not found out, a tap is a tap.
        let doing = Self.brief([.person("Turn on airplane mode" + Self.moment, screen: Self.view(about))])
        #expect(!doing.asks)
        #expect(doing.reading(in: try tap(4)) == nil)
        #expect(Self.brief([.person("What’s my battery at" + Self.moment, screen: Self.view(about))]).asks)
    }

    @Test func goingRoundInCirclesIsNoticed() throws {
        let screen = """
        Screen: Settings (com.apple.Preferences), 420 by 912 pixels.
        1 button "About" (210,200) 380x44
        2 cell "iOS Version, 27.2" (210,250) 380x44
        """
        let tapAbout = try JSON(parsing: #"{"next":{"tool":"tap","element":1}}"#)
        let once = Self.brief([
            .person("Find the iOS version" + Self.moment, screen: Self.view(screen)),
            .outcomes([Self.done("Tapped button \"About\".")], screen: Self.view(screen + "\n3 text \"x\" (1,1)"), said: nil),
        ])
        #expect(once.objection(to: tapAbout) == nil)
        #expect(once.circling == nil)

        let twice = Self.brief([
            .person("Find the iOS version" + Self.moment, screen: Self.view(screen)),
            .outcomes([Self.done("Tapped button \"About\".")], screen: Self.view(screen + "\n3 text \"x\" (1,1)"), said: nil),
            .outcomes([Self.done("Tapped cell \"iOS Version, 27.2\".")], screen: Self.view(screen), said: nil),
            .outcomes([Self.done("Tapped button \"About\".")], screen: Self.view(screen + "\n3 text \"x\" (1,1)"), said: nil),
        ])
        #expect(twice.objection(to: tapAbout)?.contains("tapped 2 times") == true)

        let stuck = Self.brief([
            .person("Find the bottom of the page" + Self.moment, screen: Self.view(screen)),
            .outcomes([Self.done("Scrolled down.")], screen: Self.view(screen), said: nil),
            .outcomes([Self.done("Scrolled down.")], screen: Self.view(screen), said: nil),
            .outcomes([Self.done("Scrolled down.")], screen: Self.view(screen), said: nil),
        ])
        #expect(stuck.circling?.contains("Scrolled down.") == true)
    }

    @Test func whatItChoseBecomesCallsTheAppUnderstands() throws {
        func reply(_ json: String) throws -> EngineReply {
            AppleBrief.reply(from: try JSON(parsing: json), turn: 7)
        }
        let tap = try reply(#"{"next":{"tool":"tap","element":4}}"#)
        #expect(tap.ending == .wantsTools)
        #expect(tap.calls.map(\.name) == ["tap"])
        #expect(tap.calls[0].input["element"]?.int == 4)
        #expect(tap.calls[0].id == "apple-7-0")

        let many = try reply(#"{"next":{"tool":"tap_many","elements":[2,3,9,12]}}"#)
        #expect(many.calls.map(\.name) == ["tap", "tap", "tap", "tap"])
        #expect(many.calls.compactMap { $0.input["element"]?.int } == [2, 3, 9, 12])
        #expect(Set(many.calls.map(\.id)).count == 4)

        let typed = try reply(#"{"next":{"tool":"type","text":"cats","enter":true}}"#)
        #expect(typed.calls[0].name == "type")
        #expect(typed.calls[0].input["text"]?.string == "cats")
        #expect(typed.calls[0].input["enter"]?.bool == true)

        #expect(try reply(#"{"next":{"tool":"open_app","name":"Settings"}}"#).calls[0].input["name"]?.string == "Settings")
        #expect(try reply(#"{"next":{"tool":"open_url","url":"https://example.com"}}"#).calls[0].name == "open_url")
        #expect(try reply(#"{"next":{"tool":"scroll","direction":"down"}}"#).calls[0].input["direction"]?.string == "down")
        #expect(try reply(#"{"next":{"tool":"press","key":"return"}}"#).calls[0].input["key"]?.string == "return")
        #expect(try reply(#"{"next":{"tool":"wait"}}"#).calls[0].name == "wait")

        let answer = try reply(#"{"next":{"tool":"answer","text":" It is on iOS 27.3.1. "}}"#)
        #expect(answer.ending == .finished)
        #expect(answer.calls.isEmpty)
        #expect(answer.text == "It is on iOS 27.3.1.")

        // Something that is no move at all ends the work with words, and never with a touch.
        let lost = try reply(#"{"next":{"tool":"erase_everything"}}"#)
        #expect(lost.ending == .finished)
        #expect(lost.calls.isEmpty)
        #expect(try reply(#"{"next":{"tool":"tap_many","elements":[]}}"#).calls.isEmpty)
    }

    @Test func theCallsItMakesAreOnesThePhoneCanCarryOut() throws {
        // What the model on the phone is allowed to choose has to be planned the same way a big model's calls are.
        let screen = Fixture.screen(app: "com.apple.Preferences", [
            Fixture.element("switch", "Airplane Mode", x: 350, y: 210, value: "0"),
            Fixture.element("button", "Wi-Fi", x: 210, y: 260),
        ])
        for json in [
            #"{"next":{"tool":"tap","element":2}}"#,
            #"{"next":{"tool":"type","text":"cats","enter":false}}"#,
            #"{"next":{"tool":"press","key":"delete"}}"#,
            #"{"next":{"tool":"scroll","direction":"up"}}"#,
            #"{"next":{"tool":"open_app","name":"Settings"}}"#,
            #"{"next":{"tool":"open_url","url":"https://example.com"}}"#,
            #"{"next":{"tool":"wait"}}"#,
        ] {
            let reply = AppleBrief.reply(from: try JSON(parsing: json), turn: 1)
            for call in reply.calls {
                let plan = try Planner.plan(call, on: screen, scale: 1)
                #expect(!plan.actions.isEmpty)
            }
        }
    }

    @Test func aRunCanBeGivenThePhoneItself() {
        let launch = Launch(environment: ["MIND_PROVIDER": "apple", "MIND_MAX_STEPS": "60", "MIND_KEEPS": "0"])
        #expect(launch.overrides["provider"] == "apple")
        #expect(launch.overrides["keepsListening"] == "0")
        let adding = Launch(environment: ["MIND_ADD": "1.5:and open About| 4 : stop |nonsense|:x"])
        #expect(adding.additions == [Launch.Addition(after: 1.5, words: "and open About"), Launch.Addition(after: 4, words: "stop")])
    }
}

extension AppleTests {
    @Test @MainActor func theModelOnThePhoneIsKeptOnAShorterLead() throws {
        let store = try #require(UserDefaults(suiteName: "apple-tests-" + UUID().uuidString))
        let apple = Preferences(store: store, overrides: ["provider": "apple", "maxSteps": "60"])
        #expect(apple.provider == .apple)
        #expect(apple.stepLimit == 20)
        let claude = Preferences(store: store, overrides: ["provider": "claude", "maxSteps": "60"])
        #expect(claude.stepLimit == 60)
    }
}

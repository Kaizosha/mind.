import Foundation
import Testing
@testable import mind

struct PlannerTests {
    static let screen = Fixture.screen([
        Fixture.element("nav-bar", "Messages", x: 200, y: 80, width: 400),
        Fixture.element("field", "Message", x: 180, y: 700, width: 300, focused: true),
        Fixture.element("button", "Send", x: 370, y: 700, width: 40, height: 40),
        Fixture.element("button", "Details", x: 360, y: 80, enabled: false),
        Fixture.element("text", "Delete this later", x: 200, y: 300, width: 300),
    ])

    static func plan(_ name: String, _ input: JSON, screen: PilotObservation? = PlannerTests.screen, scale: Double = 1) throws -> Plan {
        try Planner.plan(Fixture.call(name, input), on: screen, scale: scale)
    }

    @Test func tapsAnItemByItsNumber() throws {
        let plan = try Self.plan("tap", ["element": 2])
        #expect(plan.actions == [PilotAction.tap(180, 700).aiming])
        #expect(plan.done == #"Tapped field "Message"."#)
        #expect(plan.doing == "Tapping Message")
        #expect(plan.risk == nil)
        #expect(plan.touches)
    }

    static let keypad = Fixture.screen(app: "com.apple.calculator", [
        Fixture.element("button", "History", x: 42, y: 90),
        Fixture.element("text", "Last Expression", x: 361, y: 257, value: "34 × 16"),
        Fixture.element("item", "Edit field", x: 210, y: 319, value: "544"),
        Fixture.element("key", "All Clear", x: 161, y: 413),
        Fixture.element("key", "4", x: 62, y: 609),
        Fixture.element("key", "5", x: 161, y: 609),
        Fixture.element("key", "Add", x: 359, y: 707),
        Fixture.element("button", "Add", x: 359, y: 90),
        Fixture.element("image", "", x: 200, y: 500),
    ])

    @Test func aLabelCatchesANumberThatIsAnotherItems() throws {
        // The number and the label agree: nothing more is said.
        let agreed = try Self.plan("tap", ["element": 5, "label": "4"], screen: Self.keypad)
        #expect(agreed.actions == [PilotAction.tap(62, 609).aiming])
        #expect(agreed.done == #"Tapped key "4"."#)
        // The number is the display's and the label the key's: the key is what was meant.
        let slipped = try Self.plan("tap", ["element": 3, "label": "4"], screen: Self.keypad)
        #expect(slipped.actions == [PilotAction.tap(62, 609).aiming])
        #expect(slipped.done == #"Tapped key "4". That is item 5, which has the label given. Item 3, the number given, is item "Edit field"."#)
        #expect(slipped.aim == Plan.Aim(label: "4", type: "key"))
        // Quotes copied from the list, and another case, are the same label.
        #expect(try Self.plan("tap", ["element": 1, "label": "\"all clear\""], screen: Self.keypad).actions == [PilotAction.tap(161, 413).aiming])
        // By its label alone, when one item has it.
        #expect(try Self.plan("tap", ["label": "5"], screen: Self.keypad).actions == [PilotAction.tap(161, 609).aiming])
    }

    @Test func aRunOfLabelsIsThatManyTaps() throws {
        let call = Fixture.call("tap", ["labels": ["All Clear", "4", 5, "Add"]], id: "run")
        let parts = Planner.parts(of: call)
        #expect(parts.map(\.id) == ["run", "run", "run", "run"])
        // A digit written as a number is still a label here, and each press is planned like any other.
        let plans = parts.map { try? Planner.plan($0, on: Self.keypad, scale: 1) }
        #expect(plans[0]?.actions == [PilotAction.tap(161, 413).aiming])
        #expect(plans[1]?.actions == [PilotAction.tap(62, 609).aiming])
        #expect(plans[2]?.actions == [PilotAction.tap(161, 609).aiming])
        #expect(plans[1]?.pressesKey == true)
        // Two things are called Add, and a run does not guess between them.
        #expect(plans[3] == nil)
        // Anything else is itself.
        #expect(Planner.parts(of: Fixture.call("tap", ["element": 2])).count == 1)
        #expect(Planner.parts(of: Fixture.call("type", ["text": "x", "labels": ["a"]])).count == 1)
        #expect(Planner.parts(of: Fixture.call("tap", ["labels": []])).count == 1)
    }

    @Test func aSignIsTheKeyItStandsFor() throws {
        // No item is called AC or +, and one key is what each stands for.
        #expect(try Self.plan("tap", ["label": "AC"], screen: Self.keypad).actions == [PilotAction.tap(161, 413).aiming])
        #expect(try Self.plan("tap", ["label": "+"], screen: Self.keypad).actions == [PilotAction.tap(359, 707).aiming])
        // A sign nothing stands for is not guessed at.
        #expect(throws: ToolFailure.self) { try Self.plan("tap", ["label": "="], screen: Self.keypad) }
    }

    @Test func aLineCopiedFromTheListIsItsLabel() throws {
        #expect(try Self.plan("tap", ["element": 5, "label": "key \"4\" "], screen: Self.keypad).done == #"Tapped key "4"."#)
        #expect(try Self.plan("tap", ["element": 3, "label": "key \"5\""], screen: Self.keypad).actions == [PilotAction.tap(161, 609).aiming])
    }

    @Test func severalPressesAreToldOfTogether() {
        let joined = Operator.together([
            ToolOutcome(id: "a", name: "tap", text: "Tapped key \"4\".", failed: false),
            ToolOutcome(id: "a", name: "tap", text: "Nothing was tapped.", failed: true),
            ToolOutcome(id: "a", name: "tap", text: "Not done: an earlier step failed.", failed: true),
            ToolOutcome(id: "a", name: "tap", text: "Not done: an earlier step failed.", failed: true),
            ToolOutcome(id: "b", name: "type", text: "Typed \"x\".", failed: false),
        ])
        #expect(joined == [
            ToolOutcome(id: "a", name: "tap", text: "Tapped key \"4\". Nothing was tapped. Not done: an earlier step failed.", failed: true),
            ToolOutcome(id: "b", name: "type", text: "Typed \"x\".", failed: false),
        ])
    }

    @Test func aLabelThatSettlesNothingStopsTheTap() throws {
        // Two items are called Add, so the label cannot say which was meant.
        #expect(throws: ToolFailure(#"Nothing was tapped: item 3 is item "Edit field", not "Add", and items 7, 8 all have that label. Give the number of the one you mean."#)) {
            try Self.plan("tap", ["element": 3, "label": "Add"], screen: Self.keypad)
        }
        #expect(throws: ToolFailure.self) { try Self.plan("tap", ["element": 3, "label": "Subtract"], screen: Self.keypad) }
        #expect(throws: ToolFailure.self) { try Self.plan("tap", ["label": "Add"], screen: Self.keypad) }
    }

    @Test func aLabelIsNotHeldAgainstWhatCannotBeChecked() throws {
        // A thing with no words of its own goes by its number, whatever the model calls it.
        #expect(try Self.plan("tap", ["element": 9, "label": "the picture"], screen: Self.keypad).actions == [PilotAction.tap(200, 500).aiming])
        // Part of a long label is enough, and so is the value an item shows.
        #expect(try Self.plan("tap", ["element": 2, "label": "Last Expr"], screen: Self.keypad).actions == [PilotAction.tap(361, 257).aiming])
        #expect(try Self.plan("tap", ["element": 3, "label": "544"], screen: Self.keypad).actions == [PilotAction.tap(210, 319).aiming])
        // A place given in pixels is not an item, and its label is not looked up.
        #expect(try Self.plan("tap", ["x": 20, "y": 30, "label": "4"], screen: Self.keypad).actions == [PilotAction.tap(20, 30).aiming])
    }

    @Test func marksWhatIsAimedAtTheScreen() throws {
        #expect(try Self.plan("tap", ["element": 2]).actions.map(\.aimed) == [true])
        #expect(try Self.plan("tap", ["x": 20, "y": 30]).isAimed)
        #expect(try Self.plan("swipe", ["x1": 1, "y1": 2, "x2": 3, "y2": 4]).isAimed)
        // A scroll goes by the middle of the screen whatever is on it, and typing goes wherever the keyboard is.
        #expect(try !Self.plan("scroll", ["direction": "down"]).isAimed)
        #expect(try !Self.plan("type", ["text": "x", "enter": true]).isAimed)
        #expect(try !Self.plan("open_app", ["name": "Settings"]).isAimed)
    }

    @Test func findsItsTargetAgainOnAChangedScreen() throws {
        let plan = try Self.plan("tap", ["element": 3])
        let moved = Fixture.screen([
            Fixture.element("button", "Send", x: 370, y: 420, width: 40, height: 40),
            Fixture.element("button", "Send", x: 100, y: 100, width: 40, height: 40),
            Fixture.element("text", "Send", x: 370, y: 700),
        ])
        // The nearest thing of the same kind and name. Found by name, it is not checked a second time.
        let again = try #require(Planner.retarget(plan, on: moved))
        #expect(again.actions == [.tap(370, 420)])
        #expect(again.risk == plan.risk)
        // Gone, or aimed at a place and not a thing: there is nothing to find.
        #expect(Planner.retarget(plan, on: Fixture.screen([Fixture.element("button", "Cancel", x: 370, y: 700)])) == nil)
        #expect(Planner.retarget(try Self.plan("tap", ["x": 5, "y": 300]), on: moved) == nil)
    }

    @Test func willNotTapThroughWhatCoversAnItem() throws {
        var hidden = Fixture.element("button", "Next", x: 200, y: 700)
        hidden.covered = true
        let screen = Fixture.screen(keyboard: true, [hidden])
        #expect(throws: ToolFailure.self) { try Self.plan("tap", ["element": 1], screen: screen) }
        // A place given outright is the model's own choice.
        #expect(try Self.plan("tap", ["x": 200, "y": 700], screen: screen).actions == [PilotAction.tap(200, 700).aiming])
        #expect(ScreenText.line(1, hidden, scale: 1) == #"1 button "Next" (200,700) covered"#)
    }

    @Test func asksBeforeAButtonThatSends() throws {
        let plan = try Self.plan("tap", ["element": 3])
        #expect(plan.risk == "Tap “Send”")
        #expect(plan.riskLabel == "Send")
        // By its point too: the smallest thing under the finger is what it presses.
        #expect(try Self.plan("tap", ["x": 371, "y": 699]).risk == "Tap “Send”")
        // Words that only sit there are not a control.
        #expect(try Self.plan("tap", ["element": 5]).risk == nil)
        // A place the model gave is not an item of the list, whatever the list has there.
        #expect(try Self.plan("tap", ["element": 3]).listed)
        #expect(try !Self.plan("tap", ["x": 371, "y": 699]).listed)
    }

    @Test func wordsOverAButtonDoNotHideIt() throws {
        let screen = Fixture.screen([
            Fixture.element("button", "Delete", x: 200, y: 400, width: 200, height: 60),
            Fixture.element("text", "3", x: 200, y: 400, width: 20, height: 20),
            Fixture.element("button", "Edit", x: 200, y: 600, width: 200, height: 60),
            Fixture.element("text", "Send", x: 200, y: 600, width: 40, height: 20),
            Fixture.element("cell", "Delete Account", x: 200, y: 200, width: 400, height: 60),
            Fixture.element("button", "More Info", x: 370, y: 200, width: 30, height: 30),
        ])
        let things = screen.elements ?? []
        // The count drawn on the button is the smallest thing there, and the button is what is pressed.
        #expect(Risk.held(atX: 200, y: 400, among: things) == "Delete")
        #expect(try Self.plan("tap", ["element": 2], screen: screen).risk == "Tap “Delete”")
        #expect(try Self.plan("tap", ["x": 205, "y": 395], screen: screen).risk == "Tap “Delete”")
        // Words that say Send over a button that does not are still only words.
        #expect(Risk.held(atX: 200, y: 600, among: things) == nil)
        // A control inside another takes the touch itself.
        #expect(Risk.held(atX: 370, y: 200, among: things) == nil)
        #expect(Risk.held(atX: 100, y: 200, among: things) == "Delete Account")
        #expect(Risk.held(atX: 20, y: 760, among: things) == nil)
    }

    @Test func saysWhenTheTargetIsDisabled() throws {
        #expect(try Self.plan("tap", ["element": 4]).done.hasSuffix("It is disabled, so nothing may have happened."))
    }

    @Test func scalesPixelsToPoints() throws {
        let plan = try Self.plan("tap", ["x": 100, "y": 300], scale: 2)
        #expect(plan.actions == [PilotAction.tap(50, 150).aiming])
        #expect(plan.done == "Tapped (100, 300).")
        #expect(try Self.plan("swipe", ["x1": 100, "y1": 200, "x2": 300, "y2": 200], scale: 2).actions == [PilotAction.swipe(from: (50, 100), to: (150, 100), seconds: 0.3).aiming])
    }

    @Test func readsNumbersWrittenAsText() throws {
        #expect(try Self.plan("tap", ["element": "2"]).actions == [PilotAction.tap(180, 700).aiming])
        #expect(try Self.plan("tap", ["x": "20", "y": " 30 "]).actions == [PilotAction.tap(20, 30).aiming])
        #expect(try Self.plan("type", ["text": 42, "enter": "true"]).actions == [.type("42"), .key("return")])
    }

    @Test func doubleTapsAndLongPresses() throws {
        #expect(try Self.plan("tap", ["element": 2, "times": 2]).actions == [PilotAction.doubleTap(180, 700).aiming])
        #expect(try Self.plan("tap", ["element": 2, "hold": 0.8]).actions == [PilotAction.longPress(180, 700, seconds: 0.8).aiming])
        #expect(try Self.plan("tap", ["element": 2, "hold": 60]).actions == [PilotAction.longPress(180, 700, seconds: 5).aiming])
    }

    @Test func refusesATapItCannotPlace() {
        #expect(throws: ToolFailure("The list has items 1 to 5. There is no item 9.")) { try Self.plan("tap", ["element": 9]) }
        #expect(throws: ToolFailure("tap needs element, or both x and y.")) { try Self.plan("tap", ["x": 5]) }
        #expect(throws: ToolFailure("(900, 100) is off the screen, which is 400 by 800 pixels.")) { try Self.plan("tap", ["x": 900, "y": 100]) }
        #expect(throws: ToolFailure.self) { try Self.plan("tap", ["element": 1], screen: nil) }
        #expect(throws: ToolFailure("There is no tool called fly.")) { try Self.plan("fly", [:]) }
    }

    @Test func typesAndAsksBeforeAReturnKeyThatSends() throws {
        let plain = try Self.plan("type", ["text": "hello", "enter": true])
        #expect(plain.actions == [.type("hello"), .key("return")])
        #expect(plain.done == #"Typed "hello" and pressed return."#)
        #expect(plain.risk == nil)

        let chat = Fixture.screen(keyboard: true, returnKey: "Send", [])
        #expect(try Self.plan("type", ["text": "hello", "enter": true], screen: chat).risk == "Press “Send” on the keyboard")
        #expect(try Self.plan("press", ["key": "return"], screen: chat).risk == "Press “Send” on the keyboard")
        #expect(try Self.plan("type", ["text": "hello"], screen: chat).risk == nil)
        let search = Fixture.screen(keyboard: true, returnKey: "Search", [])
        #expect(try Self.plan("press", ["key": "return"], screen: search).risk == nil)
        #expect(throws: ToolFailure("type needs text.")) { try Self.plan("type", ["text": ""]) }
    }

    @Test func aLineBreakIsAPressOfReturn() throws {
        let parts = Planner.parts(of: Fixture.call("type", ["text": "Milk\nEggs\n\nBread", "enter": true], id: "list"))
        #expect(parts.map(\.id) == ["list", "list", "list", "list"])
        let plans = try parts.map { try Planner.plan($0, on: Self.screen, scale: 1) }
        #expect(plans.map(\.actions) == [[.type("Milk"), .key("return")], [.type("Eggs"), .key("return")], [.key("return")], [.type("Bread"), .key("return")]])
        // Where return sends, each press is a step that is asked about.
        let chat = Fixture.screen(keyboard: true, returnKey: "Send", [])
        #expect(try parts.map { try Planner.plan($0, on: chat, scale: 1).risk } == Array(repeating: "Press “Send” on the keyboard", count: 4))
        // Without enter the last line is only typed, and a break written as two characters is one.
        #expect(Planner.parts(of: Fixture.call("type", ["text": "a\r\nb"])).map(\.input) == [["text": "a", "enter": true], ["text": "b", "enter": false]])
        #expect(Planner.parts(of: Fixture.call("type", ["text": "a\n"])).map(\.input) == [["text": "a", "enter": true]])
        // Return several times is that many presses, and other keys are not.
        #expect(Planner.parts(of: Fixture.call("press", ["key": "return", "times": 3])).map(\.input) == [["key": "return"], ["key": "return"], ["key": "return"]])
        #expect(Planner.parts(of: Fixture.call("press", ["key": "delete", "times": 3])).count == 1)
        // The planner itself types no break and presses return once: more than a call may stand for comes back.
        #expect(throws: ToolFailure.self) { try Self.plan("type", ["text": "a\nb"]) }
        #expect(throws: ToolFailure.self) { try Self.plan("press", ["key": "return", "times": 3]) }
        let long = String(repeating: "x\n", count: Planner.longestRun + 1)
        #expect(Planner.parts(of: Fixture.call("type", ["text": .string(long)])).count == 1)
    }

    @Test func pressesKeysAndButtons() throws {
        #expect(try Self.plan("press", ["key": "delete", "times": 5]).actions == [.key("delete", count: 5)])
        let home = try Self.plan("press", ["key": "home"])
        #expect(home.actions == [.button("home")])
        #expect(!home.touches)
        #expect(try Self.plan("press", ["key": "Volume Up", "times": 3]).actions == Array(repeating: PilotAction.button("volumeUp"), count: 3))
        #expect(throws: ToolFailure.self) { try Self.plan("press", ["key": "power"]) }
    }

    @Test func scrollsWithoutStartingAtAnEdge() throws {
        let down = try Self.plan("scroll", ["direction": "down"]).actions[0]
        #expect(down.kind == .swipe)
        #expect(down.x == 200 && down.x2 == 200)
        // Looking down the page drags the finger up it.
        #expect((down.y ?? 0) > (down.y2 ?? 0))
        #expect(down.y == 656 && down.y2 == 144)
        // The finger is brought to rest before it lifts, so the page stops where it was put.
        #expect(down.hold == 0.06)

        // The longest drag starts clear of a bar at the bottom of the screen, or of one at the top.
        let long = try Self.plan("scroll", ["direction": "down", "amount": 1])
        #expect(long.actions.count == 1)
        #expect(long.actions[0].y == 690 && long.actions[0].y2 == 60)
        let back = try Self.plan("scroll", ["direction": "up", "amount": 1])
        #expect(back.actions[0].y == 208 && back.actions[0].y2 == 740)
        #expect(back.done == "Scrolled up.")
        // And of the keyboard when that is up.
        let typing = Fixture.screen(keyboard: true, returnKey: "Search", [])
        let above = try Self.plan("scroll", ["direction": "down"], screen: typing).actions[0]
        #expect(above.y == 400 && above.y2 == 60)
        // A point that is named is inside what is to be scrolled, however near the edge.
        let named = try Self.plan("scroll", ["direction": "up", "x": 200, "y": 120, "amount": 0.2]).actions[0]
        #expect(named.y == 120 && named.y2 == 248)

        let right = try Self.plan("scroll", ["direction": "right", "amount": 1]).actions[0]
        #expect((right.x ?? 0) > (right.x2 ?? 0))
        #expect((right.x2 ?? 0) >= 24 && (right.x ?? 0) <= 376)
        #expect(throws: ToolFailure.self) { try Self.plan("scroll", ["direction": "sideways"]) }
    }

    @Test func scrollsFurtherInSeveralDrags() throws {
        let plan = try Self.plan("scroll", ["direction": "down", "amount": 2.5])
        #expect(plan.actions.count == 3)
        #expect(plan.actions.allSatisfy { $0 == plan.actions[0] })
        // Each is five sixths of the longest drag.
        let one = try Self.plan("scroll", ["direction": "down", "amount": JSON(2.5 / 3)]).actions[0]
        #expect(plan.actions[0] == one)
        #expect(plan.done == "Scrolled down 3 times.")
        #expect(!plan.isAimed)
        #expect(plan.risk == nil)
        #expect(try Self.plan("scroll", ["direction": "down", "amount": 40]).actions.count == 5)
        #expect(try Self.plan("scroll", ["direction": "down", "amount": 1.01]).actions.count == 2)
        #expect(try Self.plan("scroll", ["direction": "down", "amount": 0]).actions.count == 1)
    }

    @Test func opensAppsByNameOrIdentifier() throws {
        let settings = try Self.plan("open_app", ["name": "settings"])
        #expect(settings.actions == [.openApp("com.apple.Preferences")])
        #expect(settings.done == "Opened Settings.")
        #expect(!settings.touches)
        #expect(try Self.plan("open_app", ["name": "com.example.thing"]).actions == [.openApp("com.example.thing")])
        #expect(throws: ToolFailure.self) { try Self.plan("open_app", ["name": "Nonesuch"]) }
    }

    @Test func opensAddresses() throws {
        #expect(try Self.plan("open_url", ["url": "example.com/a b"]).actions == [.openURL("https://example.com/a%20b")])
        #expect(try Self.plan("open_url", ["url": "maps://?q=coffee"]).risk == nil)
        #expect(try Self.plan("open_url", ["url": "tel:+15551234"]).risk == "Call +15551234")
        // Shortcuts runs a shortcut at once, whatever it does. Opening one to look at it runs nothing.
        #expect(try Self.plan("open_url", ["url": "shortcuts://run-shortcut?name=Morning Report"]).risk == "Run the shortcut “Morning Report”")
        #expect(try Self.plan("open_url", ["url": "Shortcuts://x-callback-url/run-shortcut?name=Tidy&input=text"]).risk == "Run the shortcut “Tidy”")
        #expect(try Self.plan("open_url", ["url": "shortcuts://run-shortcut?id=1234"]).risk == "Run a shortcut")
        #expect(try Self.plan("open_url", ["url": "shortcuts://run-shortcut?name=Delete Old Photos"]).riskLabel.map(Risk.weight(of:)) == .destroys)
        #expect(try Self.plan("open_url", ["url": "shortcuts://open-shortcut?name=Tidy"]).risk == nil)
        #expect(try Self.plan("open_url", ["url": "shortcuts://"]).risk == nil)
    }

    @Test func waitsAndAsksSiri() throws {
        #expect(try Self.plan("wait", ["seconds": 99]).actions == [.wait(15)])
        #expect(try Self.plan("wait", ["seconds": 0]).done == "Read the screen.")
        #expect(try Self.plan("siri", ["request": "Set a timer for five minutes"]).risk == nil)
        #expect(try Self.plan("siri", ["request": "Send a message to Sam"]).risk != nil)
        #expect(try Self.plan("siri", ["request": "Text Ana that I am late"]).risk == "Ask Siri: “Text Ana that I am late”")
    }

    /// Siri acts on these with no button for anyone to look at, or nobody can tell what it will make of them.
    @Test(arguments: [
        "Text Ana that I am late", "Tell Ana I am on my way", "Message Sam hello", "Call mom", "FaceTime Ana",
        "Email the report to Ben", "Pay Ana twenty dollars", "Get me a ride to the airport", "Unlock the front door",
        "Open the garage", "Run my morning shortcut", "Good morning", "Start a FaceTime with Ana",
        "Set a timer and text Ana that I am late", "Show my calendar and start texting Ana", "Delete my alarms",
        "Cancel my three o'clock meeting", "Turn off Find My", "Please text Ana", "Hey Siri, share my location with Ana",
        "Play my messages and reply yes", "Add Ana to the booking", "",
    ])
    func whatSiriActsOnWaitsForThePerson(request: String) {
        #expect(Risk.siriWaits(request), "\(request)")
    }

    /// What Siri is offered for, said the way it is usually said.
    @Test(arguments: [
        "Set a timer for five minutes", "Set an alarm for 7 am", "Turn on the flashlight", "Turn off Wi-Fi",
        "Turn on Do Not Disturb", "Switch to dark mode", "Play some jazz", "Pause", "Skip this song",
        "Remind me to water the plants at six", "Add milk to my shopping list", "Stop the timer", "Wake me up at seven",
        "Please set a timer for ten minutes", "Hey Siri, turn on Bluetooth", "Lower the volume", "Open Camera",
    ])
    func whatSiriIsOfferedForGoesAhead(request: String) {
        #expect(!Risk.siriWaits(request), "\(request)")
    }
}

struct ScreenTextTests {
    @Test func listsTheScreen() {
        let screen = Fixture.screen(app: "com.apple.Preferences", keyboard: true, returnKey: "Search", changed: false, [
            Fixture.element("button", "General", x: 200.4, y: 300.6),
            Fixture.element("switch", "Airplane Mode", x: 350, y: 420, value: "off"),
            Fixture.element("slider", "Brightness", x: 200, y: 500, width: 300, height: 30, value: "50%", enabled: false),
            Fixture.element("search-field", "Search", x: 200, y: 760, focused: true),
        ])
        let view = ScreenText.view(of: screen, scale: 1, ownBundle: "org.kaizosha.mind")
        #expect(view.image == "aW1hZ2U=")
        #expect(view.text == """
        Screen: Settings (com.apple.Preferences), 400 by 800 pixels, keyboard up with a return key that says Search. Nothing on it changed after the last action.
        1 button "General" (200,301)
        2 switch "Airplane Mode" =off (350,420)
        3 slider "Brightness" =50% (200,500) 300x30 disabled
        4 search-field "Search" (200,760) focused
        """)
    }

    @Test func saysWhenTheScreenWasStillMoving() {
        var screen = Fixture.screen(app: "com.apple.Preferences", [Fixture.element("spinner", "In progress", x: 200, y: 400)])
        #expect(!ScreenText.view(of: screen, scale: 1, ownBundle: "org.kaizosha.mind").text.contains("still moving"))
        screen.moving = true
        #expect(ScreenText.view(of: screen, scale: 1, ownBundle: "org.kaizosha.mind").text.hasPrefix(
            "Screen: Settings (com.apple.Preferences), 400 by 800 pixels. Part of it was still moving, or still loading, when this was taken.\n1 spinner \"In progress\" (200,400)"
        ))
    }

    @Test func givesPointsInTheScreenshotsPixels() {
        let screen = Fixture.screen([Fixture.element("button", "OK", x: 100, y: 50)])
        let text = ScreenText.view(of: screen, scale: 2, ownBundle: "own").text
        #expect(text.contains("800 by 1600 pixels"))
        #expect(text.hasSuffix(#"1 button "OK" (200,100)"#))
    }

    @Test func saysSoWhenItIsLookingAtItself() {
        let view = ScreenText.view(of: Fixture.screen(app: "org.kaizosha.mind", [Fixture.element("button", "Stop", x: 1, y: 1)]), scale: 1, ownBundle: "org.kaizosha.mind")
        #expect(view.image == nil)
        #expect(view.text.hasPrefix("Screen: mind's own window is in front."))
        #expect(!view.text.contains("Stop"))
    }

    @Test func aQuestionFromTheSystemIsNotCalledTheHomeScreen() {
        let asked = Fixture.screen(app: "com.apple.springboard", [
            Fixture.element("alert", "Allow “Maps” to use your location?", x: 200, y: 400),
            Fixture.element("button", "Allow Once", x: 200, y: 520),
            Fixture.element("button", "Don’t Allow", x: 200, y: 580),
        ])
        let text = ScreenText.view(of: asked, scale: 1, ownBundle: "own").text
        #expect(text.hasPrefix("Screen: an alert from iOS, over the app that was in front, 400 by 800 pixels."))
        #expect(text.contains(#"2 button "Allow Once" (200,520)"#))

        let home = Fixture.screen(app: "com.apple.springboard", [Fixture.element("button", "Safari", x: 60, y: 700)])
        #expect(ScreenText.view(of: home, scale: 1, ownBundle: "own").text.hasPrefix("Screen: Home Screen (com.apple.springboard), "))
    }

    @Test func saysWhenThereIsNothingToList() {
        #expect(ScreenText.view(of: Fixture.screen(app: "", []), scale: 1, ownBundle: "own").text.hasSuffix("Its list is empty. Go by the screenshot."))
        #expect(ScreenText.view(of: Fixture.screen(image: nil, []), scale: 1, ownBundle: "own").text.hasSuffix("Nothing on it could be read."))
    }
}

struct DirectoryAndRiskTests {
    @Test func findsAppsByWhatPeopleCallThem() {
        #expect(AppDirectory.bundle(for: "Settings") == "com.apple.Preferences")
        #expect(AppDirectory.bundle(for: " app store ") == "com.apple.AppStore")
        #expect(AppDirectory.bundle(for: "Twitter") == "com.atebits.Tweetie2")
        #expect(AppDirectory.bundle(for: "Clock app") == "com.apple.mobiletimer")
        #expect(AppDirectory.bundle(for: "com.spotify.client") == "com.spotify.client")
        #expect(AppDirectory.bundle(for: "Nonesuch") == nil)
        #expect(AppDirectory.bundle(for: "") == nil)
        #expect(AppDirectory.name(for: "com.apple.mobilesafari") == "Safari")
        #expect(AppDirectory.name(for: "com.apple.springboard") == "Home Screen")
        #expect(AppDirectory.name(for: "com.example.Widgets") == "Widgets")
    }

    @Test func aRequestThatIsOnlyToOpenAnAppIsKnown() {
        #expect(AppDirectory.opened(by: "Open Maps") == "Maps")
        #expect(AppDirectory.opened(by: " please open up the Voice Memos app, please ") == nil)
        #expect(AppDirectory.opened(by: "Please open up the voice memos app please.") == "Voice Memos")
        #expect(AppDirectory.opened(by: "launch app store") == "App Store")
        // Anything more, and anything it could mean besides, is for the model.
        for words in [
            "open Maps and find coffee", "open Maps, then Weather", "show me the weather", "go to Settings", "open timer",
            "open Home", "open mind", "open", "open the app", "open com.apple.Maps", "don't open Maps", "Maps",
        ] {
            #expect(AppDirectory.opened(by: words) == nil, "\(words)")
        }
    }

    @Test func theAppThatLongerWordsBeginWithIsKnown() {
        #expect(AppDirectory.begun(by: "Open Settings and turn on Dark Mode") == "Settings")
        #expect(AppDirectory.begun(by: "Please open the Clock app, then set a timer") == "Clock")
        #expect(AppDirectory.begun(by: "open voice memos. Record this.") == "Voice Memos")
        #expect(AppDirectory.begun(by: "In Calculator, work out 12 times 12") == "Calculator")
        #expect(AppDirectory.begun(by: "In the Clock app set an alarm for seven") == "Clock")
        // A request that is only to open it belongs to `opened(by:)`. A browser or a map, a question, and
        // whatever is no app's own name at the very beginning are for the model.
        for words in [
            "Open Settings", "Open Maps and find coffee", "Open Safari and look up the weather", "open Google Maps, then find a bakery",
            "In Settings, how do I turn on Dark Mode?", "In Calculator, what is 12 times 12?", "Open Home and turn off the lights",
            "open mind and say hello", "Open timer and start it", "In general, be brief", "Open Settings and", "in Notes add milk",
            "don't open Settings and change anything", "Tell me a story and open Settings",
        ] {
            #expect(AppDirectory.begun(by: words) == nil, "\(words)")
        }
    }

    @Test func knowsWhichLabelsToAskAbout() {
        #expect(Risk.word(in: "Send") == "send")
        #expect(Risk.word(in: "Delete Account…") == "delete")
        #expect(Risk.word(in: "Place Order") == "place order")
        #expect(Risk.word(in: "Sign Out") == "sign out")
        #expect(Risk.word(in: "Pay $4.99") == "pay")
        // A word between that changes nothing: this is what the button of a large shop says.
        #expect(Risk.word(in: "Place your order") == "place order")
        #expect(Risk.word(in: "Complete Order") == "complete order")
        #expect(Risk.word(in: "Empty the Trash") == "empty trash")
        #expect(Risk.word(in: "Your orders") == nil)
        // Part of a longer word is not the word.
        #expect(Risk.word(in: "Sender") == nil)
        #expect(Risk.word(in: "Payments") == nil)
        #expect(Risk.word(in: "General") == nil)
        #expect(Risk.holds(type: "button", label: "Send"))
        #expect(!Risk.holds(type: "text", label: "Send"))
        #expect(!Risk.holds(type: "search-field", label: "Send a message"))
        // A keypad's Delete takes back a figure. Its Call does what it says.
        #expect(!Risk.holds(type: "key", label: "Delete"))
        #expect(Risk.holds(type: "key", label: "Call"))
        #expect(Risk.holdsReturnKey("Send"))
        #expect(!Risk.holdsReturnKey("Search"))
        #expect(!Risk.holdsReturnKey("delete"))
    }

    @Test func weighsWhatAStepDoes() {
        #expect(Risk.weight(of: "Send") == .sends)
        #expect(Risk.weight(of: "Post") == .sends)
        #expect(Risk.weight(of: "Call") == .sends)
        #expect(Risk.weight(of: "Pay $4.99") == .spends)
        #expect(Risk.weight(of: "Place Order") == .spends)
        #expect(Risk.weight(of: "Place your order") == .spends)
        #expect(Risk.weight(of: "Complete order") == .spends)
        #expect(Risk.weight(of: "Subscribe") == .spends)
        #expect(Risk.weight(of: "Delete Contact") == .destroys)
        #expect(Risk.weight(of: "Sign Out") == .destroys)
        #expect(Risk.weight(of: "Erase All Content and Settings") == .destroys)
        // Of two things a label says, the heavier counts, whichever comes first.
        #expect(Risk.weight(of: "Send and Delete") == .destroys)
        #expect(Risk.weight(of: "Delete and Pay") == .destroys)
        #expect(Risk.weight(of: "Send and Pay") == .spends)
        // A label with none of the words only sends, and part of a longer word is not the word.
        #expect(Risk.weight(of: "General") == .sends)
        #expect(Risk.weight(of: "Payments") == .sends)
        // The question the person reads weighs as its label does.
        #expect(Risk.weight(of: "Tap “Delete Contact”") == .destroys)
        #expect(Risk.weight(of: "Press “Pay” on the keyboard") == .spends)
        #expect(Risk.weight(of: "siri delete my alarms") == .destroys)

        #expect(!Risk.Weight.sends.costs)
        #expect(Risk.Weight.spends.costs)
        #expect(Risk.Weight.destroys.costs)
    }

    @Test func everyWeightyWordIsOneThatIsAskedAbout() {
        // A word weighed here and not held there would never be weighed at all.
        let held = Risk.words.union(Risk.phrases)
        #expect(Risk.spending.isSubset(of: held))
        #expect(Risk.destroying.isSubset(of: held))
        #expect(Risk.spending.isDisjoint(with: Risk.destroying))
    }

    @Test func aQuestionSaysWhereTheStepIs() {
        #expect(Approval(action: "Tap “Send”", app: "Messages").question == "Tap “Send” in Messages")
        #expect(Approval(action: "Call 555 0100", app: "").question == "Call 555 0100")
    }
}

struct LaunchTests {
    @Test func theKeyIsLongAndItsMarkCarriesIt() {
        let key = PilotKey.current
        #expect(key.count == 64)
        let hex = key.allSatisfy { $0.isHexDigit }
        #expect(hex)
        #expect(PilotKey.current == key)
        #expect(PilotKey.mark == PilotWire.keyMark + key)
    }

    @Test func readsWhatWasGivenOnTheCommandLine() {
        let launch = Launch(environment: [
            "MIND_LISTEN": "1", "MIND_TRACE": "1", "MIND_MODEL": "small", "MIND_AUTORUN": "  Open Settings ",
        ])
        #expect(launch.listens)
        #expect(launch.traces)
        #expect(launch.autorun == "Open Settings")
        #expect(launch.overrides["claudeModel"] == "small")
        #expect(launch.overrides["compatibleModel"] == "small")

        // With the one that thinks named, the model is that one's alone.
        let claude = Launch(environment: ["MIND_PROVIDER": "claude", "MIND_MODEL": "claude-sonnet-5-6", "MIND_KEEP_CHOICES": "1"])
        #expect(claude.overrides["claudeModel"] == "claude-sonnet-5-6")
        #expect(claude.overrides["compatibleModel"] == nil)
        #expect(claude.keepsChoices)
        let server = Launch(environment: ["MIND_PROVIDER": "compatible", "MIND_MODEL": "qwen3"])
        #expect(server.overrides["compatibleModel"] == "qwen3")
        #expect(server.overrides["claudeModel"] == nil)
        #expect(!server.keepsChoices)

        let plain = Launch(environment: [:])
        #expect(!plain.listens)
        #expect(!plain.traces)
        #expect(plain.autorun == nil)
        #expect(plain.overrides.isEmpty)
    }
}

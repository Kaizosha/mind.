import Foundation

/// The tools a model is given to work the phone with, and how a call to one becomes touches.
enum Toolbox {
    /// Siri answers only on a real iPhone, so it is left out in the simulator.
    static func specs(siri: Bool) -> [ToolSpec] {
        var tools = [
            ToolSpec(
                name: "tap",
                description: "Tap something on the screen. For an item in the latest screen list give element, its number, and label, its label "
                    + "there: the two are checked against each other before the tap. To tap several listed items one after another, such as the "
                    + "keys of a keypad, give labels, their labels in order, in one call. Give x and y, pixels in the latest screenshot, only for "
                    + "something the list does not have. times 2 double-taps. hold, in seconds, makes it a long press; 0.8 opens most context menus.",
                parameters: schema([
                    ("element", integer("The number of an item in the latest screen list.")),
                    ("label", string("The label of that item, as the list gives it. It is checked against the number before anything is tapped.")),
                    ("labels", [
                        "type": "array", "items": ["type": "string"],
                        "description": "For several taps in a row: the labels of the items to tap, in order. Each has to be the label of one item in the list.",
                    ]),
                    ("x", number("Pixels from the left edge of the screenshot.")),
                    ("y", number("Pixels from the top edge of the screenshot.")),
                    ("times", integer("2 for a double tap. Leave out for one tap.")),
                    ("hold", number("Seconds to hold, for a long press.")),
                ])
            ),
            ToolSpec(
                name: "type",
                description: "Type text with the keyboard into the field that has focus. If no item in the list says focused, tap the field first. "
                    + "The text is added to what the field already holds. Set enter to also press the return key, which submits a search or a form. "
                    + "A line break in the text is a press of return as well.",
                parameters: schema([
                    ("text", string("The text to type.")),
                    ("enter", boolean("Press return after typing.")),
                ], required: ["text"])
            ),
            ToolSpec(
                name: "press",
                description: "Press a key or a hardware button. Keys go to the field with focus: return, delete (times deletes several characters), tab, space. "
                    + "Buttons: home goes to the Home Screen; volume_up and volume_down change the volume.",
                parameters: schema([
                    ("key", choice(["return", "delete", "tab", "space", "home", "volume_up", "volume_down"], "Which key or button.")),
                    ("times", integer("How many times, 1 when left out.")),
                ], required: ["key"])
            ),
            ToolSpec(
                name: "scroll",
                description: "Scroll to see more of a page or a list. direction is where you want to look: down shows what is further down. "
                    + "The page moves as far as you ask and stops there, so nothing on it is passed over. "
                    + "It scrolls at the middle of the screen unless x and y name a point inside the part to scroll.",
                parameters: schema([
                    ("direction", choice(["down", "up", "left", "right"], "Where to look.")),
                    ("amount", number("How far. 1 is one long drag, which moves the page three quarters of a screen; 0.8 when left out. "
                        + "Use less in a short list or a sheet. More than 1, up to 5, is that many drags with no look in between, to get down a long page quickly.")),
                    ("x", number("Pixels from the left, inside the area to scroll.")),
                    ("y", number("Pixels from the top, inside the area to scroll.")),
                ], required: ["direction"])
            ),
            ToolSpec(
                name: "swipe",
                description: "Drag a finger from one point to another, for what tap and scroll cannot do: moving a slider, pulling down to refresh, "
                    + "swiping a row sideways for its actions, dismissing a sheet, swiping between pages. Points are pixels in the latest screenshot.",
                parameters: schema([
                    ("x1", number("Where the finger goes down, from the left.")),
                    ("y1", number("Where the finger goes down, from the top.")),
                    ("x2", number("Where it lifts, from the left.")),
                    ("y2", number("Where it lifts, from the top.")),
                    ("seconds", number("How long the drag takes. 0.3 when left out; slower is more exact.")),
                    ("hold", number("Seconds to rest at the end before lifting, so the drag does not fling.")),
                ], required: ["x1", "y1", "x2", "y2"])
            ),
            ToolSpec(
                name: "open_app",
                description: "Bring an app to the front, starting it if it is not running. Always use this to get to an app; it is far quicker than finding its icon. "
                    + "Give the name as it reads on the Home Screen, such as Settings, Safari or WhatsApp, or the app's bundle identifier.",
                parameters: schema([("name", string("The app's name or bundle identifier."))], required: ["name"])
            ),
            ToolSpec(
                name: "open_url",
                description: "Open a web address or a link in the app that handles it. Use it to go straight to a page or a search, "
                    + "such as https://www.google.com/search?q=weather+in+tokyo, and for maps:, tel:, sms:, mailto: and an app's own links.",
                parameters: schema([("url", string("The address, with its scheme."))], required: ["url"])
            ),
            ToolSpec(
                name: "wait",
                description: "Wait for something that is loading or still moving, then read the screen again. Use 0 just to read the screen.",
                parameters: schema([("seconds", number("How long to wait, up to 15."))], required: ["seconds"])
            ),
        ]
        if siri {
            tools.append(ToolSpec(
                name: "siri",
                description: "Ask Siri in words, then read the screen. It is the quickest way for what Siri does well: timers and alarms, "
                    + "turning Wi-Fi, Bluetooth, Do Not Disturb, dark mode or the flashlight on and off, playing music, adding a reminder. "
                    + "Do the task on screen instead when Siri gets it wrong.",
                parameters: schema([("request", string("What to say to Siri."))], required: ["request"])
            ))
        }
        return tools
    }

    private static func schema(_ properties: [(String, JSON)], required: [String] = []) -> JSON {
        [
            "type": "object",
            "properties": .object(properties.map { JSON.Member($0.0, $0.1) }),
            "required": .array(required.map { .string($0) }),
        ]
    }

    private static func number(_ description: String) -> JSON { ["type": "number", "description": .string(description)] }
    private static func integer(_ description: String) -> JSON { ["type": "integer", "description": .string(description)] }
    private static func string(_ description: String) -> JSON { ["type": "string", "description": .string(description)] }
    private static func boolean(_ description: String) -> JSON { ["type": "boolean", "description": .string(description)] }
    private static func choice(_ values: [String], _ description: String) -> JSON {
        ["type": "string", "enum": .array(values.map { .string($0) }), "description": .string(description)]
    }
}

/// A tool call the model got wrong, in words it can act on.
struct ToolFailure: Error, Equatable {
    var message: String

    init(_ message: String) {
        self.message = message
    }
}

/// What a tool call comes to on the phone.
struct Plan: Sendable, Equatable {
    /// Where a tap is meant to land, so it can be found again if the screen had to be left to ask the person.
    struct Aim: Sendable, Equatable {
        var label: String
        var type: String
    }

    var actions: [PilotAction]
    /// Said to the model once it has run.
    var done: String
    /// Shown to the person while it runs.
    var doing: String
    /// Whether it puts a finger or a key on whatever app is in front.
    var touches = true
    /// What to ask the person first, when the screen the model saw says this sends, spends or destroys.
    var risk: String?
    /// The label the risk is about. An answer is for the step with this label, and for no other.
    var riskLabel: String?
    var aim: Aim?
    /// Whether a tap is on an item of the list, at its middle, where the list says nothing is over it. One
    /// at a place the model gave could be on anything, the keyboard's own keys among them, which no list has.
    var listed = false
    /// The Pilot's own account says more than done does, such as which app really came to the front.
    var reportsNotes = false

    /// Whether it takes the phone to another app or to the Home Screen.
    var leaves: Bool {
        actions.contains { action in
            switch action.kind {
            case .openApp, .openURL, .siri: true
            case .button: action.text == "home"
            default: false
            }
        }
    }
}

enum Planner {
    /// Turns a call into touches. screen is what the model was looking at when it made the call, and scale
    /// is how many screenshot pixels there are to a point.
    static func plan(_ call: ToolCall, on screen: PilotObservation?, scale: Double) throws -> Plan {
        let input = Input(json: call.input)
        switch call.name {
        case "tap":
            let (x, y, target, note, listed) = try locate(input, on: screen, scale: scale)
            let what = target.map(describe) ?? "(\(Int((x * scale).rounded())), \(Int((y * scale).rounded())))"
            let short = target.flatMap { $0.label.isEmpty ? nil : $0.label.clipped(to: 40) } ?? "the screen"
            var plan: Plan
            if let hold = input.number("hold"), hold > 0 {
                plan = Plan(actions: [.longPress(x, y, seconds: min(max(hold, 0.3), 5))], done: "Long-pressed \(what).", doing: "Holding \(short)")
            } else if input.int("times") == 2 {
                plan = Plan(actions: [.doubleTap(x, y)], done: "Double-tapped \(what).", doing: "Double-tapping \(short)")
            } else {
                plan = Plan(actions: [.tap(x, y)], done: "Tapped \(what).", doing: "Tapping \(short)")
            }
            plan.actions[0].aimed = true
            plan.done += note
            plan.listed = listed
            if let target {
                plan.aim = Plan.Aim(label: target.label, type: target.type)
                if !target.enabled {
                    plan.done += " It is disabled, so nothing may have happened."
                }
            }
            // What is tapped, or the button behind it when it is only words or a picture drawn over one.
            let pressed = target.flatMap { Risk.holds(type: $0.type, label: $0.label) ? $0.label : nil }
            if let label = pressed ?? Risk.held(atX: x, y: y, among: screen?.elements ?? []) {
                plan.risk = "Tap “\(label)”"
                plan.riskLabel = label
            }
            return plan

        case "type":
            guard let text = input.text("text"), !text.isEmpty else {
                throw ToolFailure("type needs text.")
            }
            // Fewer are told apart before this, each to be a press of return that is looked at like any other.
            guard !text.contains(where: \.isNewline) else {
                throw ToolFailure("type takes up to \(longestRun) line breaks in one call. Type the rest in another.")
            }
            let enter = input.flag("enter")
            var plan = Plan(
                actions: enter ? [.type(text), .key("return")] : [.type(text)],
                done: "Typed \"\(text.clipped(to: 80))\"" + (enter ? " and pressed return." : "."),
                doing: "Typing “\(text.clipped(to: 30))”"
            )
            if enter {
                holdReturn(&plan, on: screen)
            }
            return plan

        case "press":
            let key = (input.text("key") ?? "").lowercased().replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: "-", with: "_")
            let times = min(max(input.int("times") ?? 1, 1), 100)
            let count = times == 1 ? "" : " \(times) times"
            switch key {
            case "return", "enter":
                // Each press is a step of its own, since what the key says can change from one to the next.
                guard times == 1 else {
                    throw ToolFailure("press takes return up to \(longestRun) times in one call.")
                }
                var plan = Plan(actions: [.key("return")], done: "Pressed return.", doing: "Pressing return")
                holdReturn(&plan, on: screen)
                return plan
            case "delete", "backspace":
                return Plan(actions: [.key("delete", count: times)], done: "Pressed delete\(count).", doing: "Deleting")
            case "tab", "space", "escape":
                return Plan(actions: [.key(key, count: times)], done: "Pressed \(key)\(count).", doing: "Pressing \(key)")
            case "home":
                return Plan(actions: [.button("home")], done: "Pressed the home button.", doing: "Going home", touches: false)
            case "volume_up", "volumeup":
                return Plan(actions: Array(repeating: .button("volumeUp"), count: min(times, 16)), done: "Turned the volume up\(count).", doing: "Volume up", touches: false)
            case "volume_down", "volumedown":
                return Plan(actions: Array(repeating: .button("volumeDown"), count: min(times, 16)), done: "Turned the volume down\(count).", doing: "Volume down", touches: false)
            default:
                throw ToolFailure("press knows return, delete, tab, space, home, volume_up and volume_down, not \"\(key)\".")
            }

        case "scroll":
            let direction = (input.text("direction") ?? "").lowercased()
            let width = screen?.screenWidth ?? 390
            let height = screen?.screenHeight ?? 844
            // More than one is that many drags, one after another.
            let amount = min(max(input.number("amount") ?? 0.8, 0.1), 5)
            let drags = Int(amount.rounded(.up))
            let each = amount / Double(drags)
            var middleX = width / 2
            var middleY = height / 2
            if let x = input.number("x"), let y = input.number("y") {
                middleX = min(max(x / scale, 24), width - 24)
                middleY = min(max(y / scale, 90), height - 110)
            }
            // A finger that starts at the very bottom goes home, and one at the left edge goes back.
            let from: (Double, Double)
            let to: (Double, Double)
            switch direction {
            case "down", "up":
                let reach = each * height * 0.8 / 2
                // The finger goes down inside what it is to move: below a bar at the top, above one at the
                // bottom, and above the keyboard when that is up. Where it lifts matters less.
                let highest = min(height * 0.26, middleY)
                let lowest = max(screen?.keyboard == true ? height * 0.5 : height - 110, middleY)
                if direction == "down" {
                    let start = min(middleY + reach, lowest)
                    from = (middleX, start)
                    to = (middleX, max(start - 2 * reach, 60))
                } else {
                    let start = max(middleY - reach, highest)
                    from = (middleX, start)
                    to = (middleX, min(start + 2 * reach, height - 60))
                }
            case "right", "left":
                let reach = each * width * 0.8 / 2
                let far = min(middleX + reach, width - 24)
                let near = max(middleX - reach, 24)
                from = (direction == "right" ? far : near, middleY)
                to = (direction == "right" ? near : far, middleY)
            default:
                throw ToolFailure("scroll needs a direction: down, up, left or right.")
            }
            // The finger is brought to rest before it lifts, so the page stops where it was put: flung, it
            // went on for more than as far again, and what it passed over was never seen.
            let drag = PilotAction.swipe(from: from, to: to, seconds: 0.22, hold: 0.06)
            return Plan(
                actions: Array(repeating: drag, count: drags),
                done: drags == 1 ? "Scrolled \(direction)." : "Scrolled \(direction) \(drags) times.",
                doing: "Scrolling \(direction)"
            )

        case "swipe":
            guard let x1 = input.number("x1"), let y1 = input.number("y1"), let x2 = input.number("x2"), let y2 = input.number("y2") else {
                throw ToolFailure("swipe needs x1, y1, x2 and y2.")
            }
            let seconds = min(max(input.number("seconds") ?? 0.3, 0.05), 5)
            let hold = input.number("hold").map { min(max($0, 0), 3) }
            var drag = PilotAction.swipe(from: (x1 / scale, y1 / scale), to: (x2 / scale, y2 / scale), seconds: seconds, hold: hold)
            drag.aimed = true
            return Plan(
                actions: [drag],
                done: "Swiped from (\(Int(x1)), \(Int(y1))) to (\(Int(x2)), \(Int(y2))).",
                doing: "Swiping"
            )

        case "open_app":
            guard let name = (input.text("name") ?? input.text("app"))?.trimmed, !name.isEmpty else {
                throw ToolFailure("open_app needs the app's name.")
            }
            guard let bundle = AppDirectory.bundle(for: name) else {
                throw ToolFailure(
                    "mind has no app listed as \"\(name)\". If it is installed, give its bundle identifier, "
                        + "or press home, swipe down on the middle of the Home Screen and type its name to search."
                )
            }
            let known = AppDirectory.name(for: bundle)
            return Plan(actions: [.openApp(bundle)], done: "Opened \(known).", doing: "Opening \(known)", touches: false, reportsNotes: true)

        case "open_url":
            guard var address = input.text("url")?.trimmed, !address.isEmpty else {
                throw ToolFailure("open_url needs a url.")
            }
            if !address.contains(":") {
                address = "https://" + address
            }
            address = address.replacingOccurrences(of: " ", with: "%20")
            guard let url = URL(string: address), let scheme = url.scheme?.lowercased() else {
                throw ToolFailure("\"\(address)\" is not an address that can be opened.")
            }
            var plan = Plan(actions: [.openURL(address)], done: "Opened \(address.clipped(to: 120)).", doing: "Opening \(url.host ?? scheme)", touches: false, reportsNotes: true)
            if ["tel", "telprompt", "facetime", "facetime-audio"].contains(scheme) {
                plan.risk = "Call \(address.drop { $0 != ":" }.dropFirst().trimmingCharacters(in: CharacterSet(charactersIn: "/")))"
                plan.riskLabel = address
            } else if let name = shortcut(runBy: address) {
                // Shortcuts runs it at once, and a shortcut can do anything at all.
                plan.risk = name.isEmpty ? "Run a shortcut" : "Run the shortcut “\(name.clipped(to: 60))”"
                plan.riskLabel = "shortcut " + (name.isEmpty ? address : name)
            }
            return plan

        case "wait":
            let seconds = min(max(input.number("seconds") ?? 1, 0), 15)
            return Plan(actions: [.wait(seconds)], done: seconds == 0 ? "Read the screen." : "Waited \(seconds.formatted()) s.", doing: "Waiting", touches: false)

        case "siri":
            guard let request = input.text("request")?.trimmed, !request.isEmpty else {
                throw ToolFailure("siri needs a request.")
            }
            var plan = Plan(actions: [.siri(request)], done: "Asked Siri: \(request.clipped(to: 120))", doing: "Asking Siri", touches: false)
            if Risk.siriWaits(request) {
                plan.risk = "Ask Siri: “\(request.clipped(to: 80))”"
                plan.riskLabel = "siri " + request
            }
            return plan

        default:
            throw ToolFailure("There is no tool called \(call.name).")
        }
    }

    /// Finds what a plan was aimed at on a screen that has changed since, and aims it there. Nil when the
    /// plan was aimed at a place and not a thing, or the thing is gone.
    static func retarget(_ plan: Plan, on screen: PilotObservation) -> Plan? {
        guard let aim = plan.aim, !aim.label.isEmpty, let first = plan.actions.first(where: { $0.aimed == true }),
              let x = first.x, let y = first.y
        else { return nil }
        let matches = (screen.elements ?? []).filter { $0.type == aim.type && $0.label == aim.label }
        guard let nearest = matches.min(by: { hypot($0.x - x, $0.y - y) < hypot($1.x - x, $1.y - y) }) else { return nil }
        var again = plan
        for index in again.actions.indices where again.actions[index].aimed == true {
            again.actions[index].x = nearest.x
            again.actions[index].y = nearest.y
            // Found by name on the screen as it is now, so it needs no second check.
            again.actions[index].aimed = nil
        }
        return again
    }

    /// A label as it is compared: without the quotes a model may copy from the list, and whatever its case.
    private static func plain(_ text: String) -> String {
        var words = text.trimmed
        // A model may copy the whole of an item's line, with the kind of thing in front: key "7".
        if let whole = try? #/[A-Za-z]+(?:-[A-Za-z]+)? "(.*)"/#.wholeMatch(in: words) {
            words = String(whole.1)
        }
        return words.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'“”‘’"))).lowercased()
    }

    /// What the signs on a keypad are called in the list, for a model that writes the sign and not its name.
    private static let signs: [String: Set<String>] = [
        "+": ["add", "plus"], "-": ["subtract", "minus"], "−": ["subtract", "minus"], "–": ["subtract", "minus"],
        "×": ["multiply", "times"], "x": ["multiply", "times"], "*": ["multiply", "times"],
        "÷": ["divide"], "/": ["divide"], "=": ["equals", "equal"], ".": ["point", "decimal", "decimal point"],
        "%": ["percent"], "±": ["change sign", "plus minus"], "+/-": ["change sign", "plus minus"],
        "⌫": ["delete", "backspace"], "ac": ["all clear"], "c": ["clear"],
    ]

    /// The items a label names: those that have it as theirs, or, where none does, the keys and buttons it
    /// is the sign for.
    private static func named(_ label: String, in elements: [PilotElement]) -> [Int] {
        let exact = elements.indices.filter { plain(elements[$0].label) == label }
        guard exact.isEmpty, let names = signs[label] else { return exact }
        // A sign is a key's before it is anything else's.
        let stood = elements.indices.filter { names.contains(plain(elements[$0].label)) }
        let keys = stood.filter { elements[$0].type == "key" }
        return keys.isEmpty ? stood.filter { elements[$0].type == "button" } : keys
    }

    /// The most presses one call may stand for.
    static let longestRun = 40

    /// The calls a call stands for, each planned, checked and asked about as if the model had made it by
    /// itself. A tap with several labels is that many taps one after another. Text with line breaks in it is
    /// typed a line at a time with a press of return between, and return pressed several times is that many
    /// presses: what the key says is looked at before each one, since it may send.
    static func parts(of call: ToolCall) -> [ToolCall] {
        guard call.problem == nil else { return [call] }
        let input = Input(json: call.input)
        switch call.name {
        case "tap":
            guard case .array(let labels)? = call.input["labels"], !labels.isEmpty else { return [call] }
            return labels.prefix(longestRun).map { ToolCall(id: call.id, name: call.name, input: ["label": $0]) }
        case "type":
            guard let text = input.text("text"), text.contains(where: \.isNewline) else { return [call] }
            let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
            guard lines.count <= longestRun + 1 else { return [call] }
            let enter = input.flag("enter")
            var parts: [ToolCall] = []
            for (index, line) in lines.enumerated() {
                let presses = enter || index < lines.count - 1
                if !line.isEmpty {
                    parts.append(ToolCall(id: call.id, name: "type", input: ["text": .string(line), "enter": .bool(presses)]))
                } else if presses {
                    parts.append(ToolCall(id: call.id, name: "press", input: ["key": "return"]))
                }
            }
            return parts
        case "press":
            guard ["return", "enter"].contains((input.text("key") ?? "").lowercased()), let times = input.int("times"),
                  times > 1, times <= longestRun
            else { return [call] }
            return Array(repeating: ToolCall(id: call.id, name: "press", input: ["key": "return"]), count: times)
        default:
            return [call]
        }
    }

    /// The name of the shortcut an address has Shortcuts run, empty when it gives none. Nil for an address
    /// that runs nothing.
    private static func shortcut(runBy address: String) -> String? {
        guard let parts = URLComponents(string: address), ["shortcuts", "workflow"].contains(parts.scheme?.lowercased() ?? ""),
              ((parts.host ?? "") + parts.path).lowercased().contains("run")
        else { return nil }
        return parts.queryItems?.first { $0.name.lowercased() == "name" }?.value ?? ""
    }

    /// Whether a label a model gave is this item's. An item with no words of its own cannot be checked.
    private static func agrees(_ element: PilotElement, with label: String) -> Bool {
        let own = plain(element.label)
        let value = plain(element.value ?? "")
        if own.isEmpty, value.isEmpty {
            return true
        }
        if label == own || label == value {
            return true
        }
        // A long label is often given in part. A short one, such as a digit, has to be the whole of it:
        // "4" is in many things that are not the key 4.
        return label.count >= 4 && own.count >= 4 && (own.contains(label) || label.contains(own))
    }

    /// The point a tap is for, in screen points, the listed item there when there is one, and what the model
    /// is told when the label it gave was followed in place of its number.
    private static func locate(_ input: Input, on screen: PilotObservation?, scale: Double) throws -> (Double, Double, PilotElement?, String, Bool) {
        let elements = screen?.elements ?? []
        var chosen = input.int("element")
        var note = ""
        let said = (input.text("label") ?? "").trimmed
        let label = plain(said)
        if !label.isEmpty, !elements.isEmpty, chosen != nil || input.number("x") == nil {
            // The label is the model's check on its own number. Now and then the number given is another
            // item's, most of all where the labels are numbers themselves, as on a keypad, and a tap on the
            // wrong thing cannot be taken back. Where the two disagree, the label is what was meant, as long
            // as one item alone has it. Otherwise nothing is tapped.
            let given = chosen.flatMap { elements.indices.contains($0 - 1) ? elements[$0 - 1] : nil }
            if given.map({ agrees($0, with: label) }) != true {
                let named = named(label, in: elements)
                if named.count == 1 {
                    if let chosen, let given {
                        note = " That is item \(named[0] + 1), which has the label given. Item \(chosen), the number given, is \(describe(given))."
                    }
                    chosen = named[0] + 1
                } else {
                    let found = named.isEmpty
                        ? "no item in the list has that label"
                        : "items \(named.map { String($0 + 1) }.joined(separator: ", ")) all have that label"
                    if let chosen, let given {
                        throw ToolFailure("Nothing was tapped: item \(chosen) is \(describe(given)), not \"\(said)\", and \(found). Give the number of the one you mean.")
                    }
                    if chosen == nil {
                        throw ToolFailure("Nothing was tapped: \(found), \"\(said)\". Give the number of the one you mean.")
                    }
                    // A number the list does not have is answered below.
                }
            }
        }
        if let number = chosen {
            guard !elements.isEmpty else {
                throw ToolFailure("There is no screen list to take item \(number) from. Give x and y, or use wait with 0 seconds to read the screen.")
            }
            guard elements.indices.contains(number - 1) else {
                throw ToolFailure("The list has items 1 to \(elements.count). There is no item \(number).")
            }
            let element = elements[number - 1]
            if element.covered == true {
                throw ToolFailure(
                    "\(describe(element)) has something over its middle, such as the keyboard or a bar, so a tap there would press that instead. "
                        + "Scroll it into the clear, or close what covers it, and then tap it."
                )
            }
            return (element.x, element.y, element, note, true)
        }
        guard let x = input.number("x"), let y = input.number("y") else {
            throw ToolFailure("tap needs element, or both x and y.")
        }
        let pointX = x / scale
        let pointY = y / scale
        if let screen, pointX < -1 || pointY < -1 || pointX > screen.screenWidth + 1 || pointY > screen.screenHeight + 1 {
            throw ToolFailure(
                "(\(Int(x)), \(Int(y))) is off the screen, which is \(Int(screen.screenWidth * scale)) by \(Int(screen.screenHeight * scale)) pixels."
            )
        }
        let under = elements.filter { abs($0.x - pointX) <= $0.width / 2 && abs($0.y - pointY) <= $0.height / 2 }
        return (pointX, pointY, under.min { $0.width * $0.height < $1.width * $1.height }, "", false)
    }

    private static func describe(_ element: PilotElement) -> String {
        element.label.isEmpty ? "the \(element.type)" : "\(element.type) \"\(element.label)\""
    }

    /// Pressing return is asked about first when the screen the model saw had a return key that sends.
    private static func holdReturn(_ plan: inout Plan, on screen: PilotObservation?) {
        guard let screen, screen.keyboard, let key = screen.returnKey, Risk.holdsReturnKey(key) else { return }
        plan.risk = "Press “\(key)” on the keyboard"
        plan.riskLabel = key
    }

    /// Reads a call's input the way models write it, which is not always the way the schema says.
    private struct Input {
        let json: JSON

        func number(_ key: String) -> Double? {
            guard let value = json[key] else { return nil }
            return value.double ?? value.string.flatMap { Double($0.trimmed) }
        }

        func int(_ key: String) -> Int? {
            guard let value = number(key), value == value.rounded(), abs(value) < 1e9 else { return nil }
            return Int(value)
        }

        func text(_ key: String) -> String? {
            guard let value = json[key] else { return nil }
            if case .number(let digits) = value {
                return digits
            }
            return value.string
        }

        func flag(_ key: String) -> Bool {
            guard let value = json[key] else { return false }
            return value.bool ?? (value.string?.lowercased() == "true")
        }
    }
}

extension Plan {
    /// Whether any of it was aimed at the screen as the model saw it.
    var isAimed: Bool {
        actions.contains { $0.aimed == true }
    }

    /// Whether it is one plain press on one of an app's own keys, as on a calculator or a dial pad.
    var pressesKey: Bool {
        risk == nil && aim?.type == "key" && actions.count == 1 && actions[0].kind == .tap
    }
}

extension PilotAction {
    /// Whether a careful run of it looks at what it is about to press.
    var canBeHeld: Bool {
        switch kind {
        case .tap, .doubleTap, .longPress: true
        case .key: text == "return" || text == "enter"
        default: false
        }
    }
}

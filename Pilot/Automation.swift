import UIKit
import XCTest

/// The Pilot's hands. Touches and typing go straight to the test daemon as event
/// records, which is several times quicker than XCUIElement's own tap(): no
/// element is looked up and nothing waits for the app to go idle. A touch comes
/// back as the finger lifts, and the screen is watched while the daemon makes up
/// its mind that it was delivered.
/// A careful action stopped short of a control with this label.
struct Held: Error {
    var label: String
}

enum Automation {
    /// The last failure XCTest reported, for the answer to the call that caused it.
    static var lastIssue: String?
    /// The way the screen was turned when it was last looked at. Touches are given in it.
    static var orientation: UIInterfaceOrientation = .portrait

    private static let keys: [String: String] = [
        "return": "\n", "enter": "\n", "delete": "\u{8}", "backspace": "\u{8}",
        "tab": "\t", "space": " ", "escape": "\u{1B}",
    ]

    /// Characters a second. Faster than this and some web pages drop letters.
    private static let typingSpeed = UInt(Pilot.environment["MIND_PILOT_TYPING_SPEED"] ?? "") ?? 60

    /// Set when an action found its work already done, so the screen is not given time to answer it.
    private static var alreadyDone = false

    /// Milliseconds spent looking under the finger before careful taps, since it was last set to nothing.
    static var lookingFirst = 0.0

    /// Whether mind said its own window was the one showing when it asked for the action about to run.
    /// It holds for the first action of a request only: after that, something else may be in front.
    static var askerInFront = false

    static func perform(_ action: PilotAction) throws -> String {
        alreadyDone = false
        defer { askerInFront = false }
        // A touch comes back as the finger lifts, before the daemon has said it was delivered. What the
        // action before still owes is heard out before anything more is done.
        try MDPilotPrivate.waitUntilDelivered()
        switch action.kind {
        case .tap:
            let point = try point(action.x, action.y)
            try lookFirst(action, at: point)
            try touch([(point, 0), (point, 0.05)])
            return "Tapped \(describe(point))."
        case .doubleTap:
            let point = try point(action.x, action.y)
            try lookFirst(action, at: point)
            try touch([(point, 0), (point, 0.04)])
            try MDPilotPrivate.waitUntilDelivered()
            Thread.sleep(forTimeInterval: 0.06)
            try touch([(point, 0), (point, 0.04)])
            return "Double-tapped \(describe(point))."
        case .longPress:
            let point = try point(action.x, action.y)
            let seconds = min(max(action.duration ?? 0.8, 0.3), 10)
            try lookFirst(action, at: point)
            try touch([(point, 0), (point, seconds)])
            return "Pressed \(describe(point)) for \(seconds) s."
        case .swipe:
            let from = try point(action.x, action.y)
            let to = try point(action.x2, action.y2)
            let seconds = min(max(action.duration ?? 0.18, 0.05), 10)
            // With a rest at its end the finger puts down what it drags. With none it lets go at speed.
            let way: [Stroke.Step]
            if let hold = action.hold, hold > 0 {
                way = Stroke.placing(from: (from.x, from.y), to: (to.x, to.y), seconds: seconds, rest: min(hold, 5))
            } else {
                way = Stroke.flinging(from: (from.x, from.y), to: (to.x, to.y), seconds: seconds)
            }
            try touch(way.map { (CGPoint(x: $0.x, y: $0.y), $0.time) })
            return "Swiped \(describe(from)) to \(describe(to))."
        case .type:
            guard let text = action.text, !text.isEmpty else {
                throw PilotError("There is nothing to type.")
            }
            // Typed, a line break is the return key pressed, and nobody has looked at what that key says.
            guard !text.contains(where: \.isNewline) else {
                throw PilotError("A line break is a press of return. Ask for the key.")
            }
            try MDPilotPrivate.type(text, speed: typingSpeed)
            return "Typed \(text.count) characters."
        case .key:
            let name = (action.text ?? "").lowercased()
            guard let key = keys[name] else {
                throw PilotError("\"\(name)\" is not a key. Use \(keys.keys.sorted().joined(separator: ", ")).")
            }
            let count = min(max(action.count ?? 1, 1), 300)
            if action.careful == true, key == "\n", let label = Observer.heldReturnKey() {
                throw Held(label: label)
            }
            try MDPilotPrivate.type(String(repeating: key, count: count), speed: typingSpeed)
            return count == 1 ? "Pressed \(name)." : "Pressed \(name) \(count) times."
        case .button:
            return try press((action.text ?? "").lowercased())
        case .openApp:
            guard let identifier = action.text, !identifier.isEmpty else {
                throw PilotError("Which app? Give its bundle identifier.")
            }
            return try open(app: identifier)
        case .openURL:
            guard let text = action.text, let url = URL(string: text), url.scheme != nil else {
                throw PilotError("That is not a URL with a scheme.")
            }
            let front = Observer.frontBundleIdentifier()
            try MDPilotPrivate.open(url, timeout: 10)
            // Whichever app takes the address needs a moment to come forward.
            let deadline = Date().addingTimeInterval(4)
            while Observer.frontBundleIdentifier() == front, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            return "Opened \(text) in \(Observer.frontBundleIdentifier() ?? "an app")."
        case .siri:
            guard let text = action.text, !text.isEmpty else {
                throw PilotError("There is nothing to ask Siri.")
            }
            #if targetEnvironment(simulator)
            throw PilotError("Siri cannot be asked in the simulator.")
            #else
            // Asked through the test daemon and not through XCUISiriService: that goes on to wait a minute for
            // Siri's window to say it is ready, which on iOS 27 it never does, and the Pilot can do nothing
            // else in that minute, not even say that it is there.
            let began = Date()
            do {
                try MDPilotPrivate.askSiri(text, timeout: 8)
            } catch {
                Pilot.jotter?("asking Siri failed after \(String(format: "%.1f", Date().timeIntervalSince(began))) s: \(error.localizedDescription)")
                throw PilotError("Siri could not be asked. (\(error.localizedDescription))")
            }
            Pilot.jotter?("asked Siri in \(String(format: "%.1f", Date().timeIntervalSince(began))) s")
            return "Asked Siri: \(text)"
            #endif
        case .wait:
            let seconds = min(max(action.duration ?? 1, 0), 30)
            Thread.sleep(forTimeInterval: seconds)
            return "Waited \(seconds) s."
        }
    }

    /// How long to give the screen after an action, in seconds: floor is the least before it may be called
    /// still, patience how long to wait for it to start changing at all, and quiet how long it must hold
    /// still after only a small change, which is often the first sign of a larger one.
    ///
    /// A touch is timed from when the finger lifts, and not from when the daemon says it was delivered, a
    /// fifth of a second later. Its patience has that fifth added, so that an app slow to answer is given
    /// as long as it ever was.
    static func pacing(after action: PilotAction) -> (floor: Double, patience: Double, quiet: Double) {
        if alreadyDone {
            return (0, 0.1, 0.12)
        }
        if action.brisk == true, action.kind == .tap {
            return (0.06, 0, 0)
        }
        return switch action.kind {
        case .tap, .doubleTap, .longPress: (0.1, 0.8, 0.35)
        case .swipe: (0.15, 0.6, 0.12)
        case .type, .key: (0.03, 0.25, 0.3)
        case .button, .openApp, .openURL: (0.2, 1.0, 0.35)
        case .siri: (1.0, 2.5, 0.5)
        case .wait: (0, 0, 0.12)
        }
    }

    /// A careful tap or press does not land on a control that sends, spends or destroys.
    private static func lookFirst(_ action: PilotAction, at point: CGPoint) throws {
        guard action.careful == true else { return }
        let start = Date()
        defer { lookingFirst += Date().timeIntervalSince(start) * 1000 }
        if let label = Observer.held(at: point) {
            throw Held(label: label)
        }
    }

    private static func touch(_ path: [(CGPoint, Double)]) throws {
        try MDPilotPrivate.touch(
            paths: [path.map { NSValue(cgPoint: $0.0) }],
            offsets: [path.map { NSNumber(value: $0.1) }],
            orientation: orientation
        )
    }

    private static func press(_ name: String) throws -> String {
        var button: XCUIDevice.Button?
        switch name {
        case "home": button = .home
        #if !targetEnvironment(simulator)
        case "volumeup", "volume-up", "volume_up": button = .volumeUp
        case "volumedown", "volume-down", "volume_down": button = .volumeDown
        #endif
        default: break
        }
        guard let button else {
            throw PilotError("\"\(name)\" is not a button the Pilot can press. Use home, volumeUp or volumeDown.")
        }
        try MDPilotPrivate.attempt { XCUIDevice.shared.press(button) }
        return "Pressed \(name)."
    }

    private static func open(app identifier: String) throws -> String {
        // For a moment after one app has taken over from another, the phone still names the one that left as
        // the app in front. When mind says its own window is the one showing, mind is who took over,
        // and the app asked for is not in front whatever the phone says: it was, and is on its way out.
        let tookOver = askerInFront && identifier != Pilot.appIdentifier
        let named = Observer.frontBundleIdentifier() == identifier
        if named, !tookOver {
            alreadyDone = true
            return "\(identifier) is already in front."
        }
        do {
            try MDPilotPrivate.launch(identifier, timeout: 12)
        } catch {
            throw PilotError("\(identifier) could not be opened. It may not be installed. (\(error.localizedDescription))")
        }
        // The daemon answers when the launch is under way; the app is in front a little later.
        let deadline = Date().addingTimeInterval(5)
        // An app the phone named while it was leaving has to be seen to give way before its name means that
        // it is back, or to keep its name for so long that it cannot have left.
        var gaveWay = !named
        let patience = Date().addingTimeInterval(1.5)
        var gaveWayAt: Date?
        var askedAgain = false
        while Date() < deadline {
            if Observer.frontBundleIdentifier() == identifier {
                if gaveWay || Date() >= patience {
                    return "Opened \(identifier)."
                }
            } else {
                if named, !gaveWay {
                    gaveWay = true
                    gaveWayAt = Date()
                }
                // Asked for while it was leaving, the app may not have been brought back at all.
                if let gaveWayAt, !askedAgain, Date().timeIntervalSince(gaveWayAt) > 0.6 {
                    askedAgain = true
                    try? MDPilotPrivate.launch(identifier, timeout: 12)
                }
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        let front = Observer.frontBundleIdentifier()
        if front == "com.apple.springboard" {
            // An alert from iOS over the app counts as the Home Screen's, so the app may well have opened.
            return "Asked for \(identifier). iOS itself is in front: the Home Screen, or something of its own over the app. Look at the screen."
        }
        return "Asked for \(identifier), but \(front ?? "another app") is in front."
    }

    private static func point(_ x: Double?, _ y: Double?) throws -> CGPoint {
        guard let x, let y, x.isFinite, y.isFinite else {
            throw PilotError("A point needs x and y.")
        }
        return CGPoint(x: x, y: y)
    }

    private static func describe(_ point: CGPoint) -> String {
        "(\(Int(point.x.rounded())), \(Int(point.y.rounded())))"
    }
}

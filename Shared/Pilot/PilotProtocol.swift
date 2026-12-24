import Foundation

/// What the app and the Pilot say to each other. This file is compiled into both.
///
/// The Pilot is a UI-test runner that stays alive on the phone and serves these
/// calls on the loopback interface. Every coordinate is in screen points, in the
/// orientation the screen is showing.
enum PilotWire {
    static let port: UInt16 = 28417
    /// A page in a browser cannot send this header without a preflight, and the Pilot answers none.
    static let header = "X-Mind-Pilot"
    /// Carries the key mind made when it started. See Pilot.knows(_:) for what it is checked against.
    static let keyHeader = "X-Mind-Key"
    /// What the identifier of the mark in mind's window begins with. The key follows it.
    static let keyMark = "mind.key."
    static let version = 1
}

struct PilotStatus: Codable, Sendable, Equatable {
    var version: Int
    var session: String
    var deviceName: String
    var system: String
    var simulator: Bool
    var screenWidth: Double
    var screenHeight: Double
    var screenScale: Double
    var uptime: Double
    /// How many seconds the Pilot has been at the request it has in hand. Nil when it has none.
    var busy: Double? = nil
}

struct PilotElement: Codable, Sendable, Equatable {
    var type: String
    var label: String
    var value: String?
    /// The middle of the element.
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var enabled: Bool
    var selected: Bool
    var focused: Bool
    /// True when something else lies over its middle, so that a tap there would press that other thing.
    var covered: Bool?
}

struct PilotObservation: Codable, Sendable {
    /// The bundle identifier of the app in front, or "" when it is not known.
    var app: String
    var screenWidth: Double
    var screenHeight: Double
    var landscape: Bool
    var keyboard: Bool
    /// What the keyboard's return key says, such as "Search" or "Send", when the keyboard is up.
    var returnKey: String?
    /// False when the actions left the screen as it was. Nil when nothing was done first.
    var changed: Bool?
    /// True when the screen had not come to rest when this was taken: something on it moves without end, as a
    /// video does, or says it is still at work. Nil otherwise.
    var moving: Bool? = nil
    var elements: [PilotElement]?
    /// A JPEG in base64, imageWidth by imageHeight pixels.
    var image: String?
    var imageWidth: Int?
    var imageHeight: Int?
    /// Milliseconds each part took.
    var timings: [String: Double]
}

struct PilotAction: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable {
        case tap, doubleTap, longPress, swipe, type, key, button, openApp, openURL, siri, wait
    }

    var kind: Kind
    var x: Double?
    var y: Double?
    var x2: Double?
    var y2: Double?
    /// Seconds: how long a press is held, a swipe takes, or a wait lasts.
    var duration: Double?
    /// Seconds a swipe rests at its end before the finger lifts, for a drag that must not fling.
    var hold: Double?
    /// The text to type, a key or button name, a bundle identifier, a URL, or what to ask Siri.
    var text: String?
    var count: Int?
    /// A careful tap, or a careful press of return, looks at what it is about to press. When that says Send,
    /// Pay, Delete or the like it is not pressed, and the answer names it in held.
    var careful: Bool?
    /// Aimed at something on the screen as the asker last saw it. If the screen has changed a great deal
    /// since then it is not carried out, and the answer says so in moved.
    var aimed: Bool?
    /// A press on one of an app's own keys, as on a calculator or a dial pad, with another to follow. The
    /// screen is not waited on to settle before the next: keys stay where they are while they are pressed.
    var brisk: Bool?

    static func tap(_ x: Double, _ y: Double) -> PilotAction { PilotAction(kind: .tap, x: x, y: y) }
    static func doubleTap(_ x: Double, _ y: Double) -> PilotAction { PilotAction(kind: .doubleTap, x: x, y: y) }
    static func longPress(_ x: Double, _ y: Double, seconds: Double = 0.8) -> PilotAction {
        PilotAction(kind: .longPress, x: x, y: y, duration: seconds)
    }
    static func swipe(from: (Double, Double), to: (Double, Double), seconds: Double = 0.18, hold: Double? = nil) -> PilotAction {
        PilotAction(kind: .swipe, x: from.0, y: from.1, x2: to.0, y2: to.1, duration: seconds, hold: hold)
    }
    static func type(_ text: String) -> PilotAction { PilotAction(kind: .type, text: text) }
    static func key(_ name: String, count: Int = 1) -> PilotAction { PilotAction(kind: .key, text: name, count: count) }
    static func button(_ name: String) -> PilotAction { PilotAction(kind: .button, text: name) }
    static func openApp(_ bundleIdentifier: String) -> PilotAction { PilotAction(kind: .openApp, text: bundleIdentifier) }
    static func openURL(_ url: String) -> PilotAction { PilotAction(kind: .openURL, text: url) }
    static func siri(_ request: String) -> PilotAction { PilotAction(kind: .siri, text: request) }
    static func wait(_ seconds: Double) -> PilotAction { PilotAction(kind: .wait, duration: seconds) }
}

struct PilotObserveOptions: Codable, Sendable, Equatable {
    var screenshot: Bool = true
    /// Image pixels for each screen point. At 1 a coordinate in the picture is a coordinate on the screen.
    var imageScale: Double = 1
    var quality: Double = 0.6
    var elements: Bool = true
    var maxElements: Int = 90
    /// Wait for the screen to stop moving after the actions, up to settleMaxMs.
    var settle: Bool = true
    var settleMaxMs: Int = 1200
}

struct PilotRequest: Codable, Sendable {
    var actions: [PilotAction] = []
    var observe: PilotObserveOptions?
    /// True when the asker's own window is what the phone shows as it asks. For a moment after one app has
    /// taken over from another, the phone still names the one that left as the app in front. An asker that
    /// is the one that took over knows better, and says so here.
    var askerInFront: Bool?
}

struct PilotResponse: Codable, Sendable {
    var ok: Bool
    var error: String?
    /// One line for each action that ran.
    var notes: [String]
    /// The label of the control a careful action stopped at, when that is why the request failed.
    var held: String?
    /// True when an aimed action was not carried out because the screen was no longer as the asker saw it.
    var moved: Bool?
    var observation: PilotObservation?
    var ms: Double
    /// Milliseconds spent on each part of the actions, for finding what is slow.
    var laps: [String: Double]?
}

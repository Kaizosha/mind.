import Foundation

/// Words on a control that mean pressing it sends, spends or destroys something. The app and the Pilot both
/// read them, so a tap is held for the person's say-so whichever of the two notices first.
enum Risk {
    static let words: Set<String> = [
        "send", "post", "publish", "tweet", "delete", "erase", "pay", "buy", "purchase", "checkout", "subscribe",
        "donate", "transfer", "confirm", "submit", "call", "unsend", "uninstall", "withdraw", "deposit", "sell",
        "wipe", "discard", "reset",
    ]

    static let phrases = [
        "sign out", "log out", "place order", "complete order", "check out", "order now", "book now", "reserve now",
        "clear all", "erase all", "empty trash", "remove account", "reset all", "factory reset", "turn off find my",
    ]

    /// Words that may stand between the words of a phrase and change nothing: a shop's button says
    /// "Place your order", and it places the order.
    static let fillers: Set<String> = ["your", "my", "the", "this"]

    /// The kinds of thing a touch goes through to whatever is behind them. Words and a picture take no touch,
    /// and neither does a thing that has a name and no kind.
    static let seeThrough: Set<String> = ["text", "image", "item"]

    /// What the return key says when pressing it does more than end a line.
    static let returnKeys: Set<String> = ["send", "post", "publish", "tweet", "pay", "buy", "call", "emergency call"]

    /// The kinds of thing on screen that do something when tapped. A line of text that says "Delete" does not.
    static let passive: Set<String> = [
        "text", "image", "field", "secure-field", "search-field", "text-area", "nav-bar", "page-dots", "slider",
        "picker", "wheel", "date-picker", "alert", "sheet",
    ]

    /// The phrases a label has in it, as it is written or once the words that change nothing are left out.
    private static func phrases(in lowered: String, said: [String]) -> [String] {
        let plain = " " + said.filter { !fillers.contains($0) }.joined(separator: " ") + " "
        return phrases.filter { lowered.contains($0) || plain.contains(" " + $0 + " ") }
    }

    /// The word or phrase in a label that calls for asking first, or nil.
    static func word(in label: String) -> String? {
        let lowered = label.lowercased()
        let said = lowered.split(whereSeparator: { !$0.isLetter }).map(String.init)
        return phrases(in: lowered, said: said).first ?? said.first { words.contains($0) }
    }

    /// Whether tapping a thing of this kind with this label should wait for the person.
    static func holds(type: String, label: String) -> Bool {
        if type == "key" {
            // On a keypad, Delete takes back one figure. Only a key that sends or spends is asked about.
            return holdsReturnKey(label)
        }
        return !passive.contains(type) && word(in: label) != nil
    }

    static func holdsReturnKey(_ label: String) -> Bool {
        returnKeys.contains(label.lowercased().trimmingCharacters(in: .whitespaces))
    }

    /// The label of what a touch at a point would press, when pressing it should wait for the person. The
    /// smallest thing under the finger is the one it presses. Words or a picture drawn over a button do not
    /// keep the touch from it, so behind those the next smallest is looked at as well.
    static func held(atX x: Double, y: Double, among elements: [PilotElement]) -> String? {
        var under: [PilotElement] = []
        for element in elements where abs(element.x - x) <= element.width / 2 && abs(element.y - y) <= element.height / 2 {
            under.append(element)
        }
        under.sort { (first: PilotElement, second: PilotElement) in first.width * first.height < second.width * second.height }
        for element in under {
            if holds(type: element.type, label: element.label) {
                return element.label
            }
            guard seeThrough.contains(element.type) else { return nil }
        }
        return nil
    }

    /// What a step that is held does, as far as its label tells. It decides how the question about it is
    /// drawn: a step that costs money, or something that was kept, is asked about in red.
    enum Weight: String, Codable, Sendable, CaseIterable {
        /// Something goes out: a message, a post, a call, a form.
        case sends
        /// Money moves.
        case spends
        /// Something is deleted, reset or signed out of.
        case destroys

        /// Whether allowing it costs what does not come back: money, or what was kept.
        var costs: Bool { self != .sends }
    }

    /// The words and phrases above that move money.
    static let spending: Set<String> = [
        "pay", "buy", "purchase", "checkout", "subscribe", "donate", "transfer", "withdraw", "deposit", "sell",
        "place order", "complete order", "check out", "order now", "book now", "reserve now",
    ]

    /// The words and phrases above that take away something that was kept.
    static let destroying: Set<String> = [
        "delete", "erase", "uninstall", "wipe", "discard", "reset", "sign out", "log out", "clear all", "erase all",
        "empty trash", "remove account", "reset all", "factory reset", "turn off find my",
    ]

    /// What the step this label names does. Of several things it says, the heaviest counts: a button that
    /// says Send and Delete destroys. A label with none of the words in it only sends.
    static func weight(of label: String) -> Weight {
        let lowered = label.lowercased()
        let said = lowered.split(whereSeparator: { !$0.isLetter }).map(String.init)
        var found = Set(said)
        found.formUnion(phrases(in: lowered, said: said))
        if !found.isDisjoint(with: destroying) {
            return .destroys
        }
        return found.isDisjoint(with: spending) ? .sends : .spends
    }

    // MARK: What Siri is asked

    /// How a request to Siri begins when it is for one of the things Siri is offered for: a timer, an alarm,
    /// a switch, music, a reminder. None of those sends, spends or destroys.
    static let siriBegins: Set<String> = [
        "set", "turn", "switch", "toggle", "enable", "disable", "start", "stop", "pause", "resume", "play", "skip",
        "next", "previous", "shuffle", "repeat", "mute", "unmute", "raise", "lower", "increase", "decrease", "remind",
        "add", "wake", "snooze", "open", "show", "find", "flashlight", "timer", "alarm", "volume", "brightness",
    ]

    /// Words by which Siri sends, calls, spends, takes away or lets someone in, over and above the words on
    /// a button.
    static let siriActs: Set<String> = [
        "text", "message", "imessage", "sms", "email", "facetime", "tell", "reply", "dial", "whatsapp", "announce",
        "intercom", "share", "invite", "order", "book", "reserve", "venmo", "remove", "clear", "cancel", "unlock",
        "disarm", "garage", "door", "shortcut",
    ]

    /// What is said to Siri before the request itself.
    private static let siriGreetings: Set<String> = ["please", "hey", "ok", "okay", "siri"]

    /// A word as it may have been before an ending was put on it: "texting" and "texts" are "text".
    private static func roots(of word: String) -> [String] {
        var roots = [word]
        for ending in ["ing", "ed", "s", "d"] where word.count > ending.count + 2 && word.hasSuffix(ending) {
            let root = String(word.dropLast(ending.count))
            roots.append(root)
            guard ending == "ing" || ending == "ed" else { continue }
            // "sharing" is "share", and "running" is "run".
            roots.append(root + "e")
            if root.last == root.dropLast().last {
                roots.append(String(root.dropLast()))
            }
        }
        return roots
    }

    /// Whether a request to Siri waits for the person. Siri acts on what it is told, with no button for
    /// anyone to look at first, so this is the other way about from a tap: a request goes ahead only when it
    /// begins as the things Siri is offered for begin, and has none of the words that send, call, spend,
    /// destroy or let someone in. Anything else waits, since nobody can tell what Siri will make of it.
    static func siriWaits(_ request: String) -> Bool {
        if word(in: request) != nil {
            return true
        }
        let said = request.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
            .drop { siriGreetings.contains($0) }
        guard let first = said.first, siriBegins.contains(first) else { return true }
        return said.contains { roots(of: $0).contains { words.contains($0) || siriActs.contains($0) } }
    }
}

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
        "sign out", "log out", "place order", "check out", "order now", "book now", "reserve now", "clear all",
        "erase all", "empty trash", "remove account", "reset all", "factory reset", "turn off find my",
    ]

    /// What the return key says when pressing it does more than end a line.
    static let returnKeys: Set<String> = ["send", "post", "publish", "tweet", "pay", "buy", "call", "emergency call"]

    /// The kinds of thing on screen that do something when tapped. A line of text that says "Delete" does not.
    static let passive: Set<String> = [
        "text", "image", "field", "secure-field", "search-field", "text-area", "nav-bar", "page-dots", "slider",
        "picker", "wheel", "date-picker", "alert", "sheet",
    ]

    /// The word or phrase in a label that calls for asking first, or nil.
    static func word(in label: String) -> String? {
        let lowered = label.lowercased()
        if let phrase = phrases.first(where: { lowered.contains($0) }) {
            return phrase
        }
        return lowered.split(whereSeparator: { !$0.isLetter }).map(String.init).first { words.contains($0) }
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
}

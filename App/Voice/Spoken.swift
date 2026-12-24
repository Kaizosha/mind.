import Foundation

/// What something the person said aloud comes to. Most of it is for the model. A few words are acted on at
/// once, with no model asked: the ones that stop the work, and the ones that end the listening.
enum Spoken: Equatable {
    /// Stop what is being done.
    case halt
    /// Enough for now: rest, with the microphone open, until called by name.
    case sleep
    /// Close the microphone.
    case close
    /// Something to do, or something to add to what is being done.
    case request(String)

    private static let halting: Set<String> = [
        "stop", "stop it", "stop that", "stop now", "stop stop", "please stop", "stop please", "cancel", "cancel that",
        "cancel it", "never mind", "nevermind", "hold on", "halt", "abort", "that's enough", "thats enough", "enough",
        "mind stop", "stop mind", "wait stop", "no stop",
    ]

    /// Said to a step that is waiting to be allowed, these refuse it. A yes is never taken by voice:
    /// allowing something that sends, pays or deletes is done by hand.
    private static let refusing: Set<String> = [
        "no", "no no", "nope", "don't", "dont", "do not", "don't allow", "dont allow", "do not allow", "no don't",
        "no dont", "don't do that", "dont do that", "don't do it", "dont do it",
    ]

    private static let closing: Set<String> = [
        "stop listening", "turn off the microphone", "turn the microphone off", "microphone off", "mic off",
        "close the microphone", "turn off the mic", "turn the mic off", "close the mic",
    ]

    private static let sleeping: Set<String> = [
        "go to sleep", "goodbye", "good bye", "bye", "bye bye", "that's all", "thats all",
        "that is all", "thanks that's all", "thanks thats all", "thank you that's all", "thank you thats all",
        "that's all thanks", "thats all thanks", "that's all thank you", "thats all thank you", "we're done",
        "were done", "i'm done", "im done",
    ]

    /// The words without their capitals and punctuation, the way the lists above are written.
    static func plain(_ words: String) -> String {
        let kept = words.lowercased().replacingOccurrences(of: "’", with: "'").map { character -> Character in
            character.isLetter || character.isNumber || character == "'" ? character : " "
        }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// What the words come to, once the person has paused after them. asking says that a step is waiting
    /// to be allowed.
    static func meaning(of words: String, asking: Bool = false) -> Spoken {
        var said = plain(words)
        if let rest = Name.calls(words) {
            // "Mind, stop" is "stop".
            said = plain(rest)
        }
        if closing.contains(said) {
            return .close
        }
        if sleeping.contains(said) {
            return .sleep
        }
        // Also when nothing is being done: there is nothing in "stop" for a model to act on.
        if halting.contains(said) || (asking && refusing.contains(said)) {
            return .halt
        }
        return .request(words.trimmed)
    }

    /// Whether words that are still being said already mean stop. Only while there is work to stop: at
    /// rest, "stop" may be the start of something longer, such as "stop the timer".
    static func stopsAtOnce(_ words: String, working: Bool) -> Bool {
        working && halts(words)
    }

    /// Whether the words are among those that stop the work, with or without mind's name on them.
    static func halts(_ words: String) -> Bool {
        if halting.contains(plain(words)) {
            return true
        }
        guard let rest = Name.calls(words, settled: false) else { return false }
        return halting.contains(plain(rest))
    }
}

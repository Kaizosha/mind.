import Foundation

/// The name mind answers to when it is resting: with the microphone open and nothing taken of what it
/// hears until someone speaks to it.
///
/// The name is an everyday word, so it counts only where a person would put a name. "Mind, open Maps" calls
/// it, and so does "hey mind" wherever it falls. "Never mind", "I don't mind" and "mind you" do not.
enum Name {
    /// How the recognizer writes the name when it is said.
    private static let spellings: Set<String> = ["mind", "mined"]

    /// Said to call someone, before their name. After one of these the name is a call wherever it falls.
    private static let hails: Set<String> = ["hey", "hi", "hello", "yo"]

    /// Said before the name without being part of what is asked.
    private static let fillers: Set<String> = [
        "ok", "okay", "oh", "um", "uh", "so", "and", "now", "well", "alright", "right",
    ]

    /// What makes an everyday phrase of the word when it comes next: "mind you", "mind if I", "mind the gap".
    private static let idioms: Set<String> = [
        "you", "if", "your", "the", "that", "out", "over", "it", "me", "him", "her", "them", "us", "games",
        "reading", "blowing", "boggling", "numbing", "control", "body",
    ]

    /// Given to the recognizer, so that it is readier to hear the name than a word that sounds like it.
    static let hints = ["mind", "Hey mind", "OK mind"]

    /// What was said besides the name, when the words are spoken to mind. Nil when they are not.
    ///
    /// The name counts at the very start, after a word such as "ok" at most, and anywhere straight after
    /// "hey". What was said before it is left out. settled says the person has finished: while they are
    /// still speaking, the bare word at the start is not yet a call, since "mind you" may be on its way.
    static func calls(_ words: String, settled: Bool = true) -> String? {
        let tokens = words.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
        // Each plain word, with the token it came from: "Mind-blowing," is two words from one token.
        var plain: [(word: String, token: Int)] = []
        for (index, token) in tokens.enumerated() {
            for word in Spoken.plain(token).split(separator: " ") {
                plain.append((String(word), index))
            }
        }
        guard !plain.isEmpty else { return nil }

        /// What follows the name at this place, when the name there is a call. hailed says "hey" came before it.
        func rest(after name: Int, hailed: Bool) -> String? {
            if !hailed {
                if name + 1 < plain.count {
                    guard !idioms.contains(plain[name + 1].word) else { return nil }
                } else if !settled {
                    return nil
                }
            }
            let following = tokens.dropFirst(plain[name].token + 1).joined(separator: " ")
            return following.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?-–—"))
        }

        var lead = 0
        while lead < plain.count, lead < 2, fillers.contains(plain[lead].word) || hails.contains(plain[lead].word) {
            lead += 1
        }
        if lead < plain.count, spellings.contains(plain[lead].word) {
            let hailed = lead > 0 && hails.contains(plain[lead - 1].word)
            if let rest = rest(after: lead, hailed: hailed) {
                return rest
            }
        }
        for place in plain.indices.dropFirst() where spellings.contains(plain[place].word) && hails.contains(plain[place - 1].word) {
            return rest(after: place, hailed: true)
        }
        return nil
    }
}

/// Whether what the microphone hears is taken, while it stays open for as long as the person likes.
///
/// An open microphone hears the room: a television, people talking to each other. So after a quiet spell
/// mind rests, and takes only what is said to it by name. While it is at work, speaking, or lately
/// spoken to, it is awake and takes everything.
struct Attention: Equatable {
    /// What happens once nothing has been said for a while.
    enum AfterQuiet: String, CaseIterable, Sendable {
        /// The microphone stays open and waits for the name.
        case name
        /// The microphone stays open and everything heard is taken.
        case everything
        /// The microphone is closed.
        case close
    }

    enum Step: Equatable {
        case rest
        case close
    }

    var afterQuiet = AfterQuiet.name
    /// How long after the last thing said or done it stays awake.
    var linger = 30.0
    private(set) var isResting = false
    private(set) var stirredAt = Date.distantPast

    /// Something was said to it, or it did or said something: it is awake from now.
    mutating func stir(at now: Date = Date()) {
        stirredAt = now
        isResting = false
    }

    mutating func rest() {
        isResting = true
    }

    /// What to do now, if anything, about a quiet that may have lasted long enough. busy says that there
    /// is work under way or something being said, which is never the time to rest.
    mutating func quiet(at now: Date = Date(), busy: Bool) -> Step? {
        if busy {
            stirredAt = now
            return nil
        }
        guard !isResting, now.timeIntervalSince(stirredAt) >= linger else { return nil }
        switch afterQuiet {
        case .name:
            isResting = true
            return .rest
        case .everything:
            stirredAt = now
            return nil
        case .close:
            return .close
        }
    }
}

/// Tells mind's own voice, coming back through the microphone, from the person's.
enum Echo {
    /// The plain words of something said, for matching one thing said against another.
    static func words(_ text: String) -> [String] {
        Spoken.plain(text).split(separator: " ").map(String.init)
    }

    static func own(leading heard: String, of spoken: String, between low: Int = 0, and high: Int = .max) -> Int {
        own(leading: heard, of: words(spoken), between: low, and: high)
    }

    /// How many words at the front of what was heard are mind's own voice coming back: a run of the
    /// words it is saying, in the order it says them.
    ///
    /// The order is what tells them apart. Nearly everything a person says is made of words that are
    /// somewhere in a long answer, so finding the words there proves nothing, and finding them in a row
    /// does. low and high say which of the answer's words it can be: none from long before the recognizer
    /// began on this, and none that have not been said yet.
    static func own(leading heard: String, of text: [String], between low: Int = 0, and high: Int = .max) -> Int {
        let raw = heard.split(separator: " ")
        // One written word can be several spoken ones, as 4:33 is, so each is matched in its parts.
        var said: [String] = []
        var owner: [Int] = []
        for (index, word) in raw.enumerated() {
            for part in words(String(word)) {
                said.append(part)
                owner.append(index)
            }
        }
        let first = max(low, 0)
        let last = min(text.count, high)
        guard !said.isEmpty, first < last else { return 0 }
        var best = 0
        for start in first..<last where best < said.count {
            guard starts(said, 0, text, start, last) else { continue }
            best = max(best, run(said, from: 0, along: text, from: start, to: last, alone: said.count == 1))
        }
        if best == 0, said.count > 3 {
            // Its first word may have been heard wrongly. Then three in a row after it are needed.
            for start in first..<last where best == 0 {
                guard starts(said, 1, text, start, last) else { continue }
                best = run(said, from: 1, along: text, from: start, to: last, alone: false, atLeast: 3)
            }
        }
        return best == said.count ? raw.count : owner[best]
    }

    private static func starts(_ said: [String], _ word: Int, _ text: [String], _ place: Int, _ last: Int) -> Bool {
        said[word] == text[place]
            || (word + 1 < said.count && said[word] + said[word + 1] == text[place])
            || (place + 1 < last && said[word] == text[place] + text[place + 1])
    }

    /// How many of the words heard follow the answer from one place in it. Zero unless enough of them do
    /// to be sure of it.
    private static func run(
        _ said: [String], from begin: Int, along text: [String], from start: Int, to last: Int, alone: Bool, atLeast: Int = 2
    ) -> Int {
        var word = begin
        var place = start
        var matched = 0
        var slips = 0
        var reach = begin
        // How far it had got before the first word that did not fit, should what follows not bear that out.
        var clean = (reach: begin, matched: 0)
        while word < said.count, place < last {
            if said[word] == text[place] {
                word += 1
                place += 1
            } else if word + 1 < said.count, said[word] + said[word + 1] == text[place] {
                // One word heard as two, as "another" comes back "an other".
                word += 2
                place += 1
            } else if place + 1 < last, said[word] == text[place] + text[place + 1] {
                word += 1
                place += 2
            } else {
                // A recognizer hearing a voice out of a small speaker gets a word wrong now and then:
                // one for another, one too many, or one too few. The word after it has to fit.
                if word + 1 < said.count, place + 1 < last, said[word + 1] == text[place + 1] {
                    word += 1
                    place += 1
                } else if word + 1 < said.count, said[word + 1] == text[place] {
                    word += 1
                } else if place + 1 < last, said[word] == text[place + 1] {
                    place += 1
                } else {
                    break
                }
                slips += 1
                continue
            }
            matched += 1
            reach = word
            if slips == 0 {
                clean = (reach, matched)
            }
        }
        let got = slips == 0 || matched >= 3 * slips + 1 ? (reach: reach, matched: matched) : clean
        return got.matched >= atLeast || (alone && got.matched == 1) ? got.reach : 0
    }

    /// The words heard without those at the front that were mind's own.
    static func without(_ ownWords: Int, _ heard: String) -> String {
        guard ownWords > 0 else { return heard }
        return heard.split(separator: " ").dropFirst(ownWords).joined(separator: " ")
    }
}

/// How long a silence ends one thing said.
enum Pause {
    /// Words a sentence does not end on. After one of them the person is drawing breath, not finished.
    private static let dangling: Set<String> = [
        "and", "to", "the", "a", "an", "with", "for", "in", "on", "of", "at", "from", "then", "or", "but", "my",
        "that", "is", "by", "about", "into", "also", "so", "um", "uh", "if", "when", "because", "please",
    ]

    /// Single words that are whole on their own.
    private static let whole: Set<String> = [
        "yes", "no", "done", "thanks", "okay", "ok", "next", "back", "continue", "go", "stop", "cancel", "enough",
        "halt", "abort", "nope", "bye", "goodbye", "nevermind",
    ]

    static func wait(after words: String, usual: Double) -> Double {
        let said = Spoken.plain(words).split(separator: " ").map(String.init)
        guard let last = said.last else { return usual }
        if dangling.contains(last) {
            return max(usual, 1.6)
        }
        if said.count == 1, !whole.contains(last), Name.calls(words) == nil {
            return max(usual, 1.1)
        }
        return usual
    }
}

/// Lets sound through to the recognizer only while there is something to hear.
///
/// A resting microphone is open for hours. Nearly all of that is a quiet room, and working out the words in
/// silence costs battery for nothing. The gate measures how loud the room is when no one speaks and opens
/// when the sound rises clear of that; it closes again once it has been quiet for a little while.
struct Gate: Equatable {
    enum Change: Equatable {
        case opened
        case closed
    }

    private(set) var isOpen = false
    /// How loud the room is with nobody speaking, as a root mean square of the samples.
    private(set) var room: Float = 0.002
    private var loud = 0
    private var quiet = 0.0
    /// How long it stays open after the last loud piece of sound.
    var hangover = 1.5

    /// The loudness above which a piece of sound counts as someone speaking.
    var line: Float { min(max(room * 2.5, 0.0025), 0.03) }

    /// Takes how loud a piece of sound was and how many seconds it lasted.
    mutating func take(_ loudness: Float, seconds: Double) -> Change? {
        if loudness > line {
            loud += 1
            quiet = 0
            if isOpen {
                // A sound that never stops, such as a fan, is the room and not a voice. The measure of the
                // room creeps up under it until the gate can close. It creeps slowly, so that someone who
                // talks for a long while does not become the room themselves.
                room += (loudness - room) * 0.002
                return nil
            }
            // One loud piece can be a knock. Two in a row is a voice starting.
            guard loud >= 2 else { return nil }
            isOpen = true
            return .opened
        }
        loud = 0
        room += (loudness - room) * (isOpen ? 0.02 : 0.08)
        room = max(room, 0.0002)
        guard isOpen else { return nil }
        quiet += seconds
        guard quiet >= hangover else { return nil }
        isOpen = false
        quiet = 0
        return .closed
    }

    /// Closes it without a word, keeping what it has learnt of the room.
    mutating func shut() {
        isOpen = false
        loud = 0
        quiet = 0
    }
}

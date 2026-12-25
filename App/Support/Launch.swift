import Foundation

/// Settings given on the command line when the app is started from a Mac, for trying it without touching it.
///
///     MIND_PROVIDER=compatible MIND_BASE=http://127.0.0.1:11434/v1 MIND_MODEL=qwen3
///     MIND_PICTURES=0 MIND_MAX_STEPS=12 MIND_SPEAKS=0
///     MIND_AUTORUN="Open Settings"   asks this as soon as the app is up
///     MIND_LISTEN=1                  starts listening as soon as the app is up
///     MIND_KEEPS=0                   one request for each tap on the microphone, in place of a session
///     MIND_ADD="1.5:and open About"  takes these words as if they were said that many seconds after the
///                                        request began, to try adding to work under way. Several go between |
///     MIND_TRACE=1                   writes Documents/trace.json after each request, and keeps the words
///                                        that were heard and said in Documents/voice.json
///     MIND_VOICE=0                   the microphone is never opened, so nothing asks for it: for checks
///                                        of the screens on a simulator
///     MIND_VOICE=pretend             listening is acted out and no microphone is opened: for checks of
///                                        what an open microphone shows, the Live Activity above all
///     MIND_ASKS="Tap “Send”|Messages"  shows the question asked before a step that cannot be taken back,
///                                        with nothing behind it: for checks of that screen. Debug builds only
///     MIND_ASKS_AFTER=5              puts that question this many seconds after the app is up, and not
///                                        at once, so that it can be put while another app is in front:
///                                        for checks of the question in the Live Activity
///     MIND_KEEP_CHOICES=1            the choices given here are saved, as if made in Preferences: for
///                                        carrying choices over to a new install. Otherwise they last one run
///     MIND_LIBRARY=none              no conversation is read from the device or written to it, and Home
///                                        begins empty: for checks, which must not depend on what was kept
///     MIND_LIBRARY=sample            Home shows conversations that were made up, and writes nothing:
///                                        for pictures and checks of Home. Debug builds only
///     MIND_OPENING=0                 the opening is not played and the first screen is there at once: for
///                                        checks of what comes after it
///     MIND_START=1                   Start is shown, as on a new install, whatever was done before
///     MIND_START=0                   Start is passed over, as after it. Neither is remembered
///     MIND_NEWS=1                    what is new is shown above Home, as once after an update
///     MIND_SETUP=1                   Setup comes up before a conversation, whatever is ready
///     MIND_SETUP=0                   Setup never comes up by itself, whatever is missing: for checks of
///                                        what is behind it. Neither is remembered
///     MIND_CHOICES=none              no choice is read from the device or written to it: the run begins
///                                        with those of a new install, and what is chosen in it is
///                                        forgotten: for checks that choose
///
/// For trying the voice on an iPhone with nobody there to speak:
///
///     MIND_HEARS="2:mind, open the Clock|30:what time is it"
///                                        puts these words into the microphone's sound, as speech made on the
///                                        iPhone and never played, that many seconds after listening begins
///     MIND_DEAF=1                    the room is not heard at all, only the words put in: nothing that
///                                        is said near the iPhone during the trial is taken
///     MIND_PLAYS="5:what time is it" says these words out of the iPhone's own speaker in a voice that is
///                                        not mind's, to find out whether the microphone hears the speaker;
///                                        the time is told from the phone's clock, so no model is asked
///     MIND_ECHO=session|voice|apart|none
///                                        how mind's own voice is kept out of the microphone
///     MIND_AFTER=name|everything|close   what an open microphone does after a quiet spell
///     MIND_LINGER=8                  how many seconds of quiet that spell is
///     MIND_GATE=0                    a resting microphone passes every sound to the recognizer
///     MIND_SOUNDS=0                  no sounds on waking and resting
///     MIND_QUITS=300                 the app leaves that many seconds after it was started, for a trial
///                                        that ends with the iPhone locked, where the Mac cannot tidy up
struct Launch: Sendable {
    struct Addition: Sendable, Equatable {
        var after: Double
        var words: String
    }

    var overrides: [String: String] = [:]
    var autorun: String?
    /// Words to take as said, and how many seconds after the request each is said.
    var additions: [Addition] = []
    var listens = false
    var traces = false
    /// Words to put into the microphone's sound, and words to say out of the speaker, and when.
    var hears: [Addition] = []
    var plays: [Addition] = []
    var echo: String?
    var linger: Double?
    var gates = true
    var deaf = false
    /// Whether the microphone may be opened at all.
    var voice = true
    /// Whether listening is only acted out: everything goes as if the microphone were open, and none is.
    var pretends = false
    /// Whether the choices given for this run are saved.
    var keepsChoices = false
    /// A step to ask about, and the app it would be in, with nothing behind the question.
    var asks: (action: String, app: String)?
    /// How many seconds after the app is up that question is put. Nil puts it at once.
    var asksAfter: Double?
    /// How many seconds after its start the app leaves by itself.
    var quits: Double?
    /// Where conversations are kept in this run.
    var library = Keeping.device
    /// Whether the opening is played.
    var opens = true
    /// Whether Start is shown, whatever was done before. Nil leaves it to what the app remembers.
    var start: Bool?
    /// Whether what is new is shown above Home in this run, whatever has been seen.
    var news = false
    /// Whether Setup comes up before a conversation, whatever is ready. Nil leaves it to what is ready.
    var setup: Bool?
    /// Whether the choices of this run are its own: none is read from the device, and none is left on it.
    var forgetsChoices = false
    /// The app is only standing in as the host of its own unit tests.
    var isTesting = false

    /// Where the conversations of one run are kept.
    enum Keeping: String, Sendable {
        /// On the device, as a person's are.
        case device
        /// Nowhere: they last as long as the app runs.
        case none
        /// Nowhere, and the run begins with conversations that were made up.
        case sample
    }

    static let current = Launch(environment: ProcessInfo.processInfo.environment)

    init(environment: [String: String]) {
        let names = [
            "MIND_PROVIDER": "provider",
            "MIND_BASE": "compatibleBase",
            "MIND_PICTURES": "pictures",
            "MIND_MAX_STEPS": "maxSteps",
            "MIND_SPEAKS": "speaksAnswers",
            "MIND_CONFIRMS": "confirms",
            "MIND_SPEED": "speed",
            "MIND_KEEPS": "keepsListening",
            "MIND_AFTER": "afterQuiet",
            "MIND_SOUNDS": "voiceSounds",
        ]
        for (variable, key) in names {
            if let value = environment[variable], !value.isEmpty {
                overrides[key] = value
            }
        }
        if let model = environment["MIND_MODEL"], !model.isEmpty {
            // The model of whichever is named to do the thinking, and of both when none is.
            let provider = environment["MIND_PROVIDER"]
            if provider != "claude" {
                overrides["compatibleModel"] = model
            }
            if provider != "compatible" {
                overrides["claudeModel"] = model
            }
        }
        if let task = environment["MIND_AUTORUN"]?.trimmed, !task.isEmpty {
            autorun = task
        }
        additions = Self.timed(environment["MIND_ADD"])
        hears = Self.timed(environment["MIND_HEARS"])
        plays = Self.timed(environment["MIND_PLAYS"])
        echo = environment["MIND_ECHO"].flatMap { $0.isEmpty ? nil : $0 }
        linger = environment["MIND_LINGER"].flatMap(Double.init)
        gates = environment["MIND_GATE"] != "0"
        deaf = environment["MIND_DEAF"] == "1"
        voice = environment["MIND_VOICE"] != "0"
        pretends = environment["MIND_VOICE"] == "pretend"
        keepsChoices = environment["MIND_KEEP_CHOICES"] == "1"
        if let question = environment["MIND_ASKS"]?.trimmed, !question.isEmpty {
            let parts = question.split(separator: "|", maxSplits: 1).map { String($0).trimmed }
            asks = (parts[0], parts.count > 1 ? parts[1] : "")
        }
        asksAfter = environment["MIND_ASKS_AFTER"].flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil }
        quits = environment["MIND_QUITS"].flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil }
        library = environment["MIND_LIBRARY"].flatMap(Keeping.init(rawValue:)) ?? .device
        opens = environment["MIND_OPENING"] != "0"
        start = environment["MIND_START"].flatMap { ["1": true, "0": false][$0] }
        news = environment["MIND_NEWS"] == "1"
        setup = environment["MIND_SETUP"].flatMap { ["1": true, "0": false][$0] }
        forgetsChoices = environment["MIND_CHOICES"] == "none"
        listens = environment["MIND_LISTEN"] == "1"
        traces = environment["MIND_TRACE"] == "1"
        isTesting = environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil
    }

    /// Reads "seconds:words|seconds:words".
    private static func timed(_ text: String?) -> [Addition] {
        (text ?? "").split(separator: "|").compactMap { piece in
            let parts = piece.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let after = Double(parts[0].trimmingCharacters(in: .whitespaces)) else { return nil }
            let words = String(parts[1]).trimmed
            return words.isEmpty ? nil : Addition(after: after, words: words)
        }
    }
}

/// A record of a conversation, for reading on a Mac after a trial run. Pictures are left out.
enum Trace {
    @MainActor
    static func write(_ agent: Agent, ending: Agent.Ending, notes: [String: JSON] = [:]) {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let entries = agent.entries.map { entry -> JSON in
            ["kind": .string("\(entry.kind)"), "text": .string(entry.text)]
        }
        let turns = agent.conversation.map { turn -> JSON in
            switch turn {
            case .person(let text, let screen):
                return ["role": "person", "text": .string(text), "screen": .string(screen?.text ?? ""), "picture": .bool(screen?.image != nil)]
            case .model(let text, let calls, _):
                return [
                    "role": "model",
                    "text": .string(text),
                    "calls": .array(calls.map { ["name": .string($0.name), "input": $0.input] }),
                ]
            case .outcomes(let outcomes, let screen, let said):
                return [
                    "role": "results",
                    "results": .array(outcomes.map { ["name": .string($0.name), "text": .string($0.text), "failed": .bool($0.failed)] }),
                    "screen": .string(screen?.text ?? ""),
                    "picture": .bool(screen?.image != nil),
                    "said": .string(said ?? ""),
                ]
            }
        }
        let record: JSON = [
            "ending": .string("\(ending)"),
            "model": .string(agent.modelName),
            "tokens": ["input": JSON(Double(agent.usage.input)), "output": JSON(Double(agent.usage.output)), "cached": JSON(Double(agent.usage.cached))],
            "entries": .array(entries),
            "turns": .array(turns),
            "laps": .array(agent.laps.map { ["what": .string($0.what), "seconds": JSON($0.seconds)] }),
            "journal": .array(agent.journal.map { .string($0) }),
            "voice": .object(notes.sorted { $0.key < $1.key }.map { JSON.Member($0.key, $0.value) }),
        ]
        try? record.data.write(to: folder.appendingPathComponent("trace.json"), options: .atomic)
    }
}

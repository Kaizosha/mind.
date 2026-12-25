import AVFoundation
import Observation
import Speech

/// Turns what the person says into text, on the phone where it can.
///
/// It listens in one of two ways. For one request, it closes the microphone at the first pause. Kept open,
/// it goes on for as long as the person likes: the microphone stays live through answers, through work in
/// other apps and through whatever takes the sound away for a while, and the recognizer is given a fresh
/// start for every utterance. After a quiet spell it rests, and takes only what is said to it by name.
@MainActor
@Observable
final class Listener {
    /// Whether the microphone is open, or is meant to be and is on its way back.
    private(set) var isListening = false
    /// Whether it is open and takes only what is said to it by name.
    private(set) var isResting = false
    /// Why nothing is being heard for the moment, when something else has the microphone.
    private(set) var waitingFor: String?
    /// What has been made out so far of what is being said now.
    private(set) var heard = ""
    /// How loud the voice is right now, from 0 to 1, for something to move with it.
    private(set) var level = 0.0
    /// Why listening could not start or go on, in words for the person.
    private(set) var problem: String?
    /// Whether the microphone is open but nothing is made of what it hears, because mind is speaking.
    private(set) var isHeld = false

    /// Called with each thing said to mind, once the person has paused after it or has tapped to stop.
    var finished: (String) -> Void = { _ in }
    /// Called with the words of something still being said, each time there are more of them.
    var hearing: (String) -> Void = { _ in }
    /// Called when the person said its name and nothing else: they have its ear, and have not said what for.
    var called: () -> Void = {}
    /// Called when it begins to rest, and when it is awake again.
    var rested: () -> Void = {}
    var woke: () -> Void = {}
    /// Called when the person speaks while mind is speaking.
    var spokenOver: () -> Void = {}
    /// Called before the microphone is taken, and after it is given back with why it was.
    var willListen: () -> Void = {}
    var didListen: (String) -> Void = { _ in }
    /// Whether there is work under way or something being said. While there is, it does not rest.
    var busy: () -> Bool = { false }
    /// Called with a line about each thing that happens, for the record.
    var note: (String) -> Void = { _ in }

    /// How long a silence ends one thing said.
    var pause = 1.0
    /// Whether it goes on listening after each thing said, until it is stopped.
    var keeps = false
    /// When what is heard is taken, once it has been quiet for a while.
    var attention = Attention()
    /// Whether a resting microphone passes sound to the recognizer only when there is a voice in it.
    var gates = true
    /// In a trial run: the room is not heard, only what is put into the sound with inject(_:).
    var deaf = false

    @ObservationIgnored let air: Air
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var feed: Feed?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var quiet: Task<Void, Never>?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var again: Task<Void, Never>?
    /// Counts the times the microphone has been opened, and the fresh starts the recognizer has had. What
    /// arrives late from an earlier one is known by its number and dropped.
    @ObservationIgnored private var opening = 0
    @ObservationIgnored private var turn = 0
    /// How many times in a row the recognizer has given up with nothing heard.
    @ObservationIgnored private var stumbles = 0
    /// Whether the words can be made out on the phone. Only then may the microphone stay open at rest.
    @ObservationIgnored private var onDevice = false
    /// Words heard while resting that were not said to mind. Kept only until they end, and never shown.
    @ObservationIgnored private var passing = ""
    /// What mind is saying aloud, or has just said, while the microphone goes on hearing.
    @ObservationIgnored private var voice: String?
    @ObservationIgnored private var voiceWords: [String] = []
    /// How many of its words the voice has begun to say, where the voice tells. And how many it had when
    /// the recognizer was last given a fresh start: nothing from long before that is in what it hears now.
    @ObservationIgnored private var voiceAt: Int?
    @ObservationIgnored private var voiceFrom = 0
    @ObservationIgnored private var voiceEnds: Date?
    /// How many words of its own voice came back in what is being heard now, for the record.
    @ObservationIgnored private var echoed = 0
    @ObservationIgnored private var openedAt = Date()
    /// How many pieces of sound had arrived when last looked, and for how many looks that has not changed.
    @ObservationIgnored private var pieces = 0
    @ObservationIgnored private var stalled = 0

    init(air: Air = Air()) {
        self.air = air
        air.turned = { [weak self] turn in
            self?.turned(turn)
        }
    }

    func start() async {
        guard !isListening else {
            wake(because: "asked to listen")
            return
        }
        problem = nil
        guard await Self.allowed() else {
            problem = "mind. needs the microphone and speech recognition. Allow both in the Settings app, under mind."
            return
        }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            problem = "Speech recognition is not available right now."
            return
        }
        guard !isListening else { return }
        willListen()
        opening += 1
        let current = opening
        let feed = Feed { [weak self] event in
            Task { @MainActor [weak self] in
                guard let self, self.opening == current, self.isListening else { return }
                self.felt(event)
            }
        }
        do {
            try air.openMicrophone(feed.tap)
        } catch {
            problem = "Listening could not start. \(error.localizedDescription)"
            close("it could not start: \(error.localizedDescription)")
            return
        }
        feed.deafen(deaf)
        self.recognizer = recognizer
        self.feed = feed
        onDevice = recognizer.supportsOnDeviceRecognition
        begin()
        note("listening, \(keeps ? "kept open" : "for one request"); words made out \(onDevice ? "on the iPhone" : "by Apple's servers")")
    }

    private func begin() {
        stumbles = 0
        isHeld = false
        isListening = true
        isResting = false
        waitingFor = nil
        passing = ""
        forgetVoice()
        pieces = 0
        stalled = 0
        openedAt = Date()
        attention.stir()
        open()
        tick()
    }

    /// Stops listening and hands over what was heard.
    func stop() {
        guard isListening else { return }
        let words = heard.trimmed
        close("closed by hand")
        if !words.isEmpty {
            finished(Name.calls(words).flatMap { $0.isEmpty ? nil : $0 } ?? words)
        }
    }

    /// Stops listening and throws away what was heard.
    func cancel(because why: String = "closed") {
        guard isListening else { return }
        close(why)
    }

    /// Lets what the microphone hears go by, while mind itself is speaking. This is for when its voice
    /// cannot be kept out of the microphone: without it mind would take its own voice for the person's.
    func hold() {
        guard isListening, !isHeld else { return }
        isHeld = true
        quiet?.cancel()
        quiet = nil
        retire()
        turn += 1
        heard = ""
        passing = ""
        level = 0
    }

    /// Listens again after hold().
    func resume() {
        guard isListening, isHeld else { return }
        isHeld = false
        attention.stir()
        // What was kept of the sound meanwhile is mind's own voice.
        feed?.forget()
        if waitingFor == nil {
            open()
        }
    }

    /// mind begins to say this aloud, and the microphone goes on hearing: its own voice is kept out of
    /// the sound, and what little comes through is known by its words.
    func speaking(_ text: String) {
        voice = text
        voiceWords = Echo.words(text)
        voiceAt = nil
        voiceFrom = 0
        voiceEnds = nil
        attention.stir()
    }

    /// The voice has got this far into what it is saying, counted the way the system counts the text.
    /// What it has not said yet cannot be what the microphone hears.
    func speakingReached(_ characters: Int) {
        guard let voice, voiceEnds == nil else { return }
        let begun = String(decoding: Array(voice.utf16.prefix(max(characters, 0))), as: UTF16.self)
        voiceAt = min(Echo.words(begun).count, voiceWords.count)
    }

    /// It has finished saying it, or was cut short.
    func spoke() {
        // The recognizer runs a little behind the sound.
        voiceEnds = Date().addingTimeInterval(1.5)
        attention.stir()
    }

    private func forgetVoice() {
        voice = nil
        voiceWords = []
        voiceAt = nil
        voiceFrom = 0
        voiceEnds = nil
    }

    /// Something was said to it or done by it: it is awake from now, and the quiet is counted afresh.
    func stir() {
        guard isListening else { return }
        if isResting {
            wake(because: "stirred")
        } else {
            attention.stir()
        }
    }

    /// Rests now, without waiting for the quiet to last.
    func rest() {
        guard isListening, !isResting, keeps else { return }
        guard attention.afterQuiet == .name, onDevice else {
            close("told to rest, and it cannot rest here")
            return
        }
        settleIntoRest()
    }

    // MARK: Awake and at rest

    /// hearing says that it is woken by words it is in the middle of hearing: the recognizer is left as it
    /// is then, to go on with them.
    private func wake(because why: String, hearing: Bool = false) {
        attention.stir()
        guard isListening, isResting else { return }
        isResting = false
        passing = ""
        feed?.gate(false)
        note("awake: " + why)
        if !hearing, task == nil, !isHeld, waitingFor == nil {
            open()
        }
        woke()
    }

    private func settleIntoRest() {
        attention.rest()
        isResting = true
        heard = ""
        passing = ""
        quiet?.cancel()
        quiet = nil
        if gates {
            // Nothing is made of the room until there is a voice in it.
            feed?.gate(true)
            retire()
            turn += 1
        }
        note("resting: the microphone is open and waits for its name")
        rested()
    }

    /// Looks at how things stand once a second: whether the quiet has lasted, and whether sound still arrives.
    private func tick() {
        ticker?.cancel()
        let current = opening
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.isListening, self.opening == current else { return }
                self.pulse()
            }
        }
    }

    private func pulse(at now: Date = Date()) {
        if let voiceEnds, now >= voiceEnds {
            forgetVoice()
        }
        watchSound()
        guard keeps else {
            // One request was asked for. A microphone nobody speaks into is not left open.
            if heard.isEmpty, !isHeld, now.timeIntervalSince(openedAt) > 20 {
                close("nothing was said")
            }
            return
        }
        let working = busy()
        if isResting, working {
            // Work that was asked for by hand can be stopped by voice, so it listens to everything again.
            wake(because: "there is work under way")
        }
        let occupied = working || isHeld || !heard.isEmpty || voice != nil || waitingFor != nil
        guard let step = attention.quiet(at: now, busy: occupied) else { return }
        switch step {
        case .rest where onDevice:
            settleIntoRest()
        case .rest:
            // Resting means hearing everything and making nothing of it. That is only right on the phone.
            close("quiet for \(Int(attention.linger)) s, and words are not made out on this iPhone")
        case .close:
            close("quiet for \(Int(attention.linger)) s")
        }
    }

    /// An engine can say it is running and pass no sound. When none has arrived for a while, it is set up again.
    private func watchSound() {
        guard let feed, waitingFor == nil, air.isHearing else {
            stalled = 0
            return
        }
        let now = feed.pieces
        if now == pieces {
            stalled += 1
            if stalled == 4 {
                air.mend(because: "no sound has arrived for \(stalled) s")
            }
        } else {
            stalled = 0
        }
        pieces = now
    }

    private func felt(_ event: Feed.Event) {
        switch event {
        case .level(let loudness):
            level = isHeld ? 0 : loudness
        case .began:
            // A voice, while resting. The recognizer is given it from a little before it began.
            if isResting, task == nil, !isHeld, waitingFor == nil {
                open()
            }
        case .ended:
            if isResting, passing.isEmpty, heard.isEmpty {
                retire()
                turn += 1
            }
        }
    }

    private func turned(_ turn: Air.Turn) {
        guard isListening else { return }
        switch turn {
        case .lost(let why):
            waitingFor = why
            quiet?.cancel()
            quiet = nil
            retire()
            self.turn += 1
            heard = ""
            passing = ""
            level = 0
            note("the microphone is lost: " + why)
        case .back:
            waitingFor = nil
            stalled = 0
            feed?.forget()
            note("the microphone is back; " + air.route)
            if !isHeld, !(isResting && gates) {
                open()
            } else if isResting {
                retire()
                self.turn += 1
            }
        }
    }

    // MARK: One thing said after another

    /// Gives the recognizer a fresh start, for the next thing said.
    private func open() {
        quiet?.cancel()
        quiet = nil
        again?.cancel()
        again = nil
        turn += 1
        heard = ""
        passing = ""
        voiceFrom = voiceAt ?? 0
        if echoed > 0 {
            // How well its own voice is kept out of the microphone, for whoever reads the record.
            note("\(echoed) word\(echoed == 1 ? "" : "s") of its own voice came back and \(echoed == 1 ? "was" : "were") left out")
            echoed = 0
        }
        guard let recognizer, let feed else {
            retire()
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.contextualStrings = Name.hints
        if recognizer.supportsOnDeviceRecognition {
            // Kept on the phone: quicker to start, and what is said goes nowhere.
            request.requiresOnDeviceRecognition = true
        }
        let current = turn
        let old = (request: self.request, task: self.task)
        // The sound is pointed at the new request before the old one is told there is no more to come.
        feed.aim(at: request)
        old.task?.cancel()
        old.request?.endAudio()
        self.request = request
        task = recognizer.recognitionTask(with: request, resultHandler: Self.results { [weak self] words, last, failed in
            Task { @MainActor [weak self] in
                self?.took(words, isFinal: last, failed: failed, turn: current)
            }
        })
    }

    /// Ends the recognizer's work on what was being said, and leaves the sound pointed at nothing.
    private func retire() {
        feed?.aim(at: nil)
        task?.cancel()
        request?.endAudio()
        task = nil
        request = nil
    }

    private func took(_ words: String?, isFinal: Bool, failed: Bool, turn current: Int) {
        guard isListening, !isHeld, turn == current else { return }
        if let words {
            take(words, turn: current)
            guard isListening, !isHeld, turn == current else { return }
        }
        if isFinal || failed {
            settle(stumbled: failed && heard.trimmed.isEmpty && passing.isEmpty)
        }
    }

    private func take(_ said: String, turn current: Int) {
        var words = said
        // A word that stops the work is always the person's, whatever mind happens to be saying.
        if voice != nil, !Spoken.halts(words) {
            let all = words.split(separator: " ")
            let own = Echo.own(leading: words, of: voiceWords, between: voiceFrom - 12, and: voiceAt.map { $0 + 2 } ?? .max)
            let rest = all.dropFirst(own).joined(separator: " ")
            // One word more at the end of a run of its own may be a word of its own still taking shape.
            let forming = own >= 3 && all.count - own == 1 && !Spoken.halts(rest)
            if rest.isEmpty || forming {
                // Its own voice, coming back. It is not the person's, and it is no reason to stay awake.
                if all.count > echoed {
                    echoed = all.count
                }
                return
            }
            words = Echo.without(own, words)
        }
        guard !words.trimmed.isEmpty else { return }
        if isResting {
            guard Name.calls(words, settled: false) != nil else {
                guard words != passing else { return }
                passing = words
                wait(for: words, turn: current)
                return
            }
            wake(because: "its name was said", hearing: true)
        }
        guard words != heard else { return }
        heard = words
        if voice != nil, voiceEnds == nil {
            // They have begun to speak over it. It is told once and stops talking, and the last of its
            // voice may still come back for a moment.
            voiceEnds = Date().addingTimeInterval(1.5)
            spokenOver()
        }
        hearing(words)
        guard isListening, !isHeld, turn == current else { return }
        attention.stir()
        wait(for: words, turn: current)
    }

    /// Each new word puts the end off. A silence after speech is the person finishing.
    ///
    /// The silence is measured in the sound itself where there is sound to go by. The words arrive in
    /// bursts and a little late, so a gap between them is not a gap in the voice: going by the words alone
    /// cuts a sentence in two at every comma.
    private func wait(for words: String, turn current: Int) {
        quiet?.cancel()
        let needed = Pause.wait(after: words, usual: pause)
        let since = Date()
        // With the sound to go by, the words need only have stopped coming for a moment.
        var wait = feed == nil ? needed : min(needed, 0.35)
        quiet = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled, let self, self.isListening, self.turn == current else { return }
                guard let more = self.unfinished(needed: needed, since: since) else {
                    self.settle(stumbled: false)
                    return
                }
                wait = more
            }
        }
    }

    /// How much longer to wait when the sound says the person is still speaking. Nil when they have finished.
    private func unfinished(needed: Double, since: Date) -> Double? {
        guard let feed else { return nil }
        let silent = feed.quietFor
        guard silent < needed else { return nil }
        // A room that is never quiet cannot say when they stopped. There the words have the last say.
        guard Date().timeIntervalSince(since) < max(needed + 1.0, 1.6) else { return nil }
        return min(max(needed - silent, 0.05), 0.25)
    }

    /// One thing said has come to its end.
    private func settle(stumbled: Bool) {
        var words = heard.trimmed
        guard keeps else {
            close("one request was heard")
            if !words.isEmpty {
                finished(Name.calls(words).flatMap { $0.isEmpty ? nil : $0 } ?? words)
            }
            return
        }
        if isResting {
            let said = passing.trimmed
            passing = ""
            guard !said.isEmpty, Name.calls(said) != nil else {
                // Said to someone else, or to no one. Nothing is kept of it but how much there was.
                let count = said.split(separator: " ").count
                if count > 0 {
                    note("let \(count) word\(count == 1 ? "" : "s") go by")
                }
                next(stumbled: stumbled)
                return
            }
            // The name came at the very end, which is only known now that they have finished.
            wake(because: "its name was said", hearing: true)
            words = said
        }
        next(stumbled: stumbled)
        guard !words.isEmpty else { return }
        attention.stir()
        if let asked = Name.calls(words) {
            if asked.isEmpty {
                note("called by its name")
                called()
            } else {
                finished(asked)
            }
        } else {
            finished(words)
        }
    }

    /// Makes ready for the next thing said.
    private func next(stumbled: Bool) {
        if stumbled {
            // The recognizer gave up with nothing heard. Now and then that is only a long silence. Over and
            // over, it is not working: it is started again each time, but less and less eagerly.
            stumbles += 1
            let delays = [0.0, 0.2, 0.5, 1, 2, 4]
            let delay = delays[min(stumbles - 1, delays.count - 1)]
            if stumbles == 6 {
                problem = "Speech recognition is not answering. It is being tried again."
                note("the recognizer has given up \(stumbles) times running")
            }
            if delay > 0 {
                retire()
                turn += 1
                let current = opening
                again?.cancel()
                again = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled, let self, self.isListening, self.opening == current else { return }
                    guard !self.isHeld, self.waitingFor == nil, self.task == nil, !(self.isResting && self.gates) else { return }
                    self.open()
                }
                return
            }
        } else if stumbles > 0 {
            stumbles = 0
            if problem != nil {
                problem = nil
            }
        }
        if isResting, gates, feed?.isOpen != true {
            // At rest and quiet again: nothing is made of the room until the next voice.
            retire()
            turn += 1
            heard = ""
            passing = ""
        } else {
            open()
        }
    }

    private func close(_ why: String) {
        quiet?.cancel()
        quiet = nil
        ticker?.cancel()
        ticker = nil
        again?.cancel()
        again = nil
        opening += 1
        turn += 1
        retire()
        air.closeMicrophone()
        feed = nil
        recognizer = nil
        level = 0
        heard = ""
        passing = ""
        isHeld = false
        isResting = false
        waitingFor = nil
        forgetVoice()
        let wasListening = isListening
        isListening = false
        if wasListening || problem != nil {
            didListen(why)
        }
    }

    // MARK: For tests and trials

    /// As if listening had begun, with no microphone and no recognizer.
    func rehearse(keeps: Bool) {
        self.keeps = keeps
        problem = nil
        opening += 1
        onDevice = true
        begin()
    }

    /// As if the recognizer had said this of what is being said now.
    func hears(_ words: String?, isFinal: Bool = false, failed: Bool = false) {
        took(words, isFinal: isFinal, failed: failed, turn: turn)
    }

    /// As if this much time had gone by with nothing said.
    func passes(_ seconds: TimeInterval) {
        pulse(at: Date().addingTimeInterval(seconds))
    }

    /// As if the sound had been taken away, or given back.
    func loses(_ why: String) {
        turned(.lost(why))
    }

    func regains() {
        turned(.back)
    }

    /// Puts these samples into the microphone's sound in place of the room, as if they had been said.
    /// For trying the whole of the voice on an iPhone with nobody there to speak.
    func inject(_ samples: [Float]) {
        feed?.inject(samples)
    }

    /// How many samples a second the microphone's sound has. Zero until some has arrived.
    var sampleRate: Double { feed?.sampleRate ?? 0 }

    // The system calls the blocks below on threads of its own choosing. A block written inside one of this
    // class's own methods would belong to the main actor, and Swift stops the app when such a block is
    // called anywhere else. So each is made outside the main actor: in a nonisolated function, or by Feed.

    /// Asks the person for speech recognition and then the microphone.
    nonisolated static func allowed() async -> Bool {
        let speech = await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in
                answer.resume(returning: status == .authorized)
            }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// Makes what the recognizer calls with each result: the words so far, whether they are the last, and
    /// whether it failed.
    nonisolated static func results(
        _ pass: @escaping @Sendable (String?, Bool, Bool) -> Void
    ) -> @Sendable (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        { result, error in
            pass(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }

    /// Passes the microphone's sound to the recognizer, on the audio thread it arrives on. Which request
    /// gets the sound can be changed from another thread while it runs.
    final class Feed: @unchecked Sendable {
        enum Event: Sendable {
            case level(Double)
            /// A voice rose out of a quiet room, while the gate was in use.
            case began
            /// It has been quiet again for a while.
            case ended
        }

        private let lock = NSLock()
        private var request: SFSpeechAudioBufferRecognitionRequest?
        private let events: @Sendable (Event) -> Void
        private var count = 0
        private var rate = 0.0
        private var gated = false
        /// Tells a voice from the room. It is always at work, and holds sound back only while gated.
        private var gate = Gate()
        /// The last moments of sound, and whether each piece has been given to a recognizer. A request
        /// that is made a moment after a voice begins is given the start of it from here.
        private var kept: [Piece] = []
        private var keptSeconds = 0.0
        /// How many seconds of sound there have been since the last piece loud enough to be a voice.
        private var quiet = 0.0

        private struct Piece {
            let sound: AVAudioPCMBuffer
            let seconds: Double
            var passed: Bool
        }
        /// Sound to put in place of the microphone's, and how much of it has been.
        private var injected: [Float] = []
        private var cursor = 0
        private var deaf = false

        init(request: SFSpeechAudioBufferRecognitionRequest? = nil, events: @escaping @Sendable (Event) -> Void) {
            self.request = request
            self.events = events
        }

        /// Points the sound at another request, or at none. Once this returns, the request it was pointed at
        /// before is given no more. A new request is first given what was kept back.
        func aim(at request: SFSpeechAudioBufferRecognitionRequest?) {
            lock.withLock {
                self.request = request
                guard let request else { return }
                // Everything no recognizer has had yet, and a little from before it: a word begins softly,
                // and its first sound may have been taken for the room.
                var start = kept.count
                while start > 0, !kept[start - 1].passed {
                    start -= 1
                }
                var lead = 0.0
                while start > 0, lead < 0.3 {
                    start -= 1
                    lead += kept[start].seconds
                }
                for index in start..<kept.count {
                    request.append(kept[index].sound)
                    kept[index].passed = true
                }
            }
        }

        /// Whether quiet sound is kept from the recognizer.
        func gate(_ on: Bool) {
            lock.withLock {
                guard gated != on else { return }
                gated = on
                gate.shut()
            }
        }

        /// Throws away the sound that was kept: it is from before something that makes it stale.
        func forget() {
            lock.withLock {
                kept = []
                keptSeconds = 0
            }
        }

        var isOpen: Bool { lock.withLock { !gated || gate.isOpen } }
        /// How long the sound has been quiet: the seconds since anything in it was loud enough to be a voice.
        var quietFor: Double { lock.withLock { quiet } }
        var pieces: Int { lock.withLock { count } }
        var sampleRate: Double { lock.withLock { rate } }

        func inject(_ samples: [Float]) {
            lock.withLock { injected.append(contentsOf: samples) }
        }

        /// Whether the microphone's own sound is thrown away, so that only what is injected is heard.
        func deafen(_ on: Bool) {
            lock.withLock { deaf = on }
        }

        /// What the microphone tap calls with each piece of sound.
        var tap: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void {
            { [self] buffer, _ in take(buffer) }
        }

        func take(_ buffer: AVAudioPCMBuffer) {
            var change: Gate.Change?
            var loudness: Float = 0
            var report = false
            lock.withLock {
                count += 1
                rate = buffer.format.sampleRate
                var sound = Self.plain(buffer)
                if cursor < injected.count, let spoken = Self.piece(like: buffer, of: injected, from: cursor) {
                    sound = spoken
                    cursor += Int(buffer.frameLength)
                    if cursor >= injected.count {
                        injected = []
                        cursor = 0
                    }
                } else if deaf, let silence = Self.piece(like: buffer, of: [], from: 0) {
                    sound = silence
                }
                loudness = Self.loudness(of: sound)
                let seconds = Double(sound.frameLength) / max(rate, 1)
                quiet = loudness > gate.line ? 0 : quiet + seconds
                let moved = gate.take(loudness, seconds: seconds)
                if gated {
                    change = moved
                }
                var passed = false
                if let request, !gated || gate.isOpen {
                    request.append(sound)
                    passed = true
                }
                // Kept a short while whether or not it was passed on. While a voice waits for a request
                // to be made for it, more is kept.
                kept.append(Piece(sound: Self.copy(of: sound), seconds: seconds, passed: passed))
                keptSeconds += seconds
                let most = gate.isOpen && request == nil ? 4.0 : 1.0
                while keptSeconds > most, let first = kept.first {
                    keptSeconds -= first.seconds
                    kept.removeFirst()
                }
                // A reading a few times a second is plenty to move a picture with.
                report = count % 3 == 0
            }
            if let change {
                events(change == .opened ? .began : .ended)
            }
            if report {
                events(.level(Double(min(max(loudness * 12, 0), 1))))
            }
        }

        private static func loudness(of buffer: AVAudioPCMBuffer) -> Float {
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
            var sum: Float = 0
            let length = Int(buffer.frameLength)
            for index in 0..<length {
                sum += samples[index] * samples[index]
            }
            return (sum / Float(length)).squareRoot()
        }

        /// One channel of plain numbers, which is all a recognizer wants. A microphone that is being
        /// cleaned of echo can come as several channels.
        private static func plain(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
            let format = buffer.format
            if format.channelCount == 1, format.commonFormat == .pcmFormatFloat32 {
                return buffer
            }
            guard let single = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1),
                  let made = AVAudioPCMBuffer(pcmFormat: single, frameCapacity: max(buffer.frameLength, 1)),
                  let out = made.floatChannelData?[0]
            else { return buffer }
            made.frameLength = buffer.frameLength
            let length = Int(buffer.frameLength)
            if let source = buffer.floatChannelData?[0] {
                for index in 0..<length {
                    out[index] = source[index]
                }
            } else if let source = buffer.int16ChannelData?[0] {
                for index in 0..<length {
                    out[index] = Float(source[index]) / 32768
                }
            } else {
                return buffer
            }
            return made
        }

        private static func copy(of buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer {
            guard let made = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: max(buffer.frameLength, 1)),
                  let source = buffer.floatChannelData?[0], let out = made.floatChannelData?[0]
            else { return buffer }
            made.frameLength = buffer.frameLength
            for index in 0..<Int(buffer.frameLength) {
                out[index] = source[index]
            }
            return made
        }

        /// As long a piece of the injected sound as the microphone's own piece, in place of it.
        private static func piece(like buffer: AVAudioPCMBuffer, of samples: [Float], from start: Int) -> AVAudioPCMBuffer? {
            guard let single = AVAudioFormat(standardFormatWithSampleRate: buffer.format.sampleRate, channels: 1),
                  let made = AVAudioPCMBuffer(pcmFormat: single, frameCapacity: max(buffer.frameLength, 1)),
                  let out = made.floatChannelData?[0]
            else { return nil }
            made.frameLength = buffer.frameLength
            for index in 0..<Int(buffer.frameLength) {
                out[index] = start + index < samples.count ? samples[start + index] : 0
            }
            return made
        }
    }
}

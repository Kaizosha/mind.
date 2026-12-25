import AVFoundation
import Foundation
import Speech
import Testing
@testable import mind

/// The system calls the listener's blocks on its own threads. Swift stops the app if a block that belongs to
/// the main actor is called anywhere else, so these call each one the way the system does.
@Suite struct VoiceTests {
    @Test func theRecognizersResultsMayArriveOnAnyThread() async {
        let passed = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            let handler = Listener.results { words, last, failed in
                done.resume(returning: words == nil && !last && failed)
            }
            DispatchQueue.global().async {
                handler(nil, NSError(domain: "test", code: 1))
            }
        }
        #expect(passed)
    }

    @Test func theMicrophonesSoundMayArriveOnAnyThread() async throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
        buffer.frameLength = 1024
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<1024 {
            samples[index] = 0.05
        }
        let sound = Carried(buffer)

        // A reading is passed on with every third piece of sound.
        let loudness = await withCheckedContinuation { (done: CheckedContinuation<Double, Never>) in
            let feed = Listener.Feed(request: SFSpeechAudioBufferRecognitionRequest()) { event in
                if case .level(let loudness) = event {
                    done.resume(returning: loudness)
                }
            }
            let tap = feed.tap
            DispatchQueue.global().async {
                for _ in 0..<3 {
                    tap(sound.value, AVAudioTime(hostTime: 0))
                }
            }
        }
        #expect(abs(loudness - 0.6) < 0.01)
    }
}

extension VoiceTests {
    private static func sound(_ level: Float) throws -> AVAudioPCMBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
        buffer.frameLength = 1024
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<1024 {
            samples[index] = level
        }
        return buffer
    }

    /// The end of something said is taken from the sound: how long it is since there was a voice in it.
    @Test func theFeedKnowsHowLongItHasBeenQuiet() throws {
        let feed = Listener.Feed { _ in }
        let voice = try Self.sound(0.05)
        let room = try Self.sound(0.0005)
        // Each piece is 64 thousandths of a second.
        for _ in 0..<10 {
            feed.take(room)
        }
        #expect(abs(feed.quietFor - 0.64) < 0.001)
        feed.take(voice)
        #expect(feed.quietFor == 0)
        feed.take(room)
        feed.take(room)
        #expect(abs(feed.quietFor - 0.128) < 0.001)
        #expect(feed.sampleRate == 16_000)
        #expect(feed.pieces == 13)
    }

    @Test func theFeedHoldsSoundBackOnlyWhileItIsGated() throws {
        let feed = Listener.Feed { _ in }
        let voice = try Self.sound(0.05)
        let room = try Self.sound(0.0005)
        #expect(feed.isOpen)
        feed.gate(true)
        #expect(!feed.isOpen)
        feed.take(room)
        feed.take(voice)
        #expect(!feed.isOpen)
        // Two loud pieces in a row are a voice.
        feed.take(voice)
        #expect(feed.isOpen)
        // Gated afresh in the middle of a voice, it opens again for what follows.
        feed.gate(false)
        feed.gate(true)
        #expect(!feed.isOpen)
        feed.take(voice)
        feed.take(voice)
        #expect(feed.isOpen)
        feed.gate(false)
        #expect(feed.isOpen)
    }

    @Test func aTrialCanPutSpeechInPlaceOfTheRoom() throws {
        let feed = Listener.Feed { _ in }
        let room = try Self.sound(0.0005)
        feed.deafen(true)
        feed.take(room)
        #expect(feed.quietFor > 0)
        // What is put in is heard as if it had been said: loud, for as long as it lasts.
        feed.inject([Float](repeating: 0.1, count: 2048))
        feed.take(room)
        #expect(feed.quietFor == 0)
        feed.take(room)
        #expect(feed.quietFor == 0)
        feed.take(room)
        #expect(feed.quietFor > 0)
    }

    @Test @MainActor func theEndOfSpeechMayBeReportedOnAnyThread() async {
        let speaker = Speaker()
        let utterance = Carried(AVSpeechUtterance(string: "Done."))
        // Nothing is spoken here: the report that it was is made up.
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            speaker.expect(utterance.value) { done.resume() }
            DispatchQueue.global().async {
                speaker.speechSynthesizer(AVSpeechSynthesizer(), didFinish: utterance.value)
            }
        }
    }
}

/// Where one thing said ends and the next begins. No microphone is opened: the recognizer's part is played.
@MainActor
struct ListeningTests {
    @MainActor
    final class Ear {
        let listener = Listener()
        var said: [String] = []
        var partials: [String] = []
        var closed = 0
        var reasons: [String] = []
        var calls = 0
        var rests = 0
        var wakings = 0
        var overs = 0
        var notes: [String] = []

        init(keeps: Bool, pause: Double = 0.03, after: Attention.AfterQuiet = .name, linger: Double = 30) {
            listener.pause = pause
            listener.attention.afterQuiet = after
            listener.attention.linger = linger
            listener.finished = { [unowned self] in said.append($0) }
            listener.hearing = { [unowned self] in partials.append($0) }
            listener.didListen = { [unowned self] why in
                closed += 1
                reasons.append(why)
            }
            listener.called = { [unowned self] in calls += 1 }
            listener.rested = { [unowned self] in rests += 1 }
            listener.woke = { [unowned self] in wakings += 1 }
            listener.spokenOver = { [unowned self] in overs += 1 }
            listener.note = { [unowned self] in notes.append($0) }
            listener.rehearse(keeps: keeps)
        }
    }

    static func until(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<3000 where !condition() {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }

    @Test func oneRequestEndsAtTheFirstPause() async {
        let ear = Ear(keeps: false)
        ear.listener.hears("Open")
        ear.listener.hears("Open Settings")
        #expect(ear.listener.heard == "Open Settings")
        #expect(ear.said.isEmpty)
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["Open Settings"])
        #expect(ear.partials == ["Open", "Open Settings"])
        #expect(!ear.listener.isListening)
        #expect(ear.closed == 1)
    }

    @Test func keptOpenItGoesOnAfterEachThingSaid() async {
        let ear = Ear(keeps: true)
        ear.listener.hears("Open Settings")
        await Self.until { ear.said.count == 1 }
        #expect(ear.listener.isListening)
        #expect(ear.listener.heard.isEmpty)
        // The next thing said starts from nothing: it does not carry the words before it.
        ear.listener.hears("and turn on Wi-Fi")
        await Self.until { ear.said.count == 2 }
        #expect(ear.said == ["Open Settings", "and turn on Wi-Fi"])
        #expect(ear.listener.isListening)
        #expect(ear.closed == 0)
        ear.listener.stop()
        #expect(!ear.listener.isListening)
        #expect(ear.closed == 1)
    }

    @Test func tappingToStopHandsOverWhatWasBeingSaid() {
        let ear = Ear(keeps: true, pause: 30)
        ear.listener.hears("Set a timer for")
        ear.listener.stop()
        #expect(ear.said == ["Set a timer for"])
        #expect(!ear.listener.isListening)
    }

    @Test func nothingIsMadeOfWhatIsHeardWhilemindSpeaks() async {
        let ear = Ear(keeps: true)
        ear.listener.hears("Open")
        ear.listener.hold()
        #expect(ear.listener.isHeld)
        #expect(ear.listener.heard.isEmpty)
        ear.listener.hears("Settings is open.")
        try? await Task.sleep(for: .milliseconds(80))
        // Neither the half-said words from before, nor its own voice.
        #expect(ear.said.isEmpty)
        ear.listener.resume()
        #expect(!ear.listener.isHeld)
        ear.listener.hears("Stop")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["Stop"])
        #expect(ear.listener.isListening)
    }

    @Test func aRecognizerThatEndsOfItselfIsStartedAgain() async {
        let ear = Ear(keeps: true)
        ear.listener.hears("Open Notes", isFinal: true)
        #expect(ear.said == ["Open Notes"])
        #expect(ear.listener.isListening)
        // A long silence makes it give up with nothing heard. Once is no reason to close.
        ear.listener.hears(nil, failed: true)
        #expect(ear.listener.isListening)
        #expect(ear.listener.problem == nil)
    }

    @Test func aRecognizerThatKeepsGivingUpIsTriedAgainAndTheSessionStaysOpen() {
        let ear = Ear(keeps: true)
        for _ in 0..<6 {
            ear.listener.hears(nil, failed: true)
        }
        // It used to close here. An open microphone that closes by itself is the one thing it must not do.
        #expect(ear.listener.isListening)
        #expect(ear.listener.problem?.contains("tried again") == true)
        #expect(ear.closed == 0)
        // The first words it makes out again clear the trouble.
        ear.listener.hears("Open Notes", isFinal: true)
        #expect(ear.said == ["Open Notes"])
        #expect(ear.listener.problem == nil)
        ear.listener.cancel()
    }

    @Test func afterAQuietSpellItRestsWithTheMicrophoneOpen() async {
        let ear = Ear(keeps: true)
        ear.listener.passes(10)
        #expect(!ear.listener.isResting)
        ear.listener.passes(31)
        #expect(ear.listener.isResting)
        #expect(ear.listener.isListening)
        #expect(ear.rests == 1)
        #expect(ear.closed == 0)

        // What is not said to it is let go by: nothing is handed on, and nothing is shown.
        ear.listener.hears("did you see the game last night")
        #expect(ear.listener.heard.isEmpty)
        // The quiet that ends it is short here. It is waited for and not guessed at: other tests are
        // running at the same time.
        for _ in 0..<40 where !ear.notes.contains("let 7 words go by") {
            try? await Task.sleep(for: .milliseconds(50))
        }
        #expect(ear.said.isEmpty)
        #expect(ear.partials.isEmpty)
        #expect(ear.listener.isResting)
        // The record says how much went by, and none of the words.
        #expect(ear.notes.contains("let 7 words go by"))
        #expect(!ear.notes.contains { $0.contains("game") })
        ear.listener.cancel()
    }

    @Test func itsNameWakesItAndTheRestIsTheRequest() async {
        let ear = Ear(keeps: true)
        ear.listener.passes(31)
        #expect(ear.listener.isResting)
        ear.listener.hears("Hey mind")
        #expect(!ear.listener.isResting)
        #expect(ear.wakings == 1)
        ear.listener.hears("Hey mind, open Maps")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["open Maps"])
        #expect(ear.calls == 0)
        // Awake now, the next thing needs no name.
        ear.listener.hears("and find coffee nearby")
        await Self.until { ear.said.count == 2 }
        #expect(ear.said.last == "and find coffee nearby")
        #expect(ear.wakings == 1)
        ear.listener.cancel()
    }

    @Test func itsNameAloneGetsItsEar() async {
        let ear = Ear(keeps: true)
        ear.listener.passes(31)
        ear.listener.hears("mind")
        await Self.until { ear.calls == 1 }
        #expect(ear.calls == 1)
        #expect(ear.said.isEmpty)
        #expect(!ear.listener.isResting)
        ear.listener.cancel()
    }

    @Test func itsNameAtTheEndDoesNotWakeIt() async {
        let ear = Ear(keeps: true)
        ear.listener.passes(31)
        // Too much that people say ends on the word for it to be a call there.
        ear.listener.hears("what's on your mind", isFinal: true)
        #expect(ear.listener.isResting)
        #expect(ear.said.isEmpty)
        #expect(ear.calls == 0)
        ear.listener.cancel()
    }

    @Test func itDoesNotRestWhileThereIsWorkOrItIsSpeaking() {
        let ear = Ear(keeps: true)
        ear.listener.busy = { true }
        ear.listener.passes(600)
        #expect(!ear.listener.isResting)
        ear.listener.busy = { false }
        ear.listener.speaking("One moment.")
        ear.listener.passes(600)
        #expect(!ear.listener.isResting)
        ear.listener.cancel()
    }

    @Test func workThatBeginsWakesARestingMicrophone() {
        let ear = Ear(keeps: true)
        ear.listener.passes(31)
        #expect(ear.listener.isResting)
        // Asked for by hand, say. It has to hear "stop" now without being called by name first.
        ear.listener.stir()
        #expect(!ear.listener.isResting)
        ear.listener.cancel()
    }

    @Test func whatHappensAfterAQuietSpellIsTheirChoice() {
        let closing = Ear(keeps: true, after: .close)
        closing.listener.passes(31)
        #expect(!closing.listener.isListening)
        #expect(closing.reasons.first?.contains("quiet") == true)

        let taking = Ear(keeps: true, after: .everything)
        taking.listener.passes(31)
        taking.listener.passes(3600)
        #expect(taking.listener.isListening)
        #expect(!taking.listener.isResting)
        taking.listener.cancel()
    }

    @Test func toldToRestItRestsAtOnce() {
        let ear = Ear(keeps: true)
        ear.listener.rest()
        #expect(ear.listener.isResting)
        #expect(ear.listener.isListening)
        ear.listener.cancel()
    }

    @Test func losingTheMicrophoneDoesNotEndTheSession() async {
        let ear = Ear(keeps: true)
        ear.listener.hears("Open")
        ear.listener.loses("A call has the microphone.")
        #expect(ear.listener.isListening)
        #expect(ear.listener.waitingFor != nil)
        #expect(ear.listener.heard.isEmpty)
        // However long it is gone, the session is still there when it comes back.
        ear.listener.passes(3600)
        #expect(ear.listener.isListening)
        #expect(!ear.listener.isResting)
        ear.listener.regains()
        #expect(ear.listener.waitingFor == nil)
        ear.listener.hears("Open Notes")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["Open Notes"])
        #expect(ear.closed == 0)
        ear.listener.cancel()
    }

    @Test func itsOwnVoiceIsNotTakenForThePersons() async {
        let ear = Ear(keeps: true)
        ear.listener.speaking("The time is ten past four in the afternoon.")
        ear.listener.hears("The time is")
        ear.listener.hears("The time is ten past four")
        try? await Task.sleep(for: .milliseconds(100))
        #expect(ear.said.isEmpty)
        #expect(ear.partials.isEmpty)
        #expect(ear.overs == 0)
        ear.listener.cancel()
    }

    @Test func speakingOverItIsHeardAndStopsItTalking() async {
        let ear = Ear(keeps: true)
        ear.listener.speaking("The time is ten past four in the afternoon.")
        ear.listener.hears("The time is ten")
        // The person cuts in. Their words are kept, and mind's own before them are not.
        ear.listener.hears("The time is ten open Maps")
        #expect(ear.overs == 1)
        #expect(ear.listener.heard == "open Maps")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["open Maps"])
        ear.listener.cancel()
    }

    @Test func wordsThatAreAlsoInTheAnswerAreNotLostWhenThePersonSaysThem() async {
        let ear = Ear(keeps: true)
        ear.listener.speaking("Tell me which one and I'll open it and describe what's on it.")
        // One word that it is also saying may be its own voice. Nothing is made of it yet.
        ear.listener.hears("Open")
        #expect(ear.overs == 0)
        #expect(ear.listener.heard.isEmpty)
        // Two that do not follow one another in the answer are the person's, from the first word.
        ear.listener.hears("Open the")
        #expect(ear.overs == 1)
        #expect(ear.listener.heard == "Open the")
        ear.listener.hears("Open the calculator")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["Open the calculator"])
        #expect(ear.overs == 1)
        ear.listener.cancel()
    }

    @Test func whatItHasNotSaidYetCannotBeItsOwnVoice() async {
        let ear = Ear(keeps: true)
        let answer = "Tell me which one and I'll open it and describe what's on it."
        ear.listener.speaking(answer)
        // It has said "Tell me" so far. The system counts in the text's own units.
        ear.listener.speakingReached(("Tell me" as NSString).length)
        // So "Open" is the person, at the first word, though the answer has the word further on.
        ear.listener.hears("Open")
        #expect(ear.overs == 1)
        #expect(ear.listener.heard == "Open")
        ear.listener.hears("Open the calculator")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["Open the calculator"])
        #expect(ear.overs == 1)

        // What it has just said is still its own.
        ear.listener.speaking(answer)
        ear.listener.speakingReached(("Tell me which one" as NSString).length)
        ear.listener.hears("tell me which")
        #expect(ear.overs == 1)
        #expect(ear.listener.heard.isEmpty)
        ear.listener.cancel()
    }

    @Test func stopAfterItsOwnWordsIsStillStop() {
        let ear = Ear(keeps: true)
        ear.listener.speaking("Tell me which one and I'll open it and describe what's on it.")
        ear.listener.hears("tell me which one")
        #expect(ear.partials.isEmpty)
        // One more word could be its own, still taking shape. Not when the word is stop.
        ear.listener.hears("tell me which one and")
        #expect(ear.partials.isEmpty)
        ear.listener.hears("tell me which one stop")
        #expect(ear.partials == ["stop"])
        #expect(ear.overs == 1)
        ear.listener.cancel()
    }

    @Test func stopIsHeardEvenWhenItIsAWordmindIsSaying() {
        let ear = Ear(keeps: true)
        ear.listener.speaking("Say stop to stop the timer.")
        ear.listener.hears("Stop")
        #expect(ear.partials == ["Stop"])
        ear.listener.cancel()
    }

    @Test func oneRequestIsNotLeftOpenWithNothingSaid() {
        let ear = Ear(keeps: false)
        ear.listener.passes(10)
        #expect(ear.listener.isListening)
        ear.listener.passes(21)
        #expect(!ear.listener.isListening)
        #expect(ear.reasons == ["nothing was said"])
    }

    @Test func aSentenceLeftHangingIsGivenLongerToGoOn() async {
        let ear = Ear(keeps: true)
        ear.listener.hears("Open Messages and")
        try? await Task.sleep(for: .milliseconds(300))
        // "and" is not where a sentence ends: it is still waiting for the rest.
        #expect(ear.said.isEmpty)
        ear.listener.hears("Open Messages and find the last one from the bank")
        await Self.until { !ear.said.isEmpty }
        #expect(ear.said == ["Open Messages and find the last one from the bank"])
        ear.listener.cancel()
    }
}

/// Telling what is said to mind from what is only said near it.
struct HearingTests {
    @Test func theNameIsKnownWhereACallBegins() {
        #expect(Name.calls("mind, open Maps") == "open Maps")
        #expect(Name.calls("Hey mind what time is it") == "what time is it")
        // The recognizer writes the name another way now and then.
        #expect(Name.calls("hey mined open the clock") == "open the clock")
        #expect(Name.calls("OK, Mind: scroll down") == "scroll down")
        #expect(Name.calls("so mind, what's the weather") == "what's the weather")
        // After a hail it is a call wherever it falls.
        #expect(Name.calls("right then hey mind open Maps") == "open Maps")
        #expect(Name.calls("mind") == "")
        #expect(Name.calls("Hey, mind!") == "")
    }

    @Test func anEverydayWordIsNotACall() {
        // The name is a word people use. Said the way it is used, it wakes nothing.
        #expect(Name.calls("never mind") == nil)
        #expect(Name.calls("I don't mind") == nil)
        #expect(Name.calls("what's on your mind") == nil)
        #expect(Name.calls("mind you, it was late") == nil)
        #expect(Name.calls("mind the gap") == nil)
        #expect(Name.calls("mind if I sit here") == nil)
        #expect(Name.calls("mind your step") == nil)
        #expect(Name.calls("I like the mind app a lot") == nil)
        // It is not called from the end of what is said: too much ends on the word.
        #expect(Name.calls("Open Maps, mind.") == nil)
        #expect(Name.calls("did you see the game last night") == nil)
        #expect(Name.calls("") == nil)
    }

    @Test func aCallIsNotTakenBeforeItIsOne() {
        // While it is still being said, the word alone may be the start of "mind you".
        #expect(Name.calls("mind", settled: false) == nil)
        #expect(Name.calls("mind you", settled: false) == nil)
        #expect(Name.calls("mind what", settled: false) == "what")
        #expect(Name.calls("hey mind", settled: false) == "")
    }

    @Test func stopCanCarryTheName() {
        #expect(Spoken.meaning(of: "mind, stop.") == .halt)
        #expect(Spoken.meaning(of: "Stop, mind") == .halt)
        #expect(Spoken.stopsAtOnce("mind stop", working: true))
        #expect(Spoken.meaning(of: "mind, that's all") == .sleep)
        #expect(Spoken.meaning(of: "mind, stop the timer") == .request("mind, stop the timer"))
    }

    @Test func aSentenceDoesNotEndOnAWordThatLeadsSomewhere() {
        #expect(Pause.wait(after: "Open Messages and", usual: 0.6) > 1.5)
        #expect(Pause.wait(after: "Send it to", usual: 0.6) > 1.5)
        #expect(Pause.wait(after: "Open Messages", usual: 0.6) == 0.6)
        // One word on its own is more often a start than a whole request, unless it is a whole one.
        #expect(Pause.wait(after: "Open", usual: 0.6) > 1)
        #expect(Pause.wait(after: "Stop", usual: 0.6) == 0.6)
        #expect(Pause.wait(after: "mind", usual: 0.6) == 0.6)
        #expect(Pause.wait(after: "Open Messages and", usual: 2) == 2)
    }

    @Test func itsOwnWordsAreKnownWhenTheyComeBackInTheirOrder() {
        let spoken = "The mind window is in front, so I can't see another app. Tell me which one and I'll open it and describe what's on it."
        // A run of what it is saying, from anywhere in it.
        #expect(Echo.own(leading: "the mind window is in front", of: spoken) == 6)
        #expect(Echo.own(leading: "Tell me which one", of: spoken) == 4)
        #expect(Echo.own(leading: "which one and I'll open", of: spoken) == 5)
        // One word comes back as two, and a word is heard wrongly now and then.
        #expect(Echo.own(leading: "see an other app tell me which", of: spoken) == 7)
        #expect(Echo.own(leading: "the mind widow is in front", of: spoken) == 6)
        #expect(Echo.own(leading: "though mind window is in front", of: spoken) == 6)
        // The person's words after its own are not its own.
        #expect(Echo.own(leading: "tell me which one open the calculator", of: spoken) == 4)
        // Words that are in the answer, and not in a row there, are the person's.
        #expect(Echo.own(leading: "Open the calculator", of: spoken) == 0)
        #expect(Echo.own(leading: "open it in front", of: spoken) == 2)
        #expect(Echo.own(leading: "open Maps", of: spoken) == 0)
        #expect(Echo.own(leading: "the widow is", of: spoken) == 0)
        #expect(Echo.own(leading: "describe the calculator", of: spoken) == 0)
        // One word alone is taken for its own only where it is being said.
        #expect(Echo.own(leading: "open", of: spoken) == 1)
        #expect(Echo.own(leading: "open", of: spoken, between: 0, and: 8) == 0)
        #expect(Echo.own(leading: "window", of: spoken, between: 0, and: 8) == 1)
        // Nothing it has not said yet, and nothing from long before.
        #expect(Echo.own(leading: "tell me which one", of: spoken, between: 0, and: 8) == 0)
        #expect(Echo.own(leading: "the mind window", of: spoken, between: 10, and: 30) == 0)
        // A written word can be several spoken ones.
        #expect(Echo.own(leading: "it's 4:33 in the", of: "It's 4:33 in the afternoon.") == 4)
        #expect(Echo.own(leading: "it's 4:33 open Maps", of: "It's 4:33 in the afternoon.") == 2)
        #expect(Echo.own(leading: "stop", of: spoken) == 0)
        #expect(Echo.own(leading: "anything", of: "") == 0)
        #expect(Echo.own(leading: "", of: spoken) == 0)
        #expect(Echo.without(3, "The time is open Maps") == "open Maps")
        #expect(Echo.without(0, "open Maps") == "open Maps")
    }

    @Test func theGateOpensForAVoiceAndClosesWhenItHasGone() {
        var gate = Gate()
        // A quiet room, a tenth of a second at a time.
        for _ in 0..<50 {
            #expect(gate.take(0.001, seconds: 0.1) == nil)
        }
        #expect(!gate.isOpen)
        // One loud piece may be a knock.
        #expect(gate.take(0.05, seconds: 0.1) == nil)
        #expect(gate.take(0.001, seconds: 0.1) == nil)
        #expect(!gate.isOpen)
        // Two in a row is a voice.
        #expect(gate.take(0.05, seconds: 0.1) == nil)
        #expect(gate.take(0.05, seconds: 0.1) == .opened)
        #expect(gate.isOpen)
        // A breath between words does not close it.
        for _ in 0..<5 {
            #expect(gate.take(0.001, seconds: 0.1) == nil)
        }
        #expect(gate.take(0.04, seconds: 0.1) == nil)
        #expect(gate.isOpen)
        // A second and a half of quiet does.
        var changes: [Gate.Change] = []
        for _ in 0..<16 {
            if let change = gate.take(0.001, seconds: 0.1) {
                changes.append(change)
            }
        }
        #expect(changes == [.closed])
        #expect(!gate.isOpen)
    }

    @Test func theGateLearnsHowLoudTheRoomIs() {
        var gate = Gate()
        // A fan comes on. At first it sounds like a voice, and before long it is the room.
        var opened = false
        var closed = false
        for _ in 0..<600 {
            switch gate.take(0.012, seconds: 0.1) {
            case .opened: opened = true
            case .closed: closed = true
            case nil: break
            }
        }
        #expect(opened)
        #expect(closed)
        #expect(!gate.isOpen)
        // A voice over the fan still opens it.
        _ = gate.take(0.08, seconds: 0.1)
        #expect(gate.take(0.08, seconds: 0.1) == .opened)
    }

    @Test func attentionRestsOnlyWhenItIsQuietAndIdle() {
        var attention = Attention()
        let start = Date()
        attention.stir(at: start)
        #expect(attention.quiet(at: start.addingTimeInterval(29), busy: false) == nil)
        #expect(attention.quiet(at: start.addingTimeInterval(31), busy: true) == nil)
        // Being busy counted as being stirred: the quiet is measured from the end of the work.
        #expect(attention.quiet(at: start.addingTimeInterval(50), busy: false) == nil)
        #expect(attention.quiet(at: start.addingTimeInterval(62), busy: false) == .rest)
        #expect(attention.isResting)
        #expect(attention.quiet(at: start.addingTimeInterval(900), busy: false) == nil)
        attention.stir(at: start.addingTimeInterval(901))
        #expect(!attention.isResting)
    }
}

/// The few words that are acted on without a model.
struct SpokenTests {
    @Test func theWordsThatStopAreKnownHoweverTheyAreWritten() {
        #expect(Spoken.meaning(of: "Stop.") == .halt)
        #expect(Spoken.meaning(of: "stop it!") == .halt)
        #expect(Spoken.meaning(of: "Never mind") == .halt)
        #expect(Spoken.meaning(of: "That’s enough.") == .halt)
        #expect(Spoken.meaning(of: "  Cancel ") == .halt)
        #expect(Spoken.plain("That’s  ENOUGH…") == "that's enough")
    }

    @Test func anythingLongerIsForTheModel() {
        #expect(Spoken.meaning(of: "Stop the timer in Clock") == .request("Stop the timer in Clock"))
        #expect(Spoken.meaning(of: " Open Settings. ") == .request("Open Settings."))
        #expect(Spoken.meaning(of: "Cancel my 3 o'clock meeting") == .request("Cancel my 3 o'clock meeting"))
        #expect(Spoken.meaning(of: "No") == .request("No"))
    }

    @Test func itRestsOrClosesWhenToldTo() {
        #expect(Spoken.meaning(of: "Goodbye!") == .sleep)
        #expect(Spoken.meaning(of: "Thanks, that's all.") == .sleep)
        #expect(Spoken.meaning(of: "Stop listening.") == .close)
        #expect(Spoken.meaning(of: "Turn off the microphone") == .close)
    }

    @Test func aStepWaitingToBeAllowedCanBeRefusedAloudAndNeverAllowed() {
        #expect(Spoken.meaning(of: "No.", asking: true) == .halt)
        #expect(Spoken.meaning(of: "Don’t do that", asking: true) == .halt)
        // Allowing is done by hand. Said aloud, a yes is only more words for the model.
        #expect(Spoken.meaning(of: "Yes", asking: true) == .request("Yes"))
        #expect(Spoken.meaning(of: "Allow", asking: true) == .request("Allow"))
    }

    @Test func stopIsActedOnBeforeThePauseOnlyWhileThereIsWork() {
        #expect(Spoken.stopsAtOnce("Stop", working: true))
        #expect(Spoken.stopsAtOnce("hold on", working: true))
        #expect(!Spoken.stopsAtOnce("Stop", working: false))
        #expect(!Spoken.stopsAtOnce("Stop the", working: true))
        #expect(!Spoken.stopsAtOnce("Goodbye", working: true))
    }
}

/// Takes something across to another thread for a test that uses it from one thread at a time.
private struct Carried<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

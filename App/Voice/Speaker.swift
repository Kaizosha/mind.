import AVFoundation

/// Reads answers aloud. The sound it goes out over is set up by Air, which whoever calls this asks first.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var finished: [ObjectIdentifier: (turn: Int, then: () -> Void)] = [:]
    private var turn = 0
    /// Called as the voice comes to each word, with how far into the text that word ends.
    var reached: (Int) -> Void = { _ in }

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool { synthesizer.isSpeaking }

    /// Says the text, then calls then. Anything being said is cut off first.
    func say(_ text: String, then: @escaping () -> Void = {}) {
        hush()
        let words = text.trimmed
        guard !words.isEmpty else {
            then()
            return
        }
        let utterance = AVSpeechUtterance(string: words)
        utterance.voice = AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.06
        expect(utterance, then: then)
        synthesizer.speak(utterance)
    }

    /// Keeps what is to happen once the words have been said. Should the system never report that they
    /// were, it happens anyway when they have had ample time, so that nothing waits on speech for ever.
    func expect(_ utterance: AVSpeechUtterance, then: @escaping () -> Void) {
        turn += 1
        let which = ObjectIdentifier(utterance)
        let mine = turn
        finished[which] = (mine, then)
        let ample = Double(utterance.speechString.count) * 0.12 + 15
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(ample))
            guard let self, self.finished[which]?.turn == mine else { return }
            self.done(which)
        }
    }

    func hush() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func done(_ utterance: ObjectIdentifier) {
        finished.removeValue(forKey: utterance)?.then()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let which = ObjectIdentifier(utterance)
        Task { @MainActor in self.done(which) }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance
    ) {
        let which = ObjectIdentifier(utterance)
        let end = characterRange.location + characterRange.length
        Task { @MainActor in
            // Only for what is being said now: a word of something that was cut off may be told late.
            guard self.finished[which] != nil else { return }
            self.reached(end)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let which = ObjectIdentifier(utterance)
        Task { @MainActor in self.done(which) }
    }
}

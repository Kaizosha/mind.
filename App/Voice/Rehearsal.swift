import AVFoundation

/// Speech made on the iPhone, for trying the voice with nobody there to speak.
enum Rehearsal {
    /// The words as sound, at this many samples a second, with no sound made. Empty when they could not be.
    @MainActor
    static func voice(_ words: String, rate: Double) async -> [Float] {
        guard rate > 0 else { return [] }
        let maker = Maker()
        let made: (samples: [Float], rate: Double) = await withCheckedContinuation { done in
            maker.make(words) { samples, rate in
                done.resume(returning: (samples, rate))
            }
        }
        guard !made.samples.isEmpty, made.rate > 0 else { return [] }
        // A breath of silence on either side, as there is around anything said.
        let lead = [Float](repeating: 0, count: Int(rate * 0.25))
        return lead + resampled(made.samples, from: made.rate, to: rate) + lead
    }

    private static func resampled(_ samples: [Float], from: Double, to: Double) -> [Float] {
        guard from != to, samples.count > 1 else { return samples }
        let count = Int(Double(samples.count) * to / from)
        var out = [Float](repeating: 0, count: count)
        let step = from / to
        for index in 0..<count {
            let place = Double(index) * step
            let low = min(Int(place), samples.count - 2)
            let part = Float(place - Double(low))
            out[index] = samples[low] * (1 - part) + samples[low + 1] * part
        }
        return out
    }

    /// Holds a synthesizer while it writes speech into memory. The system calls back on a thread of its own.
    private final class Maker: @unchecked Sendable {
        private let lock = NSLock()
        /// Never let go of: it calls back on its own thread, and must not be taken apart there. A trial
        /// run makes a handful of these.
        private let synthesizer = AVSpeechSynthesizer()
        private var samples: [Float] = []
        private var rate = 0.0
        private var lastAt = Date()
        private var done: (@Sendable ([Float], Double) -> Void)?

        func make(_ words: String, then: @escaping @Sendable ([Float], Double) -> Void) {
            lock.withLock { done = then }
            let utterance = AVSpeechUtterance(string: words)
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            synthesizer.write(utterance) { [self] buffer in
                guard let sound = buffer as? AVAudioPCMBuffer, sound.frameLength > 0 else {
                    // An empty piece is the end of it.
                    finish()
                    return
                }
                take(sound)
            }
            // The end is not always told. Speech is written much faster than it is said, so once some has
            // come, a short while with no more of it is the end as well.
            watch(until: Date().addingTimeInterval(12))
        }

        private func watch(until giveUp: Date) {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { [self] in
                let (waiting, idle, any) = lock.withLock { (done != nil, Date().timeIntervalSince(lastAt), !samples.isEmpty) }
                guard waiting else { return }
                if (any && idle > 0.4) || Date() > giveUp {
                    finish()
                } else {
                    watch(until: giveUp)
                }
            }
        }

        private func take(_ sound: AVAudioPCMBuffer) {
            let length = Int(sound.frameLength)
            lock.withLock {
                rate = sound.format.sampleRate
                lastAt = Date()
                if let source = sound.floatChannelData?[0] {
                    samples.append(contentsOf: UnsafeBufferPointer(start: source, count: length))
                } else if let source = sound.int16ChannelData?[0] {
                    samples.append(contentsOf: UnsafeBufferPointer(start: source, count: length).map { Float($0) / 32768 })
                } else if let source = sound.int32ChannelData?[0] {
                    samples.append(contentsOf: UnsafeBufferPointer(start: source, count: length).map { Float($0) / 2_147_483_648 })
                }
            }
        }

        private func finish() {
            let (then, all, speed) = lock.withLock { () -> ((@Sendable ([Float], Double) -> Void)?, [Float], Double) in
                let then = done
                done = nil
                return (then, samples, rate)
            }
            then?(all, speed)
        }
    }
}

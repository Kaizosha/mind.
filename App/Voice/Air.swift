import AVFoundation
import UIKit

/// The one keeper of the app's sound.
///
/// Three things want the audio session: the microphone, mind's voice, and the silence that keeps the
/// app running while it works another app. Each used to set the session up for itself and shut it when it
/// was done, and whichever finished first took the others with it: the microphone went dead each time a
/// piece of work ended. Now each says what it needs and when it needs it no longer, and the session is
/// shaped for everything that is needed at once. It is let go only when nothing needs it.
///
/// It also brings the sound back. A call, Siri or another app takes the session away, and headphones
/// coming and going stop the engine under it. Whatever was needed before is set up again afterwards.
@MainActor
final class Air {
    enum Need: Hashable, Sendable {
        /// Work is under way, and the app has to keep running while it is off the screen.
        case work
        /// Something is being said aloud.
        case speech
        /// The microphone is open.
        case microphone
    }

    /// How mind's own voice is kept out of what the microphone hears.
    enum Echo: String, Sendable {
        /// The iPhone takes it out of the microphone's sound itself.
        case session
        /// The engine's voice processing takes it out.
        case voice
        /// There is nothing to take out: the voice comes out of headphones.
        case apart
        /// It is not kept out, so the microphone has to be held while mind speaks.
        case none
    }

    /// What became of the microphone under whoever listens through it.
    enum Turn: Equatable, Sendable {
        /// Something else has it. It comes back by itself.
        case lost(String)
        /// It is open again, and what was being heard has to be begun afresh.
        case back
    }

    enum Chime: Sendable {
        case wake
        case rest
        case close
    }

    private enum Shape: String {
        case none
        /// Silence, to keep the app running.
        case quiet
        /// mind's voice and nothing else.
        case speech
        /// The microphone, with the voice and the silence over the same session.
        case live
    }

    struct Trouble: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    /// Called with a line about each thing that happens to the sound, for the record.
    var note: (String) -> Void = { _ in }
    /// Called when the microphone is lost and when it comes back.
    var turned: (Turn) -> Void = { _ in }
    /// The way of keeping the voice out to use, when not the best there is. For trials.
    var forcedEcho: Echo?
    /// Whether the little sounds are made.
    var chimes = true

    private(set) var echo = Echo.none
    /// Whether the microphone's sound is arriving right now.
    private(set) var isHearing = false

    private var needs: [Need: Int] = [:]
    private var shape = Shape.none
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var tapped = false
    private var tap: (@Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void)?
    private var interrupted = false
    private var configuring = false
    private var reportedLost = false
    private var attempts = 0
    /// How many times whatever took the sound has been left to finish talking.
    private var waits = 0
    private var mending: Task<Void, Never>?
    private var watchers: [NSObjectProtocol] = []
    private var backstop = UIBackgroundTaskIdentifier.invalid

    // MARK: What is needed

    /// Call when something begins to need the sound. Each call is matched by one to release(_:).
    func need(_ need: Need) {
        needs[need, default: 0] += 1
        settle()
    }

    func release(_ need: Need) {
        needs[need] = max((needs[need] ?? 0) - 1, 0)
        settle()
    }

    /// Opens the microphone and gives its sound to tap, on the audio thread, until closeMicrophone().
    func openMicrophone(_ tap: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void) throws {
        self.tap = tap
        needs[.microphone] = 1
        mending?.cancel()
        mending = nil
        attempts = 0
        do {
            try take(.live)
        } catch {
            self.tap = nil
            needs[.microphone] = 0
            settle()
            throw error
        }
    }

    func closeMicrophone() {
        guard tap != nil || (needs[.microphone] ?? 0) > 0 else { return }
        tap = nil
        needs[.microphone] = 0
        reportedLost = false
        settle()
    }

    /// Sets the sound up again, when whoever listens has noticed that none is arriving.
    func mend(because why: String) {
        guard wanted != .none, !interrupted, mending == nil else { return }
        note("sound: mending, because " + why)
        mend(after: 0.1)
    }

    /// A short sound of mind's own. Only while the microphone is open: it says what the screen would,
    /// to someone who is not looking at it.
    func chime(_ chime: Chime) {
        guard chimes, shape == .live, let engine, engine.isRunning, let player else { return }
        let buffer = switch chime {
        case .wake: Self.wake
        case .rest: Self.rest
        case .close: Self.shut
        }
        player.scheduleBuffer(buffer, at: nil, options: [])
        if !player.isPlaying {
            player.play()
        }
    }

    /// Where the sound goes and comes from, for the record.
    var route: String {
        let route = AVAudioSession.sharedInstance().currentRoute
        let inputs = route.inputs.map(\.portType.rawValue).joined(separator: "+")
        let outputs = route.outputs.map(\.portType.rawValue).joined(separator: "+")
        return "in \(inputs.isEmpty ? "none" : inputs), out \(outputs.isEmpty ? "none" : outputs)"
    }

    // MARK: The shape of the session

    private var wanted: Shape {
        if (needs[.microphone] ?? 0) > 0 {
            return .live
        }
        if (needs[.speech] ?? 0) > 0 {
            return .speech
        }
        if (needs[.work] ?? 0) > 0 {
            return .quiet
        }
        return .none
    }

    private func settle() {
        let next = wanted
        guard next != shape else { return }
        guard !interrupted || next == .none else {
            // Whatever interrupted has the session. It is shaped when that is over.
            return
        }
        do {
            try take(next)
        } catch {
            note("sound: could not become \(next.rawValue): \(error.localizedDescription)")
            mend(after: delay())
        }
    }

    private func take(_ next: Shape) throws {
        configuring = true
        defer { configuring = false }
        watch()
        let session = AVAudioSession.sharedInstance()
        halt()
        switch next {
        case .none:
            releaseBackstop()
            echo = .none
            shape = .none
            mending?.cancel()
            mending = nil
            interrupted = false
            try? session.setActive(false, options: [.notifyOthersOnDeactivation])
            note("sound: let go")
            return
        case .speech:
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
            echo = .none
        case .quiet:
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            echo = .none
            try run(microphone: false)
            holdBackstop()
        case .live:
            // Mixed with whatever else is playing: a microphone that is open for hours must not stop the
            // person's music, and must not be stopped by it. Bluetooth is used to play through and never
            // to listen through, which would turn their headphones into a telephone for as long as it lasts.
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers])
            if session.isEchoCancelledInputAvailable {
                try? session.setPrefersEchoCancelledInput(forcedEcho == nil || forcedEcho == .session)
            }
            try session.setActive(true)
            echo = plannedEcho()
            try run(microphone: true)
        }
        shape = next
        if next != .quiet {
            releaseBackstop()
        }
        note("sound: \(next.rawValue)\(next == .live ? ", own voice kept out by: \(echo.rawValue)" : ""); \(route)")
    }

    /// The best way there is, on the route in use, of keeping mind's voice out of what it hears.
    private func plannedEcho() -> Echo {
        if let forcedEcho, forcedEcho != .session {
            return forcedEcho
        }
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs.map(\.portType)
        if !outputs.isEmpty, outputs.allSatisfy({ $0 == .headphones }) {
            return .apart
        }
        if session.isEchoCancelledInputEnabled {
            return .session
        }
        if forcedEcho == .session {
            return .none
        }
        // Another speaker, across the room or in a car, is too far for the engine to take out.
        return outputs.allSatisfy({ $0 == .builtInSpeaker || $0 == .builtInReceiver }) ? .voice : .none
    }

    private func run(microphone: Bool) throws {
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        if microphone {
            let input = engine.inputNode
            if echo == .voice {
                do {
                    try input.setVoiceProcessingEnabled(true)
                    // Left as it is, it turns everything else on the iPhone down for as long as it runs.
                    input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
                } catch {
                    note("sound: voice processing would not start: \(error.localizedDescription)")
                    echo = .none
                }
            }
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw Trouble(message: "No microphone is available.")
            }
            if let tap {
                input.installTap(onBus: 0, bufferSize: 2048, format: format, block: tap)
                tapped = true
            }
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: Self.format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            if tapped {
                engine.inputNode.removeTap(onBus: 0)
                tapped = false
            }
            throw error
        }
        self.engine = engine
        self.player = player
        isHearing = microphone
        if !microphone {
            // Silence, played without end: an app that is playing is let run while it is off the screen.
            player.scheduleBuffer(Self.silence, at: nil, options: .loops)
            player.play()
        }
    }

    private func halt() {
        if let engine {
            if tapped {
                engine.inputNode.removeTap(onBus: 0)
            }
            player?.stop()
            if engine.isRunning {
                engine.stop()
            }
        }
        tapped = false
        engine = nil
        player = nil
        isHearing = false
    }

    // MARK: Getting the sound back

    private func delay() -> Double {
        let steps = [0.5, 1, 2, 4, 8, 15, 30]
        return steps[min(attempts, steps.count - 1)]
    }

    private func mend(after seconds: Double) {
        mending?.cancel()
        mending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.mending = nil
            let next = self.wanted
            guard next != .none else { return }
            if self.interrupted, self.waits < 4, AVAudioSession.sharedInstance().isOtherAudioPlaying {
                // Whatever took the sound is still talking. It is left to finish, within reason.
                self.waits += 1
                self.mend(after: 1.5)
                return
            }
            do {
                try self.take(next)
                self.attempts = 0
                self.interrupted = false
                if next == .live {
                    self.reportedLost = false
                    self.turned(.back)
                }
            } catch {
                self.attempts += 1
                self.note("sound: still not back (\(error.localizedDescription)), trying again in \(self.delay()) s")
                if next == .live, !self.reportedLost {
                    self.reportedLost = true
                    self.turned(.lost("Something else has the microphone."))
                }
                self.mend(after: self.delay())
            }
        }
    }

    private func watch() {
        guard watchers.isEmpty else { return }
        let centre = NotificationCenter.default
        watchers.append(centre.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            let why = (note.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt) ?? 0
            Task { @MainActor [weak self] in
                self?.interruption(began: began, reason: why)
            }
        })
        watchers.append(centre.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            let which = (note.object as AnyObject?).map { ObjectIdentifier($0) }
            Task { @MainActor [weak self] in
                self?.reconfigured(which)
            }
        })
        watchers.append(centre.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.wanted != .none else { return }
                self.note("sound: the system's sound services started again")
                self.lose("The \(Device.name)'s sound started again.")
                self.mend(after: 0.5)
            }
        })
        watchers.append(centre.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let why = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
            Task { @MainActor [weak self] in
                self?.rerouted(reason: why)
            }
        })
        watchers.append(centre.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.cameForward()
            }
        })
    }

    private func lose(_ why: String) {
        isHearing = false
        guard shape == .live || wanted == .live, !reportedLost else { return }
        reportedLost = true
        turned(.lost(why))
    }

    private func interruption(began: Bool, reason: UInt) {
        guard wanted != .none else { return }
        if began {
            interrupted = true
            note("sound: taken away by something else (reason \(reason))")
            lose("Something else has the microphone: a call, Siri or another app.")
            // The end of it is not always told: Siri keeps its answer on the screen and says nothing of
            // being done. So the sound is asked for again before long, and now and then after that.
            attempts = 2
            waits = 0
            mend(after: 3)
        } else {
            note("sound: given back")
            attempts = 0
            mend(after: 0.4)
        }
    }

    private func reconfigured(_ which: ObjectIdentifier?) {
        guard !configuring, !interrupted, let engine, which == ObjectIdentifier(engine), wanted != .none else { return }
        note("sound: the engine was set up afresh under us, running: \(engine.isRunning); \(route)")
        isHearing = false
        mend(after: 0.25)
    }

    private func rerouted(reason: UInt) {
        guard shape == .live, !configuring, !interrupted else { return }
        let next = plannedEcho()
        // Reason 3 is the session being shaped, which is mind's own doing each time it is set up.
        guard reason != 3 || next != echo else { return }
        note("sound: the route changed (reason \(reason)); \(route)")
        if next != echo, mending == nil {
            mend(after: 0.4)
        }
    }

    private func cameForward() {
        let next = wanted
        guard next != .none, mending == nil || interrupted else { return }
        let running = engine?.isRunning ?? false
        if interrupted || next != shape || ((next == .live || next == .quiet) && !running) {
            note("sound: in front again and not as it should be, setting it up")
            attempts = 0
            mend(after: 0.15)
        }
    }

    private func holdBackstop() {
        guard backstop == .invalid else { return }
        // A little grace from the system as well, in case the silence is refused.
        backstop = UIApplication.shared.beginBackgroundTask(withName: "mind work") { [weak self] in
            Task { @MainActor [weak self] in
                self?.releaseBackstop()
            }
        }
    }

    private func releaseBackstop() {
        guard backstop != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backstop)
        backstop = .invalid
    }

    // MARK: Sounds

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private static let silence: AVAudioPCMBuffer = {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
        buffer.frameLength = 44_100
        return buffer
    }()

    private static let wake = tones([(660, 0.07), (990, 0.09)])
    private static let rest = tones([(990, 0.07), (660, 0.09)])
    private static let shut = tones([(520, 0.12)])

    /// Soft notes one after another, each swelling and fading so that none of them clicks.
    private static func tones(_ notes: [(hertz: Double, seconds: Double)]) -> AVAudioPCMBuffer {
        let rate = format.sampleRate
        let total = notes.reduce(0) { $0 + Int($1.seconds * rate) }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(total, 1)))!
        buffer.frameLength = AVAudioFrameCount(total)
        guard let samples = buffer.floatChannelData?[0] else { return buffer }
        var at = 0
        for note in notes {
            let length = Int(note.seconds * rate)
            for index in 0..<length {
                let place = Double(index) / Double(max(length - 1, 1))
                let swell = sin(.pi * place)
                samples[at + index] = Float(sin(2 * .pi * note.hertz * Double(index) / rate) * swell * 0.16)
            }
            at += length
        }
        return buffer
    }
}

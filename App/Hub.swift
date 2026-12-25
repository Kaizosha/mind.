import AVFoundation
import Observation
import Speech
import UIKit

/// Holds the parts of the app together: the choices, the agent, its voice, and its link to the Pilot.
@MainActor
@Observable
final class Hub {
    /// The one there is. A window makes it, and so does a button in the Live Activity when the system has
    /// started the app for that alone.
    static let shared = Hub()

    let preferences: Preferences
    let agent: Agent
    let listener: Listener
    let launch: Launch
    /// The conversations kept on this device.
    let library: Library

    /// The conversation in hand, as it is kept. It joins the library once something has been asked in it.
    private(set) var talk = Talk()

    /// What the Pilot said about itself when last asked. Nil when it did not answer.
    private(set) var pilot: PilotStatus?
    /// Whether the Pilot has been asked at all yet.
    private(set) var pilotChecked = false
    /// Whether the Pilot is being started right now.
    private(set) var startingPilot = false
    /// Why the Pilot did not start, the last time mind tried.
    private(set) var pilotTrouble: String?
    /// What is being typed.
    var draft = ""
    /// Whether the person has turned the microphone off and kept the session. The Live Activity stays up
    /// and says so, and it or the app's own button turns the microphone on again.
    private(set) var isMuted = false
    /// What to do about a microphone that would not be turned on from the Live Activity.
    private(set) var microphoneTrouble: String?
    /// Set by the interface: brings the conversation onto the screen, when something asked for elsewhere begins.
    @ObservationIgnored var showSession: () -> Void = {}
    @ObservationIgnored private var watching: Task<Void, Never>?
    /// The Live Activity: what it is doing, on the Lock Screen and in the Dynamic Island.
    @ObservationIgnored private let activity = ActivityKeeper()
    /// When the piece of work in hand began.
    @ObservationIgnored private var workBegan: Date?

    @ObservationIgnored private let speaker = Speaker()
    /// The keeper of the sound: the microphone, the voice and the silence that keeps the app running.
    @ObservationIgnored private let air: Air
    /// A voice that is not mind's, for saying things out of the speaker in a trial run.
    @ObservationIgnored private let roomVoice = AVSpeechSynthesizer()
    @ObservationIgnored private let brake = VolumeBrake()
    /// Whether the sound is being held for work that the agent has said began.
    @ObservationIgnored private var holdsForWork = false
    @ObservationIgnored private var lostAt: Date?
    /// Counts the things said aloud, so that only the end of the latest one lets the microphone count again.
    @ObservationIgnored private var sayings = 0
    /// Set when the work was stopped by words that were still being said.
    @ObservationIgnored private var haltedBySaying = false
    @ObservationIgnored private var warmedAt = Date.distantPast
    /// What the voice did in a trial run, in order, for reading on a Mac afterwards.
    @ObservationIgnored private var voiceLines: [String] = []
    @ObservationIgnored private let launchedAt = Date()
    @ObservationIgnored private let client = PilotClient()
    @ObservationIgnored private var shape: String
    @ObservationIgnored private var isOnScreen = true
    /// Whether the app has left the screen since it was last in front. Only coming back from there counts
    /// as the person returning: a launch, or Control Centre pulled over the app, also makes it active.
    @ObservationIgnored private var wasAway = false
    @ObservationIgnored private var ranAtLaunch = false
    /// Set while the Pilot's own app is in front for the moment it takes to start. Coming back from that is
    /// not the person coming back.
    @ObservationIgnored private var expectsReturn = false
    /// What was heard and said aloud in the last piece of work, for the record of a trial run.
    @ObservationIgnored private var voiceNotes: [String: JSON] = [:]
    @ObservationIgnored private var listenedAt: Date?
    @ObservationIgnored private var followsActivity = false
    /// The wait before the conversation in hand is next written down.
    @ObservationIgnored private var keeping: Task<Void, Never>?

    /// - Parameter library: Where conversations are kept. Left out, it is where the launch says: on the
    ///   device, or nowhere for a check.
    init(launch: Launch = .current, library: Library? = nil) {
        self.launch = launch
        let preferences = Preferences(
            store: launch.forgetsChoices ? Preferences.scratch : .standard,
            overrides: launch.overrides,
            keeping: launch.keepsChoices
        )
        self.preferences = preferences
        if let library {
            self.library = library
        } else {
            switch launch.library {
            case .device:
                // Standing in as the host of its own unit tests, the app keeps nothing.
                self.library = Library(folder: Launch.current.isTesting ? nil : Library.folder)
            case .none:
                self.library = Library(folder: nil)
            case .sample:
                #if DEBUG
                self.library = Library(folder: nil, holding: Samples.talks())
                #else
                self.library = Library(folder: nil)
                #endif
            }
        }
        let air = Air()
        self.air = air
        listener = Listener(air: air)
        shape = preferences.conversationShape
        #if targetEnvironment(simulator)
        let siri = false
        #else
        let siri = true
        #endif
        let hands = Operator(pilot: client)
        // Read at every step, and not once for each request: turned on in the middle of work, it holds at once.
        hands.asksFirst = { preferences.confirms }
        agent = Agent(hands: hands) {
            Agent.Setup(
                engine: try preferences.engine(),
                hands: Operator.Options(
                    pictures: preferences.pictures,
                    scale: preferences.sharpPictures ? 2 : 1
                ),
                maxSteps: preferences.stepLimit,
                siri: siri,
                opensPlainly: true,
                device: UIDevice.current.userInterfaceIdiom == .pad ? "an iPad" : "an iPhone",
                system: "iOS " + UIDevice.current.systemVersion
            )
        }
        air.forcedEcho = launch.echo.flatMap(Air.Echo.init(rawValue:))
        air.note = { [weak self] line in
            self?.voiceLog(line)
        }
        agent.began = { [weak self] in
            guard let self else { return }
            self.workBegan = Date()
            self.speaker.hush()
            if !self.holdsForWork {
                self.holdsForWork = true
                self.air.need(.work)
            }
            // Work that is under way can be stopped by voice, so a resting microphone listens to everything again.
            self.listener.stir()
            if self.preferences.volumeStops {
                self.brake.arm()
            }
        }
        agent.ended = { [weak self] ending in
            self?.finished(ending)
        }
        agent.revive = { [weak self] in
            await self?.startPilot() ?? false
        }
        listener.willListen = { [weak self] in
            self?.speaker.hush()
            self?.voiceLog("the microphone is being opened")
        }
        listener.didListen = { [weak self] why in
            guard let self else { return }
            self.lostAt = nil
            self.voiceLog("the microphone is closed: " + why + (self.listener.problem.map { ". " + $0 } ?? ""))
        }
        listener.note = { [weak self] line in
            guard let self else { return }
            self.voiceLog(line + (line.hasPrefix("listening") || line.hasPrefix("resting") ? "; " + Self.battery : ""))
            if line.hasPrefix("the microphone is lost") {
                self.microphoneLost()
            } else if line.hasPrefix("the microphone is back") {
                self.lostAt = nil
            }
        }
        listener.called = { [weak self] in
            self?.air.chime(.wake)
        }
        listener.rested = { [weak self] in
            self?.air.chime(.rest)
        }
        listener.woke = { [weak self] in
            self?.warm()
        }
        listener.spokenOver = { [weak self] in
            // The person has begun to speak. mind stops talking and listens.
            self?.voiceLog("spoken over, so it stops talking")
            self?.speaker.hush()
        }
        listener.finished = { [weak self] words in
            self?.heard(words)
        }
        listener.hearing = { [weak self] words in
            self?.hearing(words)
        }
        listener.busy = { [weak self] in
            guard let self else { return false }
            return self.agent.isWorking || self.speaker.isSpeaking
        }
        speaker.reached = { [weak self] characters in
            self?.listener.speakingReached(characters)
        }
        brake.pressed = { [weak self] in
            self?.braked()
        }
        Summons.shared.answer = { [weak self] kind in
            self?.summoned(kind)
        }
        activity.note = { [weak self] line in
            self?.voiceLog(line)
        }
        activity.again = { [weak self] in
            self?.showActivity()
        }
        activity.removed = { [weak self] in
            // Swiped off the Lock Screen, or ended by the system after its hours. A session that was only
            // waiting there with its microphone off is over.
            self?.isMuted = false
            self?.microphoneTrouble = nil
        }
        // What an earlier run left on the screen is taken up. A session whose microphone was turned off is
        // still there and still paused. Anything else is ended when the app first shows how it stands.
        isMuted = activity.adopt()?.phase == .muted
        ActivityCommands.stop = { [weak self] in
            await self?.stoppedFromActivity()
        }
        ActivityCommands.microphone = { [weak self] on in
            await self?.switchedFromActivity(on)
        }
        ActivityCommands.end = { [weak self] in
            await self?.endedFromActivity()
        }
        ActivityCommands.answer = { [weak self] question, allowed in
            await self?.answeredFromActivity(question, allowed: allowed)
        }
        // With the Live Activity up, a step is asked about where the person is, and the app they are in
        // is not left for the question.
        hands.asksInPlace = { [weak self] in
            self?.activity.isShowing ?? false
        }
        followActivity()
        self.library.open()
        followTalk()
    }

    // MARK: Conversations

    /// Whether there is something under way to go back to: a session, with its microphone on or off, or work.
    var isLive: Bool {
        listener.isListening || isMuted || agent.isWorking
    }

    /// Writes the conversation in hand down as it grows.
    private func followTalk() {
        withObservationTracking {
            _ = agent.entries
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.keepSoon()
                self?.followTalk()
            }
        }
    }

    /// Keeps the conversation in hand a moment from now, and with it whatever else has changed by then. An
    /// answer comes a few words at a time, and is not written down at each of them.
    private func keepSoon() {
        guard keeping == nil else { return }
        keeping = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard let self, !Task.isCancelled else { return }
            self.keeping = nil
            self.keep()
        }
    }

    /// Keeps the conversation in hand as it stands, once something has been asked in it.
    private func keep() {
        keeping?.cancel()
        keeping = nil
        guard preferences.keepsConversations else { return }
        let lines = agent.entries.map { Talk.Line($0) }
        guard lines != talk.lines, lines.contains(where: { $0.kind == .person }) else { return }
        // Its name and its pin are changed on Home, on the copy that is kept.
        if let kept = library[talk.id] {
            talk.name = kept.name
            talk.pinned = kept.pinned
        }
        talk.lines = lines
        talk.changed = Date()
        if !agent.modelName.isEmpty {
            talk.model = preferences.modelTitle
        }
        library.keep(talk)
    }

    /// Takes up a conversation that was kept, where it was left. Work under way in another is stopped,
    /// and a session that is on carries over to this one.
    func open(_ id: UUID) {
        guard id != talk.id, let kept = library[id] else { return }
        keep()
        speaker.hush()
        agent.restore(kept.lines.map { Agent.Entry($0) })
        talk = kept
    }

    /// Deletes kept conversations. The one in hand is put down first.
    func remove(_ ids: Set<UUID>) {
        if ids.contains(talk.id) {
            putDown()
        }
        library.remove(ids)
    }

    func removeAll() {
        putDown()
        library.removeAll()
    }

    /// Puts the conversation in hand down without keeping it, and begins an empty one.
    private func putDown() {
        keeping?.cancel()
        keeping = nil
        speaker.hush()
        agent.startOver()
        talk = Talk()
    }

    // MARK: The Live Activity

    /// What the Lock Screen and the Dynamic Island should show now. Nil when there is nothing to show:
    /// no work under way, the microphone closed and no session kept, or the person has turned the Live
    /// Activity off.
    private var activityState: MindActivityAttributes.ContentState? {
        guard preferences.liveActivity else { return nil }
        var steps = 0
        for entry in agent.entries.reversed() {
            if entry.kind == .person { break }
            if entry.kind == .step { steps += 1 }
        }
        return ActivityPicture(
            phase: agent.phase,
            steps: steps,
            since: workBegan,
            listening: listener.isListening,
            resting: listener.isResting,
            waiting: listener.waitingFor != nil,
            muted: isMuted,
            trouble: microphoneTrouble
        ).state
    }

    /// Keeps the Live Activity in step with the work and the microphone, from now on.
    func followActivity() {
        guard !followsActivity else { return }
        followsActivity = true
        trackActivity()
    }

    private func trackActivity() {
        withObservationTracking {
            _ = activityState
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.showActivity()
                self?.trackActivity()
            }
        }
    }

    /// - Parameter inFront: Whether the app is known to be on the screen. Left out, an app that is not
    ///   behind counts: one that is still coming up is neither, and the system decides.
    private func showActivity(inFront: Bool? = nil) {
        activity.sounds = preferences.voiceSounds
        // A question that mind is coming to the front to ask is not announced where the person was.
        var announcing = true
        if case .asking(let approval) = agent.phase {
            announcing = !approval.comesForward
        }
        activity.show(activityState, inFront: inFront ?? (UIApplication.shared.applicationState != .background), announcing: announcing)
    }

    /// The person turned the Live Activity on or off.
    func liveActivityChoiceChanged() {
        showActivity()
    }

    /// Stop, in the Live Activity. It stops the work. With none under way it turns the microphone off, as
    /// the button beside it does.
    private func stoppedFromActivity() async {
        voiceLog("stopped from the Live Activity")
        if agent.isWorking {
            agent.stop(because: "Stopped from the Lock Screen.")
        } else if listener.isListening {
            speaker.hush()
            isMuted = true
            listener.cancel(because: "turned off from the Live Activity")
        }
        showActivity()
        await activity.settled()
    }

    /// Mic Off and Mic On, in the Live Activity. Off keeps the session: the activity stays, and says the
    /// microphone is off. On opens it again from wherever the person is, the Lock Screen included.
    private func switchedFromActivity(_ on: Bool) async {
        voiceLog("the microphone was turned \(on ? "on" : "off") from the Live Activity")
        if on {
            if await !listen() {
                // It would not open from here. The session stays as it was, and the activity says what to do.
                isMuted = true
                microphoneTrouble = "open mind. to turn it on"
            }
        } else {
            isMuted = true
            microphoneTrouble = nil
            if listener.isListening {
                speaker.hush()
                // Turned off, as against finished with: what was being said is not taken as a request.
                listener.cancel(because: "turned off from the Live Activity")
            }
        }
        showActivity()
        // The system runs the app for the button and no longer. What it did has to show before then.
        await activity.settled()
    }

    private func endedFromActivity() async {
        voiceLog("the session was ended from the Live Activity")
        endSession()
        showActivity()
        await activity.settled()
    }

    /// Allow and Don’t Allow, in the Live Activity. The answer is for the question the activity was showing
    /// and for no other: one that comes late, after that step was answered or given up, changes nothing.
    /// This is a tap of the person's own, as the button in the app is. Nothing said aloud comes this way.
    private func answeredFromActivity(_ question: String, allowed: Bool) async {
        if case .asking(let approval) = agent.phase, approval.id.uuidString == question {
            voiceLog("a step was \(allowed ? "allowed" : "refused") from the Live Activity")
            agent.decide(allowed)
        } else {
            voiceLog("an answer came from the Live Activity for a question that no longer waits")
        }
        showActivity()
        await activity.settled()
    }

    // MARK: What is said aloud

    /// Words are coming in. The ones that mean stop are acted on before the person has finished the breath.
    private func hearing(_ words: String) {
        guard !haltedBySaying, Spoken.stopsAtOnce(words, working: agent.isWorking) else { return }
        haltedBySaying = true
        agent.stop(because: "Stopped, as you said.")
    }

    /// Whether the person has allowed listening, without asking them.
    static var permissions: String {
        let speech = switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: "allowed"
        case .denied: "refused"
        case .restricted: "restricted"
        case .notDetermined: "not asked yet"
        @unknown default: "unknown"
        }
        let microphone = switch AVAudioApplication.shared.recordPermission {
        case .granted: "allowed"
        case .denied: "refused"
        case .undetermined: "not asked yet"
        @unknown default: "unknown"
        }
        return "speech recognition \(speech), microphone \(microphone)"
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SS"
        return formatter
    }()

    /// How full the battery is, for seeing what an open microphone costs.
    private static var battery: String {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        guard level >= 0 else { return "battery not known" }
        let charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
        return "battery \(Int((level * 100).rounded()))%" + (charging ? ", charging" : "")
    }

    /// Keeps a line about the voice, where a Mac can read it afterwards: when the microphone opened, rested,
    /// was lost and why. The words that were heard and said are kept only in a trial run. Otherwise the
    /// line says how many there were.
    private func voiceLog(_ line: String, words: String? = nil) {
        var entry = Self.clock.string(from: Date()) + String(format: " +%.1f ", Date().timeIntervalSince(launchedAt)) + line
        if let words {
            entry += launch.traces ? ": " + words : " (\(words.split(separator: " ").count) words)"
        }
        voiceLines.append(entry)
        if voiceLines.count > 600 {
            voiceLines.removeFirst(voiceLines.count - 600)
        }
        guard !launch.isTesting, let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let record = JSON.array(voiceLines.map { .string($0) })
        try? record.data.write(to: folder.appendingPathComponent("voice.json"), options: .atomic)
    }

    /// Something else has the microphone. If it is not back soon and mind is not on the screen, the
    /// person is told: they may be talking to a microphone that is not hearing them.
    private func microphoneLost() {
        let since = Date()
        lostAt = since
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(40))
            guard let self, self.lostAt == since, self.listener.isListening, !self.isOnScreen, self.preferences.notifies else { return }
            Notifier.post(title: "mind. is not hearing you", body: "Something else has the microphone, and it is taken back when it is free. Open the app to try now.")
        }
    }

    /// Something was said, and the person has paused after it.
    private func heard(_ words: String) {
        voiceLog("heard", words: words)
        voiceNotes = ["heard": .string(words)]
        if let listenedAt {
            voiceNotes["listenedFor"] = JSON(Date().timeIntervalSince(listenedAt))
        }
        var asking = false
        if case .asking = agent.phase {
            asking = true
        }
        let halted = haltedBySaying
        haltedBySaying = false
        switch Spoken.meaning(of: words, asking: asking) {
        case .halt:
            let had = agent.isWorking || halted
            speaker.hush()
            agent.stop(because: "Stopped, as you said.")
            if had {
                say("Stopped.")
            }
        case .sleep:
            // Enough for now. The microphone stays open where it can, and waits for its name.
            speaker.hush()
            listener.rest()
        case .close:
            // The session is kept: the Live Activity says the microphone is off, and turns it on again.
            speaker.hush()
            isMuted = listener.keeps
            listener.cancel(because: "told to stop listening")
        case .request(let text):
            adoptChoices()
            agent.send(text)
        }
    }

    /// Says something aloud, when answers are read aloud. While the microphone is kept open it is held
    /// meanwhile, so that mind does not take its own voice for the person's.
    private func say(_ text: String, then: @escaping @MainActor () -> Void = {}) {
        guard preferences.speaksAnswers else {
            then()
            return
        }
        sayings += 1
        let mine = sayings
        let text = text.trimmed
        let live = listener.isListening
        // Whether the person can be heard while mind talks, because its own voice is kept out of the
        // microphone. Then they can speak over it, and it stops to listen.
        let together = live && air.echo != .none
        if live {
            if together {
                listener.speaking(text)
            } else {
                listener.hold()
            }
        }
        voiceLog("saying" + (live ? (together ? ", still hearing" : ", microphone held") : ""), words: text.clipped(to: 120))
        air.need(.speech)
        speaker.say(text) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else {
                    then()
                    return
                }
                self.air.release(.speech)
                if live, self.sayings == mine {
                    if together {
                        self.listener.spoke()
                    } else {
                        // A moment for the sound to die away in the room before the microphone counts again.
                        try? await Task.sleep(for: .milliseconds(250))
                        if self.sayings == mine {
                            self.listener.resume()
                        }
                    }
                }
                then()
            }
        }
    }

    /// A volume button was pressed while mind was at work.
    private func braked() {
        guard preferences.volumeStops, agent.isWorking else { return }
        // Not when it was mind itself at the buttons, for a task that asked for the volume to be changed.
        if agent.entries.suffix(3).contains(where: { $0.kind == .step && $0.text.hasPrefix("Volume") }) {
            return
        }
        agent.stop(because: "Stopped, because a volume button was pressed.")
        say("Stopped.")
    }

    /// A shortcut asked for mind: from the Action Button, Siri or the Shortcuts app.
    private func summoned(_ kind: Summons.Kind) {
        Task {
            // The shortcut can arrive a moment before the app is all the way in front.
            let front = Date().addingTimeInterval(3)
            while UIApplication.shared.applicationState != .active, Date() < front {
                try? await Task.sleep(for: .milliseconds(50))
            }
            showSession()
            switch kind {
            case .listen:
                openMicrophone()
            case .ask(let task):
                ask(task)
            }
        }
    }

    /// Gets the model ready while the person is still speaking or typing: the connection it will be asked
    /// over is opened, or the model on the phone is brought into memory.
    func warm() {
        guard !agent.isWorking, Date().timeIntervalSince(warmedAt) > 30, let engine = try? preferences.engine() else { return }
        warmedAt = Date()
        Task.detached(priority: .userInitiated) {
            await engine.warm()
        }
    }

    // MARK: What the person does

    func submit() {
        let text = draft.trimmed
        guard !text.isEmpty else { return }
        draft = ""
        ask(text)
    }

    func ask(_ text: String) {
        adoptChoices()
        speaker.hush()
        voiceNotes = [:]
        agent.send(text)
    }

    /// A tap on the microphone: opens it, wakes it when it is resting, and turns it off when it is awake.
    func toggleListening() {
        if listener.isListening {
            if listener.isResting {
                listener.stir()
                air.chime(.wake)
                return
            }
            closeMicrophone()
        } else {
            Task { await listen() }
        }
    }

    /// Opens the microphone with the person's choices. True when it is open at the end of that.
    @discardableResult
    func listen() async -> Bool {
        guard !listener.isListening else { return true }
        guard launch.voice else { return false }
        if UIApplication.shared.applicationState == .background, !launch.pretends, !Self.mayListen {
            // Asked for from the Lock Screen. iOS asks the person for the microphone only with the app in
            // front, so from here it is either allowed already or it is not to be had.
            voiceLog("did not start: " + Self.permissions)
            return false
        }
        adoptChoices()
        listenedAt = Date()
        haltedBySaying = false
        listener.keeps = preferences.keepsListening
        // In a session a short pause is enough: what is cut off can simply be added. A single request
        // has no second chance, so it is given longer.
        listener.pause = preferences.keepsListening ? 0.6 : 1.0
        listener.attention.afterQuiet = preferences.afterQuiet
        listener.attention.linger = launch.linger ?? 30
        listener.gates = launch.gates
        listener.deaf = launch.deaf
        air.chimes = preferences.voiceSounds
        warm()
        voiceLog("asked to listen, " + (preferences.keepsListening ? "kept open" : "for one request") + "; " + Self.permissions)
        if launch.pretends {
            // A check of what an open microphone shows: everything goes as if it listened, and none is opened.
            listener.rehearse(keeps: preferences.keepsListening)
        } else {
            await listener.start()
        }
        guard listener.isListening else {
            voiceLog("did not start: " + (listener.problem ?? "no reason given"))
            return false
        }
        isMuted = false
        microphoneTrouble = nil
        rehearse()
        return true
    }

    /// Whether the person has already allowed both things that listening takes.
    private static var mayListen: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }

    // MARK: Being ready

    /// What it has of what it takes to be asked anything, read afresh each time.
    var readiness: Readiness {
        Readiness(
            model: preferences.modelReadiness(),
            voice: Readiness.Voice(
                speech: SFSpeechRecognizer.authorizationStatus(),
                microphone: AVAudioApplication.shared.recordPermission,
                opens: launch.voice,
                pretends: launch.pretends
            )
        )
    }

    /// Whether Setup comes before what the person set out to do: while something it takes is missing, and
    /// whatever is ready until it has been seen.
    func setsUpFirst(for purpose: Readiness.Purpose) -> Bool {
        readiness.setsUpFirst(for: purpose, first: Startup.owesSetup(launch), told: launch.setup)
    }

    /// Setup is on the screen. From here on it comes up by itself only while something is missing.
    func sawSetup() {
        Startup.sawSetup(launch)
    }

    /// Asks iOS for speech recognition and then the microphone, as opening the microphone would, and
    /// opens nothing. iOS asks the person once. After that this only reads what they said.
    @discardableResult
    func allowListening() async -> Readiness.Voice {
        guard launch.voice, !launch.pretends else { return readiness.voice }
        _ = await Listener.allowed()
        voiceLog("asked for leave to listen; " + Self.permissions)
        return readiness.voice
    }

    /// Opens the microphone, or wakes it when it is open and resting. It never closes it.
    func openMicrophone() {
        if !listener.isListening {
            toggleListening()
        } else if listener.isResting {
            // Open already. Being called for wakes it.
            listener.stir()
            air.chime(.wake)
        }
    }

    /// The app's own microphone button, while the microphone is awake: what was heard is handed over and
    /// the microphone is turned off. Kept open, that pauses the session and does not end it: the Live
    /// Activity stays and says the microphone is off, and it or the button turns it on again.
    func closeMicrophone() {
        guard listener.isListening else { return }
        speaker.hush()
        isMuted = listener.keeps
        listener.stop()
    }

    /// Ends the session: the microphone is closed and the Live Activity goes with it. Work that is under
    /// way is not stopped by this.
    func endSession() {
        isMuted = false
        microphoneTrouble = nil
        guard listener.isListening else { return }
        speaker.hush()
        listener.cancel(because: "the session was ended")
    }

    /// Lets an open microphone rest now: it stays open and waits for its name.
    func restMicrophone() {
        listener.rest()
    }

    /// In a trial run, says what the command line asked to be said: into the microphone's sound without a
    /// sound being made, or out of the iPhone's speaker in a voice that is not mind's.
    private func rehearse() {
        let opened = Date()
        for line in launch.hears {
            Task { [weak self] in
                guard let self else { return }
                // The sound has a rate once some of it has arrived.
                var waited = 0
                while self.listener.sampleRate == 0, waited < 30 {
                    try? await Task.sleep(for: .milliseconds(100))
                    waited += 1
                }
                // Made ahead of its time, so that it is said when it was asked to be.
                let samples = await Rehearsal.voice(line.words, rate: self.listener.sampleRate)
                let left = line.after - Date().timeIntervalSince(opened)
                if left > 0 {
                    try? await Task.sleep(for: .seconds(left))
                }
                guard self.listener.isListening else { return }
                self.voiceLog(String(format: "trial: %.1f s of speech put into the microphone's sound", Double(samples.count) / max(self.listener.sampleRate, 1)), words: line.words)
                self.listener.inject(samples)
            }
        }
        for line in launch.plays {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(line.after))
                guard let self, self.listener.isListening else { return }
                self.voiceLog("trial: said out of the speaker", words: line.words)
                let utterance = AVSpeechUtterance(string: line.words)
                utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
                self.roomVoice.speak(utterance)
            }
        }
    }

    /// Begins a new conversation. The one in hand is kept as it stands.
    func startOver() {
        keep()
        speaker.hush()
        listener.cancel()
        agent.startOver()
        talk = Talk()
    }

    /// The choices may have changed in Settings. If they change what the model is told, the next request
    /// begins a new conversation.
    func adoptChoices() {
        guard !agent.isWorking, preferences.conversationShape != shape else { return }
        shape = preferences.conversationShape
        agent.settingsChanged()
    }

    // MARK: The app coming and going

    /// The app is in front.
    func cameToFront() {
        isOnScreen = true
        // A Live Activity can start only now, with the app in front.
        showActivity(inFront: true)
        if isMuted, microphoneTrouble != nil, !listener.isListening {
            // Mic On was pressed in the Live Activity and iOS would not open the microphone from there. The
            // person has come to the app for it, as the activity said to.
            Task { await listen() }
        }
        if wasAway {
            wasAway = false
            if expectsReturn {
                // Back from the moment the Pilot's own app was in front.
                expectsReturn = false
            } else {
                agent.personReturned()
            }
        }
        Task { await checkPilot() }
        if preferences.provider == .apple {
            // Nothing is sent anywhere by this, so it is done whenever the app comes up.
            warm()
        }
    }

    /// The app has left the screen.
    func leftTheScreen() {
        isOnScreen = false
        wasAway = true
    }

    /// Keeps asking after the Pilot while the app is on the screen: it can be started or stopped from the Mac at any time.
    func watchPilot() {
        guard watching == nil else { return }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if self.isOnScreen, !self.agent.isWorking {
                    await self.checkPilot()
                }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    func checkPilot() async {
        guard !startingPilot else { return }
        // Asked every few seconds: what has not changed is not set again, so nothing is redrawn for it.
        let found = try? await client.status()
        guard !startingPilot else { return }
        if found?.session != pilot?.session || found?.deviceName != pilot?.deviceName || found?.system != pilot?.system {
            pilot = found
        }
        if !pilotChecked {
            pilotChecked = true
        }
        if found != nil, pilotTrouble != nil {
            pilotTrouble = nil
        }
    }

    /// Starts the Pilot when it is not running, by opening its own app. The Pilot begins to serve, and puts
    /// mind back in front. True when it answers at the end of that.
    @discardableResult
    func startPilot() async -> Bool {
        if var status = try? await client.status() {
            pilot = status
            pilotChecked = true
            // It answers. If it has been at one step for a long time, anything more would only wait behind
            // that step, so it is given a little while to come free.
            let patience = Date().addingTimeInterval(25)
            while (status.busy ?? 0) > 20, Date() < patience {
                try? await Task.sleep(for: .seconds(1))
                status = (try? await client.status()) ?? status
            }
            if let busy = status.busy, busy > 20 {
                pilotTrouble = "The Pilot has been at one step for \(Int(busy)) seconds and is taking nothing more. It starts itself afresh if that goes on. Ask again in a minute."
                return false
            }
            pilotTrouble = nil
            return true
        }
        guard !startingPilot else { return false }
        guard PilotStarter.canOpen else {
            // This build may not open another app by itself. The person does it.
            pilot = nil
            pilotChecked = true
            #if targetEnvironment(simulator)
            pilotTrouble = "The Pilot is not running. In the simulator it is started from the Mac: run Scripts/pilot start."
            #else
            pilotTrouble = "The Pilot is not running. Open mindPilot-Runner from the Home Screen, and ask again when mind. is back in front."
            #endif
            return false
        }
        startingPilot = true
        defer { startingPilot = false }
        // Only the app in front may open another. Just after it is opened, mind is a moment short of being that.
        let front = Date().addingTimeInterval(2)
        while UIApplication.shared.applicationState != .active, Date() < front {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard UIApplication.shared.applicationState == .active else {
            pilotTrouble = "The Pilot is not running, and it can be started only while mind. is on the screen. Open the app and ask again."
            return false
        }
        // mind is off the screen for a moment, and has to keep running through it.
        air.need(.work)
        defer { air.release(.work) }
        var found: PilotStatus?
        for attempt in 1...2 {
            expectsReturn = true
            guard PilotStarter.open() else {
                expectsReturn = false
                pilot = nil
                pilotChecked = true
                pilotTrouble = "iOS would not open the Pilot’s own app. It may not be on this \(Device.name): install it from the Mac with Scripts/pilot start."
                return false
            }
            let patience = Date().addingTimeInterval(15)
            var left = false
            while found == nil, Date() < patience {
                try? await Task.sleep(for: .milliseconds(200))
                found = try? await client.status()
                let front = UIApplication.shared.applicationState == .active
                if !front {
                    left = true
                } else if left, found == nil, attempt == 1 {
                    // mind is in front again with no Pilot: its app gave the screen back because Apple's
                    // test tools never came to it. It has left, and is opened afresh.
                    break
                }
            }
            guard found == nil, attempt == 1, UIApplication.shared.applicationState == .active else { break }
            voiceLog("the Pilot's app opened and did not start; opening it afresh")
            // A moment for the one that did not start to be gone.
            try? await Task.sleep(for: .milliseconds(1200))
        }
        pilot = found
        pilotChecked = true
        guard found != nil else {
            pilotTrouble = "The Pilot’s app opened and did not start. After the \(Device.name) has been restarted it needs the Mac once: with both on the same Wi-Fi, run Scripts/pilot start there."
            if UIApplication.shared.applicationState != .active, preferences.notifies {
                // Its empty window is in front, and nothing will bring mind back by itself.
                Notifier.post(title: "The Pilot did not start", body: "Tap to go back to mind.")
            }
            return false
        }
        pilotTrouble = nil
        // The Pilot sends mind back to the front. It is given a moment to arrive before anything else is done.
        let arrival = Date().addingTimeInterval(4)
        while UIApplication.shared.applicationState != .active, Date() < arrival {
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    /// Does what was asked for on the command line, once.
    func runAtLaunch() async {
        guard !ranAtLaunch else { return }
        ranAtLaunch = true
        if let quits = launch.quits {
            // A trial's own end: nothing that was set for it is left running afterwards.
            Task {
                try? await Task.sleep(for: .seconds(quits))
                exit(0)
            }
        }
        if let task = launch.autorun {
            showSession()
            await checkPilot()
            // Asked for as the app comes up, it waits the moment it takes to be all the way in front, as a
            // request made by hand always is. From there the first look at the screen costs nothing.
            let front = Date().addingTimeInterval(2)
            while UIApplication.shared.applicationState != .active, Date() < front {
                try? await Task.sleep(for: .milliseconds(50))
            }
            ask(task)
            for addition in launch.additions {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(addition.after))
                    // Taken the way the microphone's words are, so that a trial run goes the same road.
                    self?.hearing(addition.words)
                    self?.heard(addition.words)
                }
            }
        } else if launch.listens {
            showSession()
            toggleListening()
        }
        #if DEBUG
        if let asks = launch.asks, launch.autorun == nil {
            let approval = Approval(action: asks.action, app: asks.app, weight: Risk.weight(of: asks.action))
            if let after = launch.asksAfter {
                // Asked later, it can be asked with the app behind, where the Live Activity is the place to
                // answer. The app is kept running for that long, as work under way would keep it.
                let held = UIApplication.shared.beginBackgroundTask(withName: "rehearsal")
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(after))
                    self?.agent.rehearse(asking: approval)
                    try? await Task.sleep(for: .seconds(20))
                    UIApplication.shared.endBackgroundTask(held)
                }
            } else {
                showSession()
                agent.rehearse(asking: approval)
            }
        }
        #endif
    }

    private func finished(_ ending: Agent.Ending) {
        brake.disarm()
        workBegan = nil
        // Written down now, and not a moment from now: the app may be put away straight after the answer.
        keep()
        switch ending {
        case .answered(let text):
            if preferences.speaksAnswers {
                let began = Date()
                say(text) { [weak self] in
                    guard let self else { return }
                    if self.launch.traces {
                        // Written again now that the answer has been said, with how long saying it took.
                        self.voiceNotes["spokeFor"] = JSON(Date().timeIntervalSince(began))
                        Trace.write(self.agent, ending: ending, notes: self.voiceNotes)
                    }
                }
            }
            if !isOnScreen, preferences.notifies {
                Notifier.post(title: "mind.", body: text)
            }
        case .failed(let why):
            if listener.isListening {
                // In a session the person may not be looking. They are told aloud that it did not work.
                say(why.clipped(to: 220))
            }
            if !isOnScreen, preferences.notifies {
                Notifier.post(title: "mind. stopped", body: why)
            }
        case .stopped:
            break
        }
        // The work is over, and an open microphone stays awake a while for what the person says next. The
        // sound is let go of last: the voice has asked for it by now, and the microphone keeps it anyway.
        listener.stir()
        if holdsForWork {
            holdsForWork = false
            air.release(.work)
        }
        if launch.traces {
            voiceNotes["permissions"] = .string(Self.permissions)
            if let pilotTrouble {
                voiceNotes["pilotTrouble"] = .string(pilotTrouble)
            }
            Trace.write(agent, ending: ending, notes: voiceNotes)
            // The Pilot's own account of itself goes into the record too, once it has answered.
            Task { [self] in
                guard let said = try? await client.diagnostics() else { return }
                for (name, value) in said {
                    voiceNotes["pilot." + name] = .string(value)
                }
                Trace.write(agent, ending: ending, notes: voiceNotes)
            }
        }
        Task { await checkPilot() }
    }
}

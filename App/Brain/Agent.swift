import Foundation
import Observation

/// Takes what the person asks, and goes back and forth between the model and the phone until it is done.
@MainActor
@Observable
final class Agent {
    enum Phase: Equatable {
        case idle
        /// Waiting for the model.
        case thinking
        /// Doing something on the phone, or waiting for the network. The words say what.
        case acting(String)
        /// Waiting for the person to allow a step.
        case asking(Approval)
        /// Held because the person came back to look.
        case paused
    }

    struct Entry: Identifiable, Equatable {
        enum Kind: Equatable {
            case person
            case reply
            /// Something done on the phone.
            case step
            case note
            case problem
        }

        let id = UUID()
        var kind: Kind
        var text: String
    }

    /// How a piece of work ended, for whoever speaks it or posts a notification.
    enum Ending: Equatable {
        case answered(String)
        case stopped
        case failed(String)
    }

    struct Setup {
        var engine: any Engine
        var hands = Operator.Options()
        /// How many times the model may be asked in one piece of work.
        var maxSteps = 40
        var siri = false
        /// Whether a request that is only to open an app is carried out without the model.
        var opensPlainly = false
        /// What to call the phone when telling the model about it.
        var device = "an iPhone"
        var system = "iOS"
    }

    private(set) var phase: Phase = .idle
    private(set) var entries: [Entry] = []
    /// Tokens used in this conversation.
    private(set) var usage = EngineUsage()
    /// The model in use, once a conversation has begun.
    private(set) var modelName = ""

    var isWorking: Bool { work != nil }

    /// Called when work begins and when it ends, so the app can stay awake in between and speak the answer.
    var began: () -> Void = {}
    var ended: (Ending) -> Void = { _ in }
    /// Called with each piece of an answer as it is written.
    var heard: (String) -> Void = { _ in }
    /// Called when the Pilot does not answer, to start it. True when it answers afterwards.
    var revive: () async -> Bool = { false }

    /// One part of a piece of work and how long it took, for finding what is slow.
    struct Lap: Equatable {
        var what: String
        var seconds: Double
    }

    /// The parts of the last piece of work, in order.
    private(set) var laps: [Lap] = []

    /// What the model is told of the screen when there is no Pilot to read it. It says how the Pilot is
    /// started in this build: the model passes that on, and must not send anyone to a button that is not there.
    static func handless(_ way: PilotStarter.Way = PilotStarter.way) -> String {
        let device = Device.name
        let start: String
        switch way {
        case .mac:
            start = "In a simulator it is started from the person's Mac, with Scripts/pilot start."
        case .mind:
            start = "mind tried to start it and could not. The person can try again with Start the Pilot, in Preferences under The Pilot. After the \(device) has been restarted, the Pilot needs their Mac once."
        case .person:
            start = "The Pilot is an app of its own, called mindPilot-Runner, which only the person's Mac can put on the \(device), and this build of mind cannot open it for them. If it is on the \(device), they start it by opening mindPilot-Runner from the Home Screen, and then ask again. If it is not there, or the \(device) has been restarted since it last ran, it needs their Mac once. Setup, in Preferences under Get Help, shows whether it is running."
        }
        return "Screen: it cannot be read, because the Pilot is not running on this \(device). Nothing on the \(device) can be worked until it runs. " + start
    }

    private let hands: Operator
    private let setup: @MainActor () throws -> Setup

    private var engine: (any Engine)?
    private var system = ""
    private var tools: [ToolSpec] = []
    private var turns: [Turn] = []
    /// Screenshots sent in this conversation. Providers cap how many one request may hold.
    private var pictures = 0
    /// When the model was last asked. What a provider has read it keeps for five minutes from then, and
    /// reads again for a fraction of the price.
    private var askedAt: Date?
    /// Whether the job and the tools are being kept for an hour.
    private var lasting = false
    /// The time, which a check can move.
    var now: () -> Date = { .now }
    private var maxSteps = 40
    private var deviceName = "an iPhone"
    private var systemName = "iOS"

    private var work: Task<Void, Never>?
    /// Said by the person while work was under way, for the model to hear with its next results.
    private var waiting: [String] = []
    /// Said after the work in hand was told to stop and before it had. It begins afresh once that is out of the way.
    private var queued: [String] = []
    private var stopping = false
    /// Set while work winds up whose conversation has been put away meanwhile. Nothing of it is shown.
    private var forgotten = false
    /// Why the work was stopped, when it was not by the Stop button.
    private var stopNote: String?
    /// The model as it is being asked right now, so that it can be asked again when the person speaks.
    private var asking: Task<EngineReply, Error>?
    /// Set when the asking was called off because the person said something more.
    private var interrupted = false
    private var draft: Entry.ID?
    private var answer: CheckedContinuation<Bool, Never>?
    private var wantsPause = false
    private var resumed: CheckedContinuation<Void, Never>?

    init(hands: Operator, setup: @escaping @MainActor () throws -> Setup) {
        self.hands = hands
        self.setup = setup
        hands.ask = { [weak self] approval in
            await self?.ask(approval) ?? false
        }
    }

    // MARK: What the person does

    /// Takes something the person said or typed. While work is under way it is passed to the model with
    /// the next thing the model is told.
    func send(_ text: String) {
        let text = text.trimmed
        guard !text.isEmpty else { return }
        entries.append(Entry(kind: .person, text: text))
        if work != nil {
            if stopping {
                // The work in hand has been told to stop and is on its way out. This is not part of it.
                queued.append(text)
                return
            }
            waiting.append(text)
            if phase == .paused {
                resume()
            } else if let asking {
                // What the model is working out is out of date already. It is asked again, with these words.
                interrupted = true
                asking.cancel()
            }
            return
        }
        begin(text)
    }

    private func begin(_ text: String) {
        work = Task { [weak self] in
            await self?.carryOut(text)
            guard let self else { return }
            self.work = nil
            self.stopping = false
            self.forgotten = false
            if !self.queued.isEmpty {
                let next = self.queued.joined(separator: "\n")
                self.queued = []
                self.begin(next)
            }
        }
    }

    /// Stops the work in hand. What the phone has already done stays done. reason is shown in place of
    /// "Stopped." when something other than the Stop button did it.
    func stop(because reason: String? = nil) {
        guard let work else { return }
        if !stopping {
            stopNote = reason
        }
        stopping = true
        work.cancel()
        decide(false)
        wantsPause = false
        resumed?.resume()
        resumed = nil
    }

    /// Answers the question in phase .asking.
    func decide(_ allowed: Bool) {
        guard let answer else { return }
        self.answer = nil
        if case .asking = phase {
            // Closed now, and not when the work next takes its turn: whatever shows the question, the Live
            // Activity above all, must not go on offering an answer to one that has been given.
            phase = .thinking
        }
        answer.resume(returning: allowed)
    }

    /// Goes on after a pause.
    func resume() {
        wantsPause = false
        resumed?.resume()
        resumed = nil
    }

    /// The person came back to mind. If it is in the middle of working another app, it holds still
    /// until they say to go on: coming back is how a person on an iPhone reaches for the brake.
    func personReturned() {
        guard work != nil, !hands.isAsking, phase != .paused else { return }
        if case .asking = phase { return }
        wantsPause = true
    }

    /// Forgets the conversation and starts a new one with the settings as they are now.
    func startOver() {
        stop()
        engine = nil
        turns = []
        entries = []
        waiting = []
        queued = []
        pictures = 0
        usage = EngineUsage()
        modelName = ""
        hands.forget()
        // Work that was stopped just now takes a moment to wind up. What it would still write belongs to
        // the conversation that has gone.
        forgotten = work != nil
    }

    /// Takes up a conversation that was kept: what was said and done in it is shown again. The model has
    /// not seen it, so it is told what was said with the next thing that is asked.
    func restore(_ kept: [Entry]) {
        startOver()
        entries = kept
    }

    /// The settings that shape a conversation changed, so the next thing asked begins a new one.
    func settingsChanged() {
        guard work == nil else { return }
        engine = nil
        turns = []
        pictures = 0
        hands.forget()
    }

    // MARK: The work

    private func carryOut(_ text: String) async {
        var ending = await run(text)
        draft = nil
        phase = .idle
        waiting = []
        wantsPause = false
        interrupted = false
        defer { stopNote = nil }
        if forgotten {
            // Its conversation was put away while it wound up. However it ended, it was stopped.
            ending = .stopped
        } else {
            switch ending {
            case .answered:
                break
            case .stopped:
                entries.append(Entry(kind: .note, text: stopNote ?? "Stopped."))
            case .failed(let why):
                entries.append(Entry(kind: .problem, text: why))
            }
        }
        ended(ending)
    }

    private func run(_ text: String) async -> Ending {
        // A conversation that has grown long is put down, so requests stay quick and inside what a provider
        // takes. So is one with pictures in it that ended more than an hour ago: no provider still has it, and
        // reading it all again costs time and money for screens that are long gone.
        let left = pictures > 3 && isSettled && now().timeIntervalSince(askedAt ?? now()) > 3600
        if engine != nil, pictures > 60 || turns.count > 240 || left {
            engine = nil
            turns = []
            pictures = 0
        }
        let made: Setup
        do {
            made = try setup()
        } catch {
            return .failed(error.localizedDescription)
        }
        var record = ""
        if engine == nil {
            engine = made.engine
            system = Prompt.system(pictures: made.engine.sees && made.hands.pictures, siri: made.siri)
            tools = Toolbox.specs(siri: made.siri)
            modelName = made.engine.name
            hands.forget()
            // A model that is new to a conversation is told what was said in it before: one that was kept
            // and is taken up again, or one that goes on past a change of model.
            record = Prompt.record(of: entries)
        }
        // What may change from one request to the next without starting the conversation again.
        hands.options = made.hands
        hands.options.pictures = made.hands.pictures && (engine?.sees ?? false)
        maxSteps = max(made.maxSteps, 1)
        deviceName = made.device
        systemName = made.system
        guard let engine else { return .failed("No model is set up.") }
        began()
        laps = []
        hands.startTask()
        phase = .thinking

        var said = record.isEmpty ? text : record + "\n\n" + text
        var opening = made.opensPlainly ? AppDirectory.opened(by: Name.calls(text) ?? text) : nil
        // The app that longer words begin with, as "Open Settings and turn on Wi-Fi" does.
        var first = made.opensPlainly ? AppDirectory.begun(by: Name.calls(text) ?? text) : nil
        var steps = 0
        if made.opensPlainly, let answer = AppleBrief.clock(Name.calls(text) ?? text, now: now()) {
            // The phone's own clock settles this. No screen is read for it and no model is asked.
            turns.append(.person(said + "\n\n" + Prompt.moment(device: deviceName, system: systemName), screen: nil))
            turns.append(.model(text: answer, calls: [], provider: nil))
            settle(answer)
            if waiting.isEmpty {
                return .answered(answer)
            }
            said = waiting.joined(separator: "\n")
            waiting = []
        }
        conversation: while true {
            // A turn of the person's: what they said, and the screen as it is.
            var screen: ScreenView?
            var looked = Date()
            do {
                screen = try await hands.look()
            } catch is CancellationError {
                return .stopped
            } catch {
                // The Pilot does not answer. Where it can be started from here it is, and the screen is read again.
                let revived = await revive()
                lap("starting the Pilot", since: looked)
                looked = Date()
                if Task.isCancelled {
                    return .stopped
                }
                if revived {
                    screen = try? await hands.look()
                }
            }
            lap("look", since: looked)
            var told = said + "\n\n" + Prompt.moment(device: deviceName, system: systemName)

            if let app = opening, screen != nil, !hands.shows(app) {
                // Nothing here is for a model to work out, so none is waited for or paid for.
                opening = nil
                let acted = Date()
                let step = ToolCall(id: "opening", name: "open_app", input: ["name": .string(app)])
                let done = try? await hands.perform([step], looks: false) { [weak self] doing in
                    self?.show(doing)
                }
                lap("phone", since: acted)
                if Task.isCancelled {
                    return .stopped
                }
                guard done?.outcomes.first?.failed == false else {
                    // It did not open. What to do about that is for the model.
                    continue conversation
                }
                let answer = app + " is open."
                turns.append(.person(told, screen: nil))
                turns.append(.model(text: answer, calls: [], provider: nil))
                settle(answer)
                if waiting.isEmpty {
                    return .answered(answer)
                }
                said = waiting.joined(separator: "\n")
                waiting = []
                continue conversation
            }
            opening = nil

            if let app = first, screen != nil, hands.isBetweenApps, waiting.isEmpty {
                // To such words a model's whole first reply was to open that app, every time but one in the
                // runs that were recorded. So it is opened before the model is asked, and the model begins
                // with the app's screen: one asking less, and the phone moves at once.
                first = nil
                let acted = Date()
                let step = ToolCall(id: "opening", name: "open_app", input: ["name": .string(app)])
                let done = try? await hands.perform([step]) { [weak self] doing in
                    self?.show(doing)
                }
                lap("phone", since: acted)
                if Task.isCancelled {
                    // What was asked is kept, so that what is said next can go on from it.
                    if !forgotten {
                        turns.append(.person(told, screen: nil))
                    }
                    return .stopped
                }
                guard done?.outcomes.first?.failed == false, let shown = done?.screen else {
                    // It did not open. The model is asked as it would have been, with the screen as it is now.
                    continue conversation
                }
                screen = shown
                told += "\n\n" + Prompt.opened(app)
            }
            first = nil

            if screen?.image != nil {
                pictures += 1
            }
            // With no Pilot the model can still talk. It is told why it has no hands.
            turns.append(.person(told, screen: screen ?? ScreenView(text: Self.handless(), image: nil)))

            var paused = false
            steps: while true {
                if Task.isCancelled {
                    return .stopped
                }
                steps += 1
                if steps > maxSteps {
                    return .failed("Stopped after \(maxSteps) steps without finishing. Say “go on” to let it continue.")
                }
                // Anything the person has said since goes in front of the model with this asking.
                fold()
                phase = .thinking
                let reply: EngineReply
                let asked = Date()
                do {
                    reply = try await ask(engine)
                } catch {
                    if interrupted, !Task.isCancelled {
                        // The person spoke while the model was thinking. It is asked again, with their words,
                        // and the asking that was called off does not count as a step.
                        interrupted = false
                        lap("model, called off", since: asked)
                        steps -= 1
                        continue steps
                    }
                    return error is CancellationError || Task.isCancelled ? .stopped : .failed(error.localizedDescription)
                }
                interrupted = false
                lap("model", since: asked)
                usage.input += reply.usage.input
                usage.output += reply.usage.output
                usage.cached += reply.usage.cached
                settle(reply.text)

                switch reply.ending {
                case .cutShort:
                    // Left out of the conversation: a reply that stops in the middle of a call cannot be answered.
                    return .failed("The model's reply was cut off before it finished. Try asking again.")
                case .declined(let why):
                    return .failed("The model declined to go on\(why.map { " (\($0))" } ?? "").")
                case .finished:
                    turns.append(.model(text: reply.text, calls: [], provider: reply.provider))
                    if waiting.isEmpty {
                        return .answered(reply.text)
                    }
                    // The person said something as the model was finishing.
                    break steps
                case .wantsTools:
                    turns.append(.model(text: reply.text, calls: reply.calls, provider: reply.provider))
                    let done: Operator.Performance
                    let acted = Date()
                    do {
                        done = try await hands.perform(reply.calls) { [weak self] doing in
                            self?.show(doing)
                        }
                    } catch {
                        // Every call is answered, whatever happened, or the conversation could not go on.
                        let stopped = error is CancellationError || Task.isCancelled
                        let why = stopped ? "Stopped by the person. It may not have run." : "Not done: the Pilot could not be reached."
                        turns.append(.outcomes(reply.calls.map { ToolOutcome(id: $0.id, name: $0.name, text: why, failed: true) }, screen: nil, said: nil))
                        return stopped ? .stopped : .failed(error.localizedDescription)
                    }
                    lap("phone", since: acted)
                    if done.screen?.image != nil {
                        pictures += 1
                    }
                    let interjected = waiting.isEmpty ? nil : waiting.joined(separator: "\n")
                    waiting = []
                    turns.append(.outcomes(done.outcomes, screen: done.screen, said: interjected))
                    if wantsPause, !Task.isCancelled {
                        phase = .paused
                        await withCheckedContinuation { resumed = $0 }
                        if Task.isCancelled {
                            return .stopped
                        }
                        paused = true
                        break steps
                    }
                }
            }

            said = waiting.isEmpty ? "Go on." : waiting.joined(separator: "\n")
            waiting = []
            phase = .thinking
            if paused {
                // Back to the app it was working, before the fresh look at the top of the loop.
                do {
                    try await hands.returnToWork()
                } catch is CancellationError {
                    return .stopped
                } catch {
                    continue conversation
                }
            }
        }
    }

    /// Whether the model had finished with the last thing asked. What was stopped or failed can still be
    /// taken up where it was.
    private var isSettled: Bool {
        guard case .model(_, let calls, _) = turns.last else { return false }
        return calls.isEmpty
    }

    /// Puts what the person has said meanwhile into the last thing the model was told, which it has not
    /// answered yet. Nothing the model has already answered is changed.
    private func fold() {
        guard !waiting.isEmpty, let last = turns.indices.last else { return }
        let words = waiting.joined(separator: "\n")
        switch turns[last] {
        case .person(var text, let screen):
            // Their words go with their other words, before the note of the time.
            if let note = text.range(of: "\n\n(It is ", options: .backwards) {
                text.insert(contentsOf: "\n" + words, at: note.lowerBound)
            } else {
                text += "\n" + words
            }
            turns[last] = .person(text, screen: screen)
        case .outcomes(let outcomes, let screen, let said):
            let all = [said, words].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
            turns[last] = .outcomes(outcomes, screen: screen, said: all)
        case .model:
            return
        }
        waiting = []
    }

    /// Asks the model for its next step, showing its words as they come.
    private func ask(_ engine: any Engine) async throws -> EngineReply {
        let (stream, feed) = AsyncStream<EngineEvent>.makeStream()
        let showing = Task { [weak self] in
            for await event in stream {
                self?.hear(event)
            }
        }
        defer { feed.finish() }
        let time = now()
        if let askedAt {
            // Someone who came back within the hour is likely to again, and then an hour's keeping is worth
            // its price. It is begun and ended only when nothing is kept any more, so nothing is thrown away.
            switch time.timeIntervalSince(askedAt) {
            case ...300: break
            case ...3600: lasting = true
            default: lasting = false
            }
        }
        askedAt = time
        let request = EngineRequest(system: system, tools: tools, turns: turns, lasting: lasting)
        // In a task of its own, so that it can be called off without the work as a whole being stopped.
        let call = Task { try await engine.reply(to: request) { feed.yield($0) } }
        asking = call
        defer { asking = nil }
        do {
            let reply = try await withTaskCancellationHandler {
                try await call.value
            } onCancel: {
                call.cancel()
            }
            feed.finish()
            await showing.value
            return reply
        } catch {
            feed.finish()
            await showing.value
            dropDraft()
            throw error
        }
    }

    private func hear(_ event: EngineEvent) {
        guard !forgotten else { return }
        switch event {
        case .thinking:
            phase = .thinking
        case .text(let piece):
            if let draft, let index = entries.lastIndex(where: { $0.id == draft }) {
                entries[index].text += piece
            } else {
                let entry = Entry(kind: .reply, text: piece)
                entries.append(entry)
                draft = entry.id
            }
            heard(piece)
        case .again(let offline):
            dropDraft()
            phase = offline ? .acting("Waiting for the network") : .thinking
        }
    }

    /// Takes back what was shown of a reply that will not be finished.
    private func dropDraft() {
        guard let draft else { return }
        entries.removeAll { $0.id == draft }
        self.draft = nil
    }

    /// Replaces what was shown as it came with the reply as it ended up.
    private func settle(_ text: String) {
        guard !forgotten else {
            draft = nil
            return
        }
        let text = text.trimmed
        if let draft, let index = entries.lastIndex(where: { $0.id == draft }) {
            if text.isEmpty {
                entries.remove(at: index)
            } else {
                entries[index].text = text
            }
        } else if !text.isEmpty {
            entries.append(Entry(kind: .reply, text: text))
        }
        draft = nil
    }

    private func lap(_ what: String, since start: Date) {
        laps.append(Lap(what: what, seconds: Date().timeIntervalSince(start)))
    }

    private func show(_ doing: String) {
        phase = .acting(doing)
        if forgotten || entries.last?.kind == .step && entries.last?.text == doing {
            return
        }
        entries.append(Entry(kind: .step, text: doing))
    }

    private func ask(_ approval: Approval) async -> Bool {
        if Task.isCancelled {
            return false
        }
        phase = .asking(approval)
        let allowed = await withCheckedContinuation { answer = $0 }
        if !forgotten {
            entries.append(Entry(kind: .note, text: allowed ? "Allowed: \(approval.action)." : "Not allowed: \(approval.action)."))
        }
        phase = .thinking
        return allowed
    }

    #if DEBUG
    /// For checking the screens: asks about a step that does not exist, the way a real one is asked about,
    /// and writes down what the person said. Nothing is done either way.
    func rehearse(asking approval: Approval) {
        guard work == nil, phase == .idle else { return }
        Task {
            _ = await ask(approval)
            phase = .idle
        }
    }
    #endif

    /// For tests: lets work that was started run to its end.
    func finish() async {
        await work?.value
    }

    /// For tests and for keeping a record: the conversation as the model has it.
    var conversation: [Turn] { turns }

    /// What each trip to the Pilot in the last piece of work cost.
    var journal: [String] { hands.journal }
}

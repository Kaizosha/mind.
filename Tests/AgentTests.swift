import Foundation
import Testing
@testable import mind

/// A model that says what it was told to say, and keeps what it was asked.
final class ScriptedEngine: Engine, @unchecked Sendable {
    enum Step {
        case reply(EngineReply, pieces: [String] = [])
        /// Loses the network part of the way through its reply, and is asked again once it is told to go on.
        case offline(EngineReply, pieces: [String], until: AsyncStream<Void>)
        case failure(EngineError)
        /// Never answers. Only stopping the work ends it.
        case hang
    }

    let name = "scripted"
    let sees: Bool
    private let lock = NSLock()
    private var steps: [Step]
    private var asked: [EngineRequest] = []

    init(sees: Bool = true, _ steps: [Step]) {
        self.sees = sees
        self.steps = steps
    }

    var requests: [EngineRequest] {
        lock.withLock { asked }
    }

    func reply(to request: EngineRequest, events: @escaping @Sendable (EngineEvent) -> Void) async throws -> EngineReply {
        let step: Step = lock.withLock {
            asked.append(request)
            return steps.isEmpty ? .reply(.says("Out of script.")) : steps.removeFirst()
        }
        switch step {
        case .reply(let reply, let pieces):
            for piece in pieces {
                events(.text(piece))
            }
            return reply
        case .offline(let reply, let pieces, let back):
            for piece in pieces {
                events(.text(piece))
            }
            events(.again(offline: true))
            for await _ in back { break }
            events(.thinking)
            events(.text(reply.text))
            return reply
        case .failure(let error):
            throw error
        case .hang:
            try await Task.sleep(for: .seconds(600))
            throw CancellationError()
        }
    }
}

extension EngineReply {
    static func says(_ text: String) -> EngineReply {
        EngineReply(text: text, calls: [], provider: nil, ending: .finished, usage: EngineUsage(input: 10, output: 2, cached: 0))
    }

    static func calls(_ calls: [ToolCall], saying text: String = "") -> EngineReply {
        EngineReply(text: text, calls: calls, provider: nil, ending: .wantsTools, usage: EngineUsage(input: 10, output: 2, cached: 4))
    }
}

/// The screens the scripted phone shows: the Home Screen at the first look, and Settings after that.
private enum Screens {
    static let home = Fixture.screen(app: "com.apple.springboard", [Fixture.element("icon", "Settings", x: 60, y: 130)])
    static let settings = Fixture.screen(app: "com.apple.Preferences", changed: true, [
        Fixture.element("button", "General", x: 200, y: 300),
        Fixture.element("button", "Erase All Content", x: 200, y: 500),
    ])
}

@MainActor
struct AgentTests {

    final class Kit {
        let agent: Agent
        let pilot: FakePilot
        let engine: ScriptedEngine
        let hands: Operator
        var endings: [Agent.Ending] = []
        var began = 0

        @MainActor
        init(_ steps: [ScriptedEngine.Step], sees: Bool = true, maxSteps: Int = 40, opensPlainly: Bool = false, pilot answer: (@Sendable (PilotRequest, Int) throws -> PilotResponse)? = nil) {
            let pilot = FakePilot(answer ?? { request, index in
                Fixture.done(request, screen: index == 0 ? Screens.home : Screens.settings)
            })
            let engine = ScriptedEngine(sees: sees, steps)
            let hands = Operator(pilot: pilot, ownBundle: "org.kaizosha.mind")
            hands.isInFront = { false }
            self.pilot = pilot
            self.engine = engine
            self.hands = hands
            agent = Agent(hands: hands) {
                Agent.Setup(engine: engine, maxSteps: maxSteps, opensPlainly: opensPlainly, device: "Test iPhone", system: "iOS 27.0")
            }
            agent.began = { [unowned self] in began += 1 }
            agent.ended = { [unowned self] in endings.append($0) }
        }
    }

    /// Lets the agent's work run until something is true of it.
    static func until(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<4000 where !condition() {
            try? await Task.sleep(for: .milliseconds(1))
        }
    }

    @Test func doesWhatIsAskedAndAnswers() async throws {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.says("Settings is open."), pieces: ["Settings ", "is open."]),
        ])
        kit.agent.send("  Open Settings ")
        #expect(kit.agent.isWorking)
        await kit.agent.finish()

        #expect(kit.endings == [.answered("Settings is open.")])
        #expect(kit.began == 1)
        #expect(kit.agent.phase == .idle)
        #expect(!kit.agent.isWorking)
        #expect(kit.agent.entries.map(\.kind) == [.person, .step, .reply])
        #expect(kit.agent.entries.map(\.text) == ["Open Settings", "Opening Settings", "Settings is open."])
        #expect(kit.agent.usage == EngineUsage(input: 20, output: 4, cached: 4))
        #expect(kit.agent.modelName == "scripted")

        // The phone was looked at, then worked.
        #expect(kit.pilot.requests.map { $0.actions.map(\.kind) } == [[], [.openApp]])

        // The model was told about its job once, and saw the screen each time.
        let requests = kit.engine.requests
        #expect(requests.count == 2)
        #expect(requests[0].system == requests[1].system)
        #expect(requests[0].system.contains("You are mind"))
        #expect(requests[0].tools.map(\.name).contains("open_app"))
        #expect(!requests[0].tools.map(\.name).contains("siri"))
        guard case .person(let said, let screen) = requests[0].turns[0] else {
            Issue.record("The first turn is not the person's.")
            return
        }
        #expect(said.hasPrefix("Open Settings\n\n(It is "))
        #expect(said.contains("Test iPhone, running iOS 27.0"))
        #expect(screen?.text.contains(#"1 icon "Settings""#) == true)
        #expect(screen?.image != nil)

        let turns = kit.agent.conversation
        #expect(turns.count == 4)
        guard case .outcomes(let outcomes, let after, let interjected) = turns[2] else {
            Issue.record("The third turn is not results.")
            return
        }
        #expect(outcomes == [ToolOutcome(id: "c1", name: "open_app", text: "Opened Settings.", failed: false)])
        #expect(after?.text.contains("General") == true)
        #expect(interjected == nil)
    }

    @Test func wordsSaidWhileTheModelThinksCallItOffAndAreAskedWith() async {
        // The model is still thinking about the first words when more arrive. What it was thinking about is
        // out of date, so that asking is called off and it is asked once more, with all of them.
        let kit = Kit([.hang, .reply(.says("Both done."))])
        kit.agent.send("Open Settings")
        await Self.until { kit.engine.requests.count == 1 }
        #expect(kit.agent.phase == .thinking)
        kit.agent.send("and turn on Wi-Fi")
        await Self.until { !kit.endings.isEmpty }
        #expect(kit.endings == [.answered("Both done.")])
        #expect(kit.engine.requests.count == 2)
        guard case .person(let said, _) = kit.engine.requests[1].turns.last else {
            Issue.record("The model was not asked with the person's turn last.")
            return
        }
        #expect(said.hasPrefix("Open Settings\nand turn on Wi-Fi\n\n(It is "))
        // One turn of the person's, not two: nothing was answered in between.
        #expect(kit.engine.requests[1].turns.count == 1)
        #expect(kit.agent.entries.map(\.kind) == [.person, .person, .reply])
        #expect(kit.agent.laps.map(\.what).contains("model, called off"))
    }

    @Test func whatWasShownOfAReplyGoesWhenTheNetworkDoes() async {
        let (back, network) = AsyncStream<Void>.makeStream()
        let kit = Kit([.offline(.says("Settings is open."), pieces: ["Settings", " is"], until: back)])
        kit.agent.send("Open Settings")
        await Self.until { kit.agent.phase == .acting("Waiting for the network") }
        #expect(kit.agent.phase == .acting("Waiting for the network"))
        #expect(kit.agent.entries.map(\.text) == ["Open Settings"])
        network.yield()
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Settings is open.")])
        #expect(kit.agent.entries.map(\.text) == ["Open Settings", "Settings is open."])
    }

    @Test func wordsSaidAfterAStepGoWithItsResults() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .hang,
            .reply(.says("General is open.")),
        ])
        kit.agent.send("Open Settings")
        await Self.until { kit.engine.requests.count == 2 }
        kit.agent.send("then go to General")
        await Self.until { !kit.endings.isEmpty }
        #expect(kit.endings == [.answered("General is open.")])
        #expect(kit.engine.requests.count == 3)
        guard case .outcomes(let outcomes, _, let said) = kit.engine.requests[2].turns.last else {
            Issue.record("The model was not asked with the results last.")
            return
        }
        #expect(outcomes.map(\.id) == ["c1"])
        #expect(said == "then go to General")
        // What the model had already answered is as it was.
        #expect(kit.engine.requests[2].turns.dropLast() == kit.engine.requests[1].turns.dropLast())
    }

    @Test func aCalledOffAskingIsNotCountedAsAStep() async {
        let kit = Kit([.hang, .reply(.says("Done."))], maxSteps: 1)
        kit.agent.send("Open Settings")
        await Self.until { kit.engine.requests.count == 1 }
        kit.agent.send("quickly")
        await Self.until { !kit.endings.isEmpty }
        #expect(kit.endings == [.answered("Done.")])
    }

    @Test func whatIsSaidAfterStopBeginsAfresh() async {
        let kit = Kit([.hang, .reply(.says("Notes is open."))])
        kit.agent.send("Do something long")
        await Self.until { kit.engine.requests.count == 1 }
        kit.agent.stop(because: "Stopped, as you said.")
        // Said before the stopped work has had the time to wind up. It is not part of that work.
        kit.agent.send("Open Notes")
        await Self.until { kit.endings.count == 2 }
        #expect(kit.endings == [.stopped, .answered("Notes is open.")])
        #expect(kit.began == 2)
        #expect(kit.agent.entries.map(\.text) == ["Do something long", "Open Notes", "Stopped, as you said.", "Notes is open."])
        #expect(kit.engine.requests.count == 2)
        #expect(kit.engine.requests[1].turns.count == 2)
        #expect(!kit.agent.isWorking)
    }

    @Test func aSecondRequestGoesOnInTheSameConversation() async {
        let kit = Kit([.reply(.says("Hello.")), .reply(.says("Still here."))])
        kit.agent.send("Hi")
        await kit.agent.finish()
        kit.agent.send("Are you there?")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Hello."), .answered("Still here.")])
        #expect(kit.engine.requests[1].turns.count == 3)
        #expect(kit.agent.entries.map(\.kind) == [.person, .reply, .person, .reply])
    }

    @Test func anAppIsOpenedWithoutTheModelWhenThatIsAllThatIsAsked() async {
        let kit = Kit([.reply(.says("It has a search field."))], opensPlainly: true)
        kit.agent.send("Hey mind, open Settings")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Settings is open.")])
        #expect(kit.engine.requests.isEmpty)
        #expect(kit.pilot.requests.map { $0.actions.map(\.kind) } == [[], [.openApp]])
        // Nobody reads the screen it leads to, so the answer does not wait for it.
        #expect(kit.pilot.requests.map { $0.observe != nil } == [true, false])
        #expect(kit.agent.entries.map(\.text) == ["Hey mind, open Settings", "Opening Settings", "Settings is open."])

        // The model hears of it with the next thing that is asked, and is shown the screen as it is then.
        kit.agent.send("What is on this page?")
        await kit.agent.finish()
        #expect(kit.pilot.requests[2].observe != nil)
        let turns = kit.engine.requests[0].turns
        #expect(turns.count == 3)
        guard case .person(let said, nil) = turns[0] else {
            Issue.record("The first turn is not the person's, or carries a screen.")
            return
        }
        #expect(said.hasPrefix("Hey mind, open Settings\n\n(It is "))
        #expect(turns[1] == .model(text: "Settings is open.", calls: [], provider: nil))
    }

    @Test func whatIsSaidWhileAnAppOpensGoesToTheModel() async {
        let kit = Kit([.reply(.says("General is open."))], opensPlainly: true)
        kit.agent.send("Open Settings")
        // Before the work has begun its first step.
        kit.agent.send("and tap General")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("General is open.")])
        #expect(kit.engine.requests.count == 1)
        guard case .person(let said, let screen) = kit.engine.requests[0].turns.last else {
            Issue.record("The last turn is not the person's.")
            return
        }
        #expect(said.contains("and tap General"))
        #expect(screen?.text.contains("General") == true)
    }

    /// What an app is called can also be the name of something in the app in front, and an app may not be there.
    @Test(arguments: ["a tab of that name", "settings of its own", "an app that does not open", "no Pilot"])
    func theModelIsAskedWhenOpeningIsNotPlain(_ why: String) async {
        let tab = Fixture.screen(app: "com.apple.podcasts", [Fixture.element("tab", "Music", x: 60, y: 780)])
        let kit = Kit([.reply(.says("Asked."))], opensPlainly: true) { request, _ in
            switch why {
            case "no Pilot": throw PilotUnreachable(detail: "Could not connect to the server.")
            case "an app that does not open" where !request.actions.isEmpty:
                return PilotResponse(ok: false, error: "It may not be installed.", notes: [], held: nil, observation: Screens.home, ms: 1)
            case "an app that does not open": return Fixture.done(request, screen: Screens.home)
            default: return Fixture.done(request, screen: tab)
            }
        }
        kit.agent.send(why == "settings of its own" ? "Open Settings" : "Open Music")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Asked.")])
        #expect(kit.engine.requests.count == 1)
    }

    @Test func theTimeIsToldWithoutAModelOrThePhone() async {
        let kit = Kit([.reply(.says("Nine hours ahead."))], opensPlainly: true)
        let then = Date(timeIntervalSince1970: 1_800_000_000)
        kit.agent.now = { then }
        kit.agent.send("Hey mind, what time is it?")
        await kit.agent.finish()
        let told = "It is \(then.formatted(date: .omitted, time: .shortened))."
        #expect(kit.endings == [.answered(told)])
        #expect(kit.engine.requests.isEmpty)
        #expect(kit.pilot.requests.isEmpty)
        #expect(kit.agent.entries.map(\.text) == ["Hey mind, what time is it?", told])

        // The model hears of it with the next thing that is asked.
        kit.agent.send("And in Tokyo?")
        await kit.agent.finish()
        #expect(kit.endings.last == .answered("Nine hours ahead."))
        let turns = kit.engine.requests[0].turns
        #expect(turns.count == 3)
        guard case .person(let said, nil) = turns[0] else {
            Issue.record("The first turn is not the person's, or carries a screen.")
            return
        }
        #expect(said.hasPrefix("Hey mind, what time is it?\n\n(It is "))
        #expect(turns[1] == .model(text: told, calls: [], provider: nil))
    }

    /// What the clock does not settle, and everything where this is not switched on, is for the model.
    @Test(arguments: ["What time is it in Tokyo?", "What time is my alarm set for?", "not switched on"])
    func whatTheClockDoesNotSettleGoesToTheModel(_ words: String) async {
        let kit = Kit([.reply(.says("Asked."))], opensPlainly: words != "not switched on")
        kit.agent.send(words == "not switched on" ? "What time is it?" : words)
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Asked.")])
        #expect(kit.engine.requests.count == 1)
    }

    /// "Open Settings and …": the app is opened before the model is asked, and the model begins with its screen.
    @Test func theAppThatLongerWordsBeginWithIsOpenedFirst() async {
        let kit = Kit([.reply(.says("General is there."))], opensPlainly: true)
        kit.agent.send("Hey mind, open Settings and tell me what is in it")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("General is there.")])
        // A look, then the opening with a look at what it led to. The model is asked once, and has nothing to open.
        #expect(kit.pilot.requests.map { $0.actions.map(\.kind) } == [[], [.openApp]])
        #expect(kit.pilot.requests.map { $0.observe != nil } == [true, true])
        #expect(kit.engine.requests.count == 1)
        #expect(kit.agent.entries.map(\.text) == ["Hey mind, open Settings and tell me what is in it", "Opening Settings", "General is there."])
        let turns = kit.engine.requests[0].turns
        #expect(turns.count == 1)
        guard case .person(let said, let screen) = turns[0] else {
            Issue.record("The first turn is not the person's.")
            return
        }
        #expect(said.hasPrefix("Hey mind, open Settings and tell me what is in it\n\n(It is "))
        #expect(said.hasSuffix(".)\n\n(mind has opened Settings for this already.)"))
        #expect(screen?.text.contains("General") == true)
    }

    /// Where the words may be about the app in front, or opening is not sure to be the first step, the model
    /// is asked first, as it always was.
    @Test(arguments: ["another app in front", "no Pilot", "an app that does not open", "a browser", "a question", "not switched on"])
    func theModelIsAskedFirstWhenTheFirstStepIsNotSure(_ why: String) async {
        let other = Fixture.screen(app: "com.apple.podcasts", [Fixture.element("tab", "Library", x: 60, y: 780)])
        let kit = Kit([.reply(.says("Asked."))], opensPlainly: why != "not switched on") { request, index in
            switch why {
            case "no Pilot": throw PilotUnreachable(detail: "Could not connect to the server.")
            case "an app that does not open" where !request.actions.isEmpty:
                return PilotResponse(ok: false, error: "It may not be installed.", notes: [], held: nil, observation: Screens.home, ms: 1)
            case "an app that does not open": return Fixture.done(request, screen: Screens.home)
            case "another app in front": return Fixture.done(request, screen: other)
            default: return Fixture.done(request, screen: index == 0 ? Screens.home : Screens.settings)
            }
        }
        let words = [
            "a browser": "Open Safari and look up the weather", "a question": "In Settings, how do I turn on Dark Mode?",
        ][why] ?? "Open Settings and turn on Dark Mode"
        kit.agent.send(words)
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Asked.")])
        #expect(kit.engine.requests.count == 1)
        // Nothing was opened before the asking, but for the app that would not open.
        #expect(kit.pilot.requests.filter { !$0.actions.isEmpty }.count == (why == "an app that does not open" ? 1 : 0))
        guard case .person(let said, _) = kit.engine.requests[0].turns.first else {
            Issue.record("The first turn is not the person's.")
            return
        }
        #expect(!said.contains("has opened"))
    }

    @Test func stoppingWhileTheAppOpensKeepsWhatWasAsked() async {
        let kit = Kit([.reply(.says("Going on."))], opensPlainly: true) { request, index in
            if !request.actions.isEmpty {
                // An app that takes its time to come up.
                Thread.sleep(forTimeInterval: 0.3)
            }
            return Fixture.done(request, screen: index == 0 ? Screens.home : Screens.settings)
        }
        kit.agent.send("Open Settings and turn on Dark Mode")
        await Self.until { kit.pilot.requests.count == 2 }
        kit.agent.stop()
        await kit.agent.finish()
        #expect(kit.endings == [.stopped])
        #expect(kit.engine.requests.isEmpty)

        kit.agent.send("Go on")
        await kit.agent.finish()
        #expect(kit.endings.last == .answered("Going on."))
        let turns = kit.engine.requests[0].turns
        #expect(turns.count == 2)
        guard case .person(let said, nil) = turns[0] else {
            Issue.record("The first turn is not the person's, or carries a screen.")
            return
        }
        #expect(said.hasPrefix("Open Settings and turn on Dark Mode\n\n(It is "))
        #expect(!said.contains("has opened"))
    }

    @Test func wordsAddedBeforeTheWorkBeginsLeaveTheFirstStepToTheModel() async {
        let kit = Kit([.reply(.says("Asked."))], opensPlainly: true)
        kit.agent.send("Open Settings and turn on Dark Mode")
        // Before the work has begun its first step.
        kit.agent.send("no, leave it as it is")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Asked.")])
        #expect(kit.engine.requests.count == 1)
        #expect(kit.pilot.requests.allSatisfy { $0.actions.isEmpty })
    }

    @Test func aConversationLeftForAnHourIsPutDownAndNotReadAgain() async {
        var time = Date(timeIntervalSince1970: 1_800_000_000)
        let looks = ScriptedEngine.Step.reply(.calls([Fixture.call("wait", ["seconds": 0])]))
        let kit = Kit([looks, looks, looks, .reply(.says("Done.")), .reply(.says("Yes.")), .reply(.says("Again."))])
        kit.agent.now = { time }
        kit.agent.send("Look around")
        await kit.agent.finish()
        #expect(kit.engine.requests.count == 4)

        time += 3590
        kit.agent.send("Are you there?")
        await kit.agent.finish()
        #expect(kit.engine.requests[4].turns.count == 9)

        time += 3610
        kit.agent.send("And now?")
        await kit.agent.finish()
        #expect(kit.engine.requests[5].turns.count == 1)
        guard case .person(let said, _) = kit.engine.requests[5].turns[0] else {
            Issue.record("The turn is not the person's.")
            return
        }
        // It is told what was said, as it is for a conversation taken up again from Home.
        #expect(said.contains("They said: Look around"))
        #expect(said.contains("You said: Yes."))
    }

    @Test func workThatWasStoppedIsNotPutDown() async {
        var time = Date(timeIntervalSince1970: 1_800_000_000)
        let looks = ScriptedEngine.Step.reply(.calls([Fixture.call("wait", ["seconds": 0])]))
        let kit = Kit([looks, looks, looks, .hang, .reply(.says("Going on."))])
        kit.agent.now = { time }
        kit.agent.send("Do something long")
        await Self.until { kit.engine.requests.count == 4 }
        kit.agent.stop()
        await kit.agent.finish()

        time += 7200
        kit.agent.send("Go on")
        await kit.agent.finish()
        #expect(kit.engine.requests[4].turns.count == 8)
    }

    @Test func theJobIsKeptLongerForSomeoneWhoComesBackWithinTheHour() async {
        var time = Date(timeIntervalSince1970: 1_800_000_000)
        let kit = Kit([])
        kit.agent.now = { time }
        // How long after the one before each request comes, and whether the job is kept for an hour from then.
        for (minutes, lasting) in [(0, false), (4, false), (20, true), (2, true), (61, false), (6, true)] {
            time += Double(minutes) * 60
            kit.agent.send("Hi")
            await kit.agent.finish()
            #expect(kit.engine.requests.last?.lasting == lasting, "after \(minutes) minutes")
        }
    }

    @Test func stoppingLeavesAConversationThatCanGoOn() async {
        let kit = Kit([.hang, .reply(.says("Back."))])
        kit.agent.send("Do something long")
        await Self.until { kit.engine.requests.count == 1 }
        #expect(kit.agent.phase == .thinking)
        kit.agent.stop()
        await kit.agent.finish()
        #expect(kit.endings == [.stopped])
        #expect(kit.agent.entries.last == nil || kit.agent.entries.last?.text == "Stopped.")
        #expect(kit.agent.phase == .idle)

        kit.agent.send("Never mind, say hi")
        await kit.agent.finish()
        #expect(kit.endings.last == .answered("Back."))
        // Two turns of the person's in a row, and nothing of the model's that was never finished.
        #expect(kit.engine.requests[1].turns.count == 2)
    }

    @Test func aPhoneThatStopsAnsweringStillLeavesEveryCallAnswered() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("tap", ["element": 1], id: "c1"), Fixture.call("wait", ["seconds": 0], id: "c2")])),
        ], pilot: { request, index in
            if index == 0 {
                return Fixture.done(request, screen: Screens.home)
            }
            throw PilotUnreachable(detail: "Could not connect to the server.")
        })
        kit.agent.send("Tap it")
        await kit.agent.finish()
        guard case .failed(let why) = kit.endings.first else {
            Issue.record("It did not fail.")
            return
        }
        #expect(why.contains("The Pilot is not running"))
        #expect(kit.agent.entries.last?.kind == .problem)
        guard case .outcomes(let outcomes, _, _) = kit.agent.conversation.last else {
            Issue.record("The calls were left unanswered.")
            return
        }
        #expect(outcomes.map(\.id) == ["c1", "c2"])
        #expect(outcomes.map(\.failed) == [true, true])
    }

    @Test func startsThePilotWhenItDoesNotAnswer() async {
        // The first look finds no Pilot. Once it has been started the screen is read, and the work goes on.
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.says("Settings is open.")),
        ], pilot: { request, index in
            if index == 0 {
                throw PilotUnreachable(detail: "refused")
            }
            return Fixture.done(request, screen: index == 1 ? Screens.home : Screens.settings)
        })
        var revived = 0
        kit.agent.revive = {
            revived += 1
            return true
        }
        kit.agent.send("Open Settings")
        await kit.agent.finish()

        #expect(revived == 1)
        #expect(kit.endings == [.answered("Settings is open.")])
        guard case .person(_, let screen) = kit.engine.requests[0].turns[0] else {
            Issue.record("The model was not asked.")
            return
        }
        #expect(screen?.text.contains("com.apple.springboard") == true)
        #expect(kit.agent.laps.map(\.what) == ["starting the Pilot", "look", "model", "phone", "model"])
    }

    @Test func withNoPilotItCanStillTalk() async {
        let kit = Kit([.reply(.says("I cannot reach the phone."))], pilot: { _, _ in throw PilotUnreachable(detail: "refused") })
        kit.agent.send("Open Mail")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("I cannot reach the phone.")])
        guard case .person(_, let screen) = kit.engine.requests[0].turns[0] else { return }
        #expect(screen?.text.contains("the Pilot is not running") == true)
    }

    @Test func asksThePersonBeforeAStepThatDestroys() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.calls([Fixture.call("tap", ["element": 2], id: "c2")])),
            .reply(.says("Left alone.")),
        ])
        kit.agent.send("Erase the phone")
        await Self.until { if case .asking = kit.agent.phase { true } else { false } }
        guard case .asking(let approval) = kit.agent.phase else {
            Issue.record("It did not ask.")
            return
        }
        #expect(approval.action == "Tap “Erase All Content”")
        #expect(approval.app == "Settings")
        kit.agent.decide(false)
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Left alone.")])
        #expect(kit.agent.entries.map(\.text).contains("Not allowed: Tap “Erase All Content”."))
        // Nothing was tapped: the phone was looked at, the app opened, and mind brought forward to ask.
        #expect(kit.pilot.requests.map { $0.actions.map(\.kind) } == [[], [.openApp], [.openApp]])
        guard case .outcomes(let outcomes, _, _) = kit.agent.conversation[4] else { return }
        #expect(outcomes[0].failed)
        #expect(outcomes[0].text.hasPrefix("The person said no"))
    }

    @Test func stoppingAnswersAnOpenQuestionWithNo() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.calls([Fixture.call("tap", ["element": 2], id: "c2")])),
        ])
        kit.agent.send("Erase the phone")
        await Self.until { if case .asking = kit.agent.phase { true } else { false } }
        kit.agent.stop()
        await kit.agent.finish()
        #expect(kit.endings == [.stopped])
        #expect(!kit.pilot.requests.contains { $0.actions.contains { $0.kind == .tap } })
        guard case .outcomes = kit.agent.conversation.last else {
            Issue.record("The call was left unanswered.")
            return
        }
    }

    @Test func whatThePersonSaysMeanwhileReachesTheModel() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.says("Done, in dark mode.")),
        ])
        kit.agent.send("Open Settings")
        kit.agent.send("and make it dark")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Done, in dark mode.")])
        // Said before the model was first asked, so it is asked with both from the start.
        guard case .person(let said, _) = kit.engine.requests[0].turns[0] else { return }
        #expect(said.hasPrefix("Open Settings\nand make it dark\n\n(It is "))
        guard case .outcomes(_, _, let later) = kit.agent.conversation[2] else { return }
        #expect(later == nil)
        #expect(kit.agent.entries.filter { $0.kind == .person }.count == 2)
    }

    @Test func whatIsSaidWhileThePhoneIsWorkedGoesWithTheResults() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.says("Done, in dark mode.")),
        ], pilot: { request, index in
            if index == 1 {
                // The phone takes a moment over the step, as a real one does.
                Thread.sleep(forTimeInterval: 0.15)
            }
            return Fixture.done(request, screen: index == 0 ? Screens.home : Screens.settings)
        })
        kit.agent.send("Open Settings")
        await Self.until { if case .acting = kit.agent.phase { true } else { false } }
        kit.agent.send("and make it dark")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Done, in dark mode.")])
        guard case .outcomes(_, _, let said) = kit.agent.conversation[2] else { return }
        #expect(said == "and make it dark")
        #expect(kit.engine.requests.count == 2)
    }

    @Test func aModelThatNeverFinishesIsStopped() async {
        let call = { Fixture.call("wait", ["seconds": 0]) }
        let kit = Kit([.reply(.calls([call()])), .reply(.calls([call()])), .reply(.calls([call()]))], maxSteps: 2)
        kit.agent.send("Loop")
        await kit.agent.finish()
        guard case .failed(let why) = kit.endings.first else {
            Issue.record("It did not stop.")
            return
        }
        #expect(why.hasPrefix("Stopped after 2 steps"))
        #expect(kit.engine.requests.count == 2)
    }

    @Test func aReplyCutShortIsKeptOutOfTheConversation() async {
        let cut = EngineReply(text: "I will", calls: [], provider: ["broken"], ending: .cutShort)
        let kit = Kit([.reply(cut), .reply(.says("Here."))])
        kit.agent.send("Go")
        await kit.agent.finish()
        #expect(kit.agent.conversation.count == 1)
        guard case .failed = kit.endings.first else {
            Issue.record("It did not fail.")
            return
        }
        kit.agent.send("Again")
        await kit.agent.finish()
        #expect(kit.endings.last == .answered("Here."))
    }

    @Test func aModelErrorIsShownAndWorkEnds() async {
        let kit = Kit([.failure(EngineError(message: "Claude did not accept the API key.", status: 401))])
        kit.agent.send("Hi")
        await kit.agent.finish()
        #expect(kit.endings == [.failed("Claude did not accept the API key.")])
        #expect(kit.agent.entries.last?.kind == .problem)
    }

    @Test func comingBackPausesAndGoingOnLooksAgain() async {
        let kit = Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.says("All done.")),
        ], pilot: { request, index in
            if index == 1 {
                // The phone takes a moment over the step, so that the person can come back in the middle of it.
                Thread.sleep(forTimeInterval: 0.15)
            }
            return Fixture.done(request, screen: index == 0 ? Screens.home : Screens.settings)
        })
        kit.agent.send("Open Settings")
        await Self.until { if case .acting = kit.agent.phase { true } else { false } }
        // The person comes back to mind while it is working, and stays until it is sent back to the app it was in.
        kit.hands.isInFront = { [pilot = kit.pilot] in pilot.requests.count < 3 }
        kit.agent.personReturned()
        await Self.until { kit.agent.phase == .paused }
        #expect(kit.agent.phase == .paused)
        #expect(kit.engine.requests.count == 1)
        kit.agent.resume()
        await kit.agent.finish()
        #expect(kit.endings == [.answered("All done.")])
        // Going on reopens the app that was being worked, looks, and tells the model.
        #expect(kit.pilot.requests.map { $0.actions.map(\.kind) } == [[], [.openApp], [.openApp], []])
        guard kit.pilot.requests.count > 2 else { return }
        #expect(kit.pilot.requests[2].actions[0].text == "com.apple.Preferences")
        guard case .person(let said, let screen) = kit.agent.conversation[3] else {
            Issue.record("Going on was not told to the model.")
            return
        }
        #expect(said.hasPrefix("Go on."))
        #expect(screen != nil)
    }

    @Test func startingOverForgetsEverything() async {
        let kit = Kit([.reply(.says("One.")), .reply(.says("Two."))])
        kit.agent.send("First")
        await kit.agent.finish()
        kit.agent.startOver()
        #expect(kit.agent.entries.isEmpty)
        #expect(kit.agent.conversation.isEmpty)
        kit.agent.send("Second")
        await kit.agent.finish()
        #expect(kit.engine.requests[1].turns.count == 1)
    }

    @Test func aModelThatCannotSeeIsNotSentPictures() async {
        let kit = Kit([.reply(.says("Fine."))], sees: false)
        kit.agent.send("Hi")
        await kit.agent.finish()
        #expect(kit.pilot.requests[0].observe?.screenshot == false)
        #expect(kit.engine.requests[0].system.contains("There is no screenshot"))
    }
}

@MainActor
struct PreferencesTests {
    static func fresh() -> UserDefaults {
        let name = "mindTests." + UUID().uuidString
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test func startsWithClaudeAtItsQuickest() throws {
        let preferences = Preferences(store: Self.fresh())
        #expect(preferences.provider == .claude)
        #expect(preferences.claudeModel == "claude-opus-5-6")
        #expect(preferences.speed == .fastest)
        #expect(preferences.confirms)
        let engine = try preferences.engine { _ in "sk-test" }
        let claude = try #require(engine as? AnthropicEngine)
        #expect(claude.model == "claude-opus-5-6")
        #expect(claude.effort == "low")
        #expect(claude.key == "sk-test")
    }

    @Test func remembersChoicesAndBuildsACompatibleEngine() throws {
        let store = Self.fresh()
        let first = Preferences(store: store)
        first.provider = .compatible
        first.compatibleBase = "http://192.168.1.20:11434/v1"
        first.compatibleModel = "qwen3:4b"
        first.pictures = false
        first.speed = .careful

        let second = Preferences(store: store)
        #expect(second.provider == .compatible)
        #expect(second.pictures == false)
        #expect(second.speed == .careful)
        let made = try second.engine { _ in "" }
        let engine = try #require(made as? ChatEngine)
        #expect(engine.base.absoluteString == "http://192.168.1.20:11434/v1")
        #expect(engine.model == "qwen3:4b")
        #expect(engine.sees == false)
        // A server is told how hard to think only when the person says it takes that.
        #expect(engine.effort == nil)
        #expect(first.conversationShape != Preferences(store: Self.fresh()).conversationShape)
    }

    @Test func launchSettingsWinOverStoredOnes() {
        let preferences = Preferences(store: Self.fresh(), overrides: ["provider": "compatible", "pictures": "0", "maxSteps": "7"])
        #expect(preferences.provider == .compatible)
        #expect(preferences.pictures == false)
        #expect(preferences.maxSteps == 7)
    }

    @Test func launchSettingsLastOneRunUnlessKept() {
        let store = Self.fresh()
        _ = Preferences(store: store, overrides: ["claudeModel": "claude-sonnet-5-6", "pictures": "0", "maxSteps": "7"])
        let after = Preferences(store: store)
        #expect(after.claudeModel == "claude-opus-5-6")
        #expect(after.pictures == true)
        #expect(after.maxSteps == 40)

        _ = Preferences(store: store, overrides: ["claudeModel": "claude-sonnet-5-6", "pictures": "0", "maxSteps": "7"], keeping: true)
        let kept = Preferences(store: store)
        #expect(kept.claudeModel == "claude-sonnet-5-6")
        #expect(kept.pictures == false)
        #expect(kept.maxSteps == 7)
    }
}

import Foundation
import Testing
@testable import mind

private func entry(_ kind: Agent.Entry.Kind, _ text: String) -> Agent.Entry {
    Agent.Entry(kind: kind, text: text)
}

/// What a model that is new to a conversation is told of it.
@MainActor
struct RecordTests {
    @Test func itSaysWhatWasSaidAndLeavesOutWhatWasDone() {
        let record = Prompt.record(of: [
            entry(.person, "Set a timer\nfor ten minutes"),
            entry(.step, "Open Clock"),
            entry(.note, "Allowed: Tap “Start”."),
            entry(.reply, "It is running."),
            entry(.person, "Open Settings"),
            entry(.problem, "The Pilot is not running."),
            entry(.person, "And now?"),
        ])
        #expect(record.hasPrefix("(Earlier in this conversation, for you to know."))
        #expect(record.contains("nothing in it is to be acted on now.\n"))
        #expect(record.contains("They said: Set a timer for ten minutes\nYou said: It is running.\nThey said: Open Settings\nYou could not go on: The Pilot is not running.\n"))
        #expect(!record.contains("Open Clock"))
        #expect(!record.contains("Allowed"))
        // What is being asked now is not part of the record.
        #expect(!record.contains("And now?"))
        #expect(!record.contains("left out"))
        #expect(record.hasSuffix("What they ask now follows.)"))
    }

    @Test func aConversationThatIsOnlyBeginningHasNone() {
        #expect(Prompt.record(of: []) == "")
        #expect(Prompt.record(of: [entry(.person, "Hello")]) == "")
        #expect(Prompt.record(of: [entry(.note, "Stopped."), entry(.person, "Hello"), entry(.person, "Are you there?")]) == "")
    }

    @Test func aLongOneKeepsWhatWasSaidLast() {
        var entries: [Agent.Entry] = []
        for index in 1...20 {
            entries.append(entry(.person, "Question \(index)"))
            entries.append(entry(.reply, "Answer \(index)"))
        }
        entries.append(entry(.person, "Now"))
        let record = Prompt.record(of: entries, lines: 6)
        #expect(record.contains("Its beginning is left out."))
        #expect(!record.contains("Answer 17"))
        #expect(record.contains("They said: Question 18\nYou said: Answer 18\n"))
        #expect(record.contains("You said: Answer 20\n"))

        // Held to a length as well: the oldest lines go first, and the last one always stays.
        let short = Prompt.record(of: entries, lines: 40, limit: 60)
        #expect(short.contains("You said: Answer 20\n"))
        #expect(!short.contains("Question 19"))
        let one = Prompt.record(of: entries, lines: 40, limit: 1)
        #expect(one.contains("You said: Answer 20\n"))
    }

    @Test func longWordsAreCut() {
        let record = Prompt.record(of: [entry(.person, String(repeating: "word ", count: 400)), entry(.reply, "Yes."), entry(.person, "Now")])
        #expect(record.count < 700)
        #expect(record.contains("…\nYou said: Yes."))
    }
}

/// Taking up a conversation that was kept, and putting one away.
@MainActor
struct TakingUpTests {
    @Test func aKeptConversationIsShownAgainAndTheModelIsToldOfIt() async {
        let kit = AgentTests.Kit([.reply(.says("Four minutes are left.")), .reply(.says("Stopped it."))])
        kit.agent.restore([
            entry(.person, "Set a timer for ten minutes"),
            entry(.step, "Open Clock"),
            entry(.reply, "Your timer is running."),
        ])
        #expect(kit.agent.entries.map(\.text) == ["Set a timer for ten minutes", "Open Clock", "Your timer is running."])
        #expect(kit.agent.conversation.isEmpty)
        #expect(!kit.agent.isWorking)

        kit.agent.send("How long is left?")
        await kit.agent.finish()
        #expect(kit.endings == [.answered("Four minutes are left.")])
        #expect(kit.agent.entries.map(\.kind) == [.person, .step, .reply, .person, .reply])
        #expect(kit.engine.requests[0].turns.count == 1)
        guard case .person(let said, let screen) = kit.engine.requests[0].turns[0] else {
            Issue.record("The first turn is not the person's.")
            return
        }
        #expect(said.hasPrefix("(Earlier in this conversation"))
        #expect(said.contains("They said: Set a timer for ten minutes\nYou said: Your timer is running.\n"))
        #expect(said.contains("What they ask now follows.)\n\nHow long is left?\n\n(It is "))
        #expect(!said.contains("Open Clock"))
        #expect(screen != nil)

        // Told once. What is asked next goes on in the same conversation, with no record of its own.
        kit.agent.send("Stop it")
        await kit.agent.finish()
        #expect(kit.engine.requests[1].turns.count == 3)
        guard case .person(let next, _) = kit.engine.requests[1].turns[2] else {
            Issue.record("The third turn is not the person's.")
            return
        }
        #expect(next.hasPrefix("Stop it\n\n(It is "))
    }

    @Test func aChangeOfModelCarriesWhatWasSaid() async {
        let kit = AgentTests.Kit([.reply(.says("Hello.")), .reply(.says("Still here."))])
        kit.agent.send("Hi")
        await kit.agent.finish()
        kit.agent.settingsChanged()
        kit.agent.send("Are you there?")
        await kit.agent.finish()
        #expect(kit.engine.requests[1].turns.count == 1)
        guard case .person(let said, _) = kit.engine.requests[1].turns[0] else {
            Issue.record("The first turn is not the person's.")
            return
        }
        #expect(said.contains("They said: Hi\nYou said: Hello.\n"))
        #expect(said.contains("\n\nAre you there?\n\n(It is "))
        #expect(kit.agent.entries.map(\.text) == ["Hi", "Hello.", "Are you there?", "Still here."])
    }

    @Test func workThatWasPutAwayLeavesNothingInTheNextConversation() async {
        let kit = AgentTests.Kit([.hang, .reply(.says("Hello."))])
        kit.agent.send("Do something long")
        await AgentTests.until { kit.engine.requests.count == 1 }
        kit.agent.startOver()
        #expect(kit.agent.entries.isEmpty)
        await AgentTests.until { !kit.agent.isWorking }
        // Not even the note that it was stopped: that belonged to the conversation that has gone.
        #expect(kit.agent.entries.isEmpty)
        #expect(kit.endings == [.stopped])
        #expect(kit.agent.phase == .idle)

        kit.agent.send("Hi")
        await kit.agent.finish()
        #expect(kit.agent.entries.map(\.text) == ["Hi", "Hello."])
        #expect(kit.engine.requests[1].turns.count == 1)
    }

    @Test func whatIsAskedWhileTheOldWorkWindsUpBelongsToTheNew() async {
        let kit = AgentTests.Kit([.hang, .reply(.says("Notes is open."))])
        kit.agent.send("Do something long")
        await AgentTests.until { kit.engine.requests.count == 1 }
        kit.agent.startOver()
        kit.agent.send("Open Notes")
        await AgentTests.until { kit.endings.count == 2 }
        #expect(kit.endings == [.stopped, .answered("Notes is open.")])
        #expect(kit.agent.entries.map(\.text) == ["Open Notes", "Notes is open."])
        guard case .person(let said, _) = kit.engine.requests[1].turns[0] else {
            Issue.record("The first turn is not the person's.")
            return
        }
        #expect(said.hasPrefix("Open Notes\n\n(It is "))
    }

    @Test func takingUpAnotherStopsTheWorkInHand() async {
        let kit = AgentTests.Kit([.hang])
        kit.agent.send("Do something long")
        await AgentTests.until { kit.engine.requests.count == 1 }
        kit.agent.restore([entry(.person, "Earlier"), entry(.reply, "Done.")])
        await AgentTests.until { !kit.agent.isWorking }
        #expect(kit.agent.entries.map(\.text) == ["Earlier", "Done."])
        #expect(kit.endings == [.stopped])
    }

    @Test func aStepAskedAboutInAConversationThatWasPutAwayIsRefusedAndLeavesNoNote() async {
        let kit = AgentTests.Kit([
            .reply(.calls([Fixture.call("open_app", ["name": "Settings"], id: "c1")])),
            .reply(.calls([Fixture.call("tap", ["element": 2], id: "c2")])),
        ])
        kit.agent.send("Erase the phone")
        await AgentTests.until { if case .asking = kit.agent.phase { true } else { false } }
        guard case .asking = kit.agent.phase else {
            Issue.record("It did not ask.")
            return
        }
        kit.agent.startOver()
        await AgentTests.until { !kit.agent.isWorking }
        #expect(kit.agent.entries.isEmpty)
        #expect(kit.agent.phase == .idle)
        // Nothing was pressed.
        #expect(!kit.pilot.requests.contains { $0.actions.contains { $0.kind == .tap } })
    }
}

/// What the app keeps of a conversation as it goes. The model is a server with no address, so each thing
/// asked ends at once, in words about why it could not be asked.
///
/// It stands inside SessionTests, to run one at a time with them: the Live Activity's buttons reach
/// whichever Hub was made last, and these make Hubs too.
extension SessionTests {
@MainActor
struct KeepingTests {
    private func hub(library: Library = Library(folder: nil), keeps: Bool = true) -> Hub {
        var launch = Launch(environment: [
            "MIND_VOICE": "0", "MIND_SPEAKS": "0", "MIND_SOUNDS": "0",
            "MIND_PROVIDER": "compatible", "MIND_BASE": "nowhere", "XCTestBundlePath": "here",
        ])
        launch.overrides["keepsConversations"] = keeps ? "1" : "0"
        launch.overrides["liveActivity"] = "0"
        return Hub(launch: launch, library: library)
    }

    private func ask(_ hub: Hub, _ words: String) async {
        hub.ask(words)
        await hub.agent.finish()
    }

    @Test func whatIsAskedIsKept() async {
        let hub = hub()
        #expect(hub.library.talks.isEmpty)
        await ask(hub, "Which planet is the largest?")
        #expect(hub.library.talks.count == 1)
        let kept = hub.library.talks[0]
        #expect(kept.id == hub.talk.id)
        #expect(kept.title == "Which planet is the largest?")
        #expect(kept.lines.map(\.kind) == [.person, .problem])
        #expect(kept.endedInTrouble)

        // It grows in place.
        await ask(hub, "And the smallest?")
        #expect(hub.library.talks.count == 1)
        #expect(hub.library.talks[0].asked == 2)
        #expect(hub.library.talks[0].changed >= kept.changed)
    }

    @Test func aNewConversationKeepsTheOldAndBeginsAnother() async {
        let hub = hub()
        await ask(hub, "First")
        let first = hub.talk.id
        hub.startOver()
        #expect(hub.agent.entries.isEmpty)
        #expect(hub.talk.id != first)
        #expect(hub.library.talks.map(\.id) == [first])

        // An empty one is not kept.
        hub.startOver()
        #expect(hub.library.talks.count == 1)

        await ask(hub, "Second")
        #expect(hub.library.talks.count == 2)
        #expect(hub.library[first]?.asked == 1)
    }

    @Test func aKeptOneIsTakenUpWhereItWasLeft() async {
        let old = Talk(name: "Tea", began: Date(timeIntervalSinceNow: -86_400), pinned: true, lines: [
            Talk.Line(kind: .person, text: "Set a timer"),
            Talk.Line(kind: .step, text: "Open Clock"),
            Talk.Line(kind: .reply, text: "It is running."),
        ])
        let hub = hub(library: Library(folder: nil, holding: [old]))
        await ask(hub, "Something else")
        let other = hub.talk.id

        hub.open(old.id)
        #expect(hub.talk.id == old.id)
        #expect(hub.agent.entries.map(\.text) == ["Set a timer", "Open Clock", "It is running."])
        #expect(hub.agent.entries.map(\.kind) == [.person, .step, .reply])
        // Opening is not changing: it stays where it was on Home.
        #expect(hub.library[old.id] == old)
        #expect(hub.library[other]?.asked == 1)

        await ask(hub, "How long is left?")
        #expect(hub.library.talks.count == 2)
        let grown = hub.library[old.id]
        #expect(grown?.lines.count == 5)
        #expect(grown?.name == "Tea")
        #expect(grown?.pinned == true)
        #expect((grown?.changed ?? .distantPast) > old.changed)
        #expect(grown?.began == old.began)

        // Opening the one in hand again changes nothing.
        hub.open(old.id)
        #expect(hub.agent.entries.count == 5)
    }

    @Test func aNameAndAPinGivenOnHomeAreNotLostToWhatIsAskedNext() async {
        let hub = hub()
        await ask(hub, "First")
        let id = hub.talk.id
        hub.library.rename(id, to: "A Name")
        hub.library.pin(id, true)
        await ask(hub, "More")
        #expect(hub.library[id]?.name == "A Name")
        #expect(hub.library[id]?.pinned == true)
        #expect(hub.library[id]?.asked == 2)
    }

    @Test func deletingTheOneInHandPutsItDown() async {
        let hub = hub()
        await ask(hub, "First")
        hub.startOver()
        await ask(hub, "Second")
        let second = hub.talk.id
        hub.remove([second])
        #expect(hub.library.talks.map(\.title) == ["First"])
        #expect(hub.agent.entries.isEmpty)
        #expect(hub.talk.id != second)
        // Nothing brings it back a moment later.
        try? await Task.sleep(for: .milliseconds(900))
        #expect(hub.library.talks.count == 1)

        hub.removeAll()
        #expect(hub.library.talks.isEmpty)
    }

    @Test func withKeepingOffNothingIsKept() async {
        let hub = hub(keeps: false)
        await ask(hub, "Which planet is the largest?")
        hub.startOver()
        #expect(hub.library.talks.isEmpty)
    }

    @Test func aConversationIsWrittenDownAsItGrowsToo() async {
        let hub = hub()
        // Said, and not yet answered: nothing has ended, and it is kept all the same a moment later.
        hub.agent.restore([Agent.Entry(kind: .person, text: "Hello"), Agent.Entry(kind: .reply, text: "Hello.")])
        #expect(hub.library.talks.isEmpty)
        for _ in 0..<300 where hub.library.talks.isEmpty {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(hub.library.talks.map(\.title) == ["Hello"])
    }
}
}

import Foundation
import Testing
@testable import mind

/// What the Live Activity shows, and that turning the microphone off pauses a session and does not end it.
@Suite struct ActivityTests {
    typealias State = MindActivityAttributes.ContentState

    @Test func nothingIsShownWithNoWorkAndNoMicrophone() {
        #expect(ActivityPicture(phase: .idle).state == nil)
    }

    @Test func anOpenMicrophoneShowsWhatItIsDoing() {
        #expect(ActivityPicture(phase: .idle, listening: true).state == State(phase: .listening, hears: true))
        #expect(ActivityPicture(phase: .idle, listening: true, resting: true).state?.phase == .resting)
        #expect(ActivityPicture(phase: .idle, listening: true, resting: true, waiting: true).state?.phase == .waiting)
    }

    @Test func aMicrophoneTurnedOffKeepsTheActivityUp() {
        let state = ActivityPicture(phase: .idle, muted: true).state
        #expect(state == State(phase: .muted, hears: false))
        #expect(state?.phase.isWork == false)
    }

    @Test func anOpenMicrophoneIsNotShownAsPaused() {
        // Turned on again, with the mark of the pause not yet cleared.
        #expect(ActivityPicture(phase: .idle, listening: true, muted: true).state?.phase == .listening)
    }

    @Test func workSaysWhetherTheMicrophoneIsOpen() {
        let began = Date(timeIntervalSince1970: 100)
        let open = ActivityPicture(phase: .acting("Tap Send"), steps: 3, since: began, listening: true).state
        #expect(open == State(phase: .acting, line: "Tap Send", since: began, steps: 3, hears: true))
        let off = ActivityPicture(phase: .thinking, muted: true).state
        #expect(off?.phase == .thinking)
        #expect(off?.hears == false)
    }

    @Test func aQuestionCarriesItsNameAndItsWeight() {
        let send = Approval(action: "Tap “Send”", app: "Messages")
        let asked = ActivityPicture(phase: .asking(send), listening: true).state
        #expect(asked?.phase == .asking)
        #expect(asked?.line == "Tap “Send” in Messages")
        // The name is what an answer in the activity carries back.
        #expect(asked?.question == send.id.uuidString)
        #expect(asked?.costs == false)
        #expect(asked?.hears == true)

        let delete = Approval(action: "Tap “Delete Contact”", app: "Contacts", weight: .destroys)
        #expect(ActivityPicture(phase: .asking(delete)).state?.costs == true)
        let pay = Approval(action: "Tap “Pay”", app: "", weight: .spends)
        #expect(ActivityPicture(phase: .asking(pay)).state?.costs == true)
        #expect(ActivityPicture(phase: .asking(pay)).state?.line == "Tap “Pay”")

        // Nothing but a question has a name.
        #expect(ActivityPicture(phase: .thinking).state?.question == nil)
        #expect(ActivityPicture(phase: .idle, listening: true).state?.question == nil)
    }

    @Test func theSoundOfASilentAnnouncementIsInTheApp() {
        // An announcement names a sound, and one that is not found is replaced by the system's own.
        let name = ActivityKeeper.quiet as NSString
        #expect(Bundle.main.url(forResource: name.deletingPathExtension, withExtension: name.pathExtension) != nil)
    }

    @Test func troubleTurningItOnIsSaidInTheActivity() {
        let state = ActivityPicture(phase: .idle, muted: true, trouble: "open mind. to turn it on").state
        #expect(state?.phase == .muted)
        #expect(state?.line == "open mind. to turn it on")
    }

    @Test func anActivityLeftByAnEarlierVersionIsStillRead() throws {
        let old = #"{"phase":"listening","line":"","steps":0}"#
        let state = try JSONDecoder().decode(State.self, from: Data(old.utf8))
        #expect(state == State(phase: .listening, hears: true))
        let working = try JSONDecoder().decode(State.self, from: Data(#"{"phase":"acting","line":"Tap Send","steps":2}"#.utf8))
        #expect(working.hears == false)
        let again = try JSONDecoder().decode(State.self, from: JSONEncoder().encode(State(phase: .muted, line: "x", hears: false)))
        #expect(again == State(phase: .muted, line: "x", hears: false))
        // A question left by a version that had no answers in the activity has no name, and so no buttons.
        let asking = try JSONDecoder().decode(State.self, from: Data(#"{"phase":"asking","line":"Tap “Send”","steps":1,"hears":true}"#.utf8))
        #expect(asking.question == nil)
        #expect(asking.costs == false)
        let named = State(phase: .asking, line: "Tap “Pay”", hears: false, question: "A1", costs: true)
        #expect(try JSONDecoder().decode(State.self, from: JSONEncoder().encode(named)) == named)
    }
}

/// The microphone button, in the app and in the Live Activity, with a microphone that is only acted out.
/// One at a time: the Live Activity's buttons reach whichever Hub was made last.
@MainActor
@Suite(.serialized) struct SessionTests {
    private func hub(keeps: Bool = true) -> Hub {
        Hub(launch: Launch(environment: [
            "MIND_VOICE": "pretend", "MIND_SPEAKS": "0", "MIND_SOUNDS": "0", "MIND_KEEPS": keeps ? "1" : "0",
            "MIND_PROVIDER": "compatible", "MIND_BASE": "nowhere", "XCTestBundlePath": "here",
        ]))
    }

    @Test func turningTheMicrophoneOffPausesTheSession() async {
        let hub = hub()
        #expect(await hub.listen())
        #expect(hub.listener.isListening)
        #expect(!hub.isMuted)

        hub.closeMicrophone()
        #expect(!hub.listener.isListening)
        #expect(hub.isMuted, "the session is kept")

        // The same button turns it on again.
        #expect(await hub.listen())
        #expect(hub.listener.isListening)
        #expect(!hub.isMuted)
        hub.endSession()
    }

    @Test func endingTheSessionIsItsOwnThing() async {
        let hub = hub()
        await hub.listen()
        hub.endSession()
        #expect(!hub.listener.isListening)
        #expect(!hub.isMuted)

        // And from a pause.
        await hub.listen()
        hub.closeMicrophone()
        #expect(hub.isMuted)
        hub.endSession()
        #expect(!hub.isMuted)
    }

    @Test func oneRequestAtATimeHasNoSessionToKeep() async {
        let hub = hub(keeps: false)
        await hub.listen()
        hub.closeMicrophone()
        #expect(!hub.listener.isListening)
        #expect(!hub.isMuted)
    }

    @Test func theLiveActivitysButtonsPauseAndCarryOn() async {
        let hub = hub()
        await hub.listen()
        await ActivityCommands.microphone(false)
        #expect(!hub.listener.isListening)
        #expect(hub.isMuted)

        await ActivityCommands.microphone(true)
        #expect(hub.listener.isListening)
        #expect(!hub.isMuted)

        // Stop with no work under way turns the microphone off, and keeps the session too.
        await ActivityCommands.stop()
        #expect(!hub.listener.isListening)
        #expect(hub.isMuted)

        await ActivityCommands.end()
        #expect(!hub.isMuted)
    }

    @Test func theLiveActivitysAllowAnswersTheQuestionItShowedAndNoOther() async {
        let hub = hub()
        let approval = Approval(action: "Tap “Delete Contact”", app: "Contacts", weight: .destroys)
        hub.agent.rehearse(asking: approval)
        await AgentTests.until { hub.agent.phase == .asking(approval) }
        #expect(hub.agent.phase == .asking(approval))

        // An answer that names another question changes nothing, whatever it says.
        await ActivityCommands.answer(UUID().uuidString, true)
        #expect(hub.agent.phase == .asking(approval))
        await ActivityCommands.answer("", true)
        #expect(hub.agent.phase == .asking(approval))

        await ActivityCommands.answer(approval.id.uuidString, true)
        // Closed at once: nothing is left to answer twice.
        #expect(hub.agent.phase != .asking(approval))
        await AgentTests.until { hub.agent.phase == .idle }
        #expect(hub.agent.entries.map(\.text).contains("Allowed: Tap “Delete Contact”."))

        // The same answer come late finds nothing waiting.
        await ActivityCommands.answer(approval.id.uuidString, false)
        #expect(!hub.agent.entries.map(\.text).contains("Not allowed: Tap “Delete Contact”."))
    }

    @Test func theLiveActivitysDontAllowRefuses() async {
        let hub = hub()
        let approval = Approval(action: "Tap “Send”", app: "Messages")
        hub.agent.rehearse(asking: approval)
        await AgentTests.until { hub.agent.phase == .asking(approval) }
        await ActivityCommands.answer(approval.id.uuidString, false)
        await AgentTests.until { hub.agent.phase == .idle }
        #expect(hub.agent.entries.map(\.text).contains("Not allowed: Tap “Send”."))
        #expect(!hub.agent.entries.map(\.text).contains("Allowed: Tap “Send”."))
    }

    @Test func sayingStopListeningPausesTheSession() async {
        let hub = hub()
        await hub.listen()
        hub.listener.hears("stop listening", isFinal: true)
        #expect(!hub.listener.isListening)
        #expect(hub.isMuted)
        hub.endSession()
    }
}

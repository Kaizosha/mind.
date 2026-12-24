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
        let asked = ActivityPicture(phase: .asking(Approval(action: "Tap “Send”", app: "Messages")), listening: true).state
        #expect(asked?.phase == .asking)
        #expect(asked?.line == "Tap “Send”")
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

    @Test func sayingStopListeningPausesTheSession() async {
        let hub = hub()
        await hub.listen()
        hub.listener.hears("stop listening", isFinal: true)
        #expect(!hub.listener.isListening)
        #expect(hub.isMuted)
        hub.endSession()
    }
}

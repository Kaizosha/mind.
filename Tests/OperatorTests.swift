import Foundation
import Testing
@testable import mind

/// A conversation in Messages, with the keyboard up.
private let chat = Fixture.screen(keyboard: true, returnKey: "return", [
    Fixture.element("field", "Message", x: 180, y: 700, width: 300),
    Fixture.element("button", "Send", x: 370, y: 700, width: 40, height: 40),
    Fixture.element("button", "Back", x: 30, y: 80, width: 44),
])

@MainActor
struct OperatorTests {

    /// An operator over a scripted phone that has already looked at the chat screen.
    static func ready(
        confirms: Bool = true,
        inFront: Bool = false,
        inPlace: Bool = false,
        answers: [Bool] = [],
        _ answer: @escaping @Sendable (PilotRequest, Int) throws -> PilotResponse
    ) async throws -> (Operator, FakePilot, Asked) {
        let pilot = FakePilot { request, index in
            index == 0 ? Fixture.done(request, screen: chat) : try answer(request, index)
        }
        let asked = Asked(answers)
        let worker = Operator(pilot: pilot, ownBundle: "org.kaizosha.mind")
        worker.asksFirst = { confirms }
        worker.ask = { approval in asked.answer(approval) }
        // With a Live Activity up, the person is asked where they are.
        worker.asksInPlace = { inPlace }
        // It looks while another app is in front, which is when there is a screen to read.
        worker.isInFront = { false }
        _ = try await worker.look()
        worker.isInFront = { inFront }
        return (worker, pilot, asked)
    }

    @Test func sendsCallsThatComeTogetherInOneTrip() async throws {
        let after = Fixture.screen(changed: true, [Fixture.element("field", "Message", x: 180, y: 700, value: "hi", focused: true)])
        let (worker, pilot, asked) = try await Self.ready { request, _ in Fixture.done(request, screen: after) }
        let result = try await worker.perform([
            Fixture.call("tap", ["element": 1], id: "a"),
            Fixture.call("type", ["text": "hi"], id: "b"),
            Fixture.call("press", ["key": "home"], id: "c"),
        ])
        #expect(pilot.requests.count == 2)
        #expect(pilot.requests[1].actions.map(\.kind) == [.tap, .type, .button])
        #expect(pilot.requests[1].observe?.elements == true)
        #expect(result.outcomes.map(\.id) == ["a", "b", "c"])
        #expect(result.outcomes.allSatisfy { !$0.failed })
        #expect(result.outcomes[0].text == #"Tapped field "Message"."#)
        #expect(result.screen?.text.contains(#"1 field "Message" =hi (180,700) focused"#) == true)
        #expect(asked.questions.isEmpty)
        // The first tap is vouched for by the screen the model saw. Nothing after it is.
        #expect(pilot.requests[1].actions[0].careful == nil)
    }

    @Test func withmindInFrontItAsksOnlyWhetherThePilotIsThere() async throws {
        let pilot = FakePilot { request, _ in Fixture.done(request, screen: chat) }
        let worker = Operator(pilot: pilot, ownBundle: "org.kaizosha.mind")
        worker.isInFront = { true }
        let screen = try await worker.look()
        #expect(screen.text.contains("mind's own window is in front"))
        #expect(screen.image == nil)
        #expect(pilot.requests.isEmpty)
    }

    @Test func keysPressedOneAfterAnotherAreNotWaitedOn() async throws {
        let pad = Fixture.screen(app: "com.apple.calculator", [
            Fixture.element("key", "7", x: 60, y: 500),
            Fixture.element("key", "Multiply", x: 340, y: 500),
            Fixture.element("key", "6", x: 240, y: 600),
            Fixture.element("key", "Equals", x: 340, y: 700),
            Fixture.element("button", "History", x: 40, y: 80),
        ])
        let pilot = FakePilot { request, _ in Fixture.done(request, screen: pad) }
        let worker = Operator(pilot: pilot, ownBundle: "org.kaizosha.mind")
        worker.isInFront = { false }
        _ = try await worker.look()
        _ = try await worker.perform([
            Fixture.call("tap", ["element": 1]),
            Fixture.call("tap", ["element": 2]),
            Fixture.call("tap", ["element": 3]),
            Fixture.call("tap", ["element": 4]),
            Fixture.call("tap", ["element": 5]),
        ])
        let actions = pilot.requests[1].actions
        // Each key but the last has another after it. The button that follows them is looked at before it is pressed.
        #expect(actions.map(\.brisk) == [true, true, true, nil, nil])
        #expect(actions.map(\.careful) == [nil, nil, nil, nil, true])
    }

    @Test func aTapAfterOtherStepsIsACarefulOne() async throws {
        let (worker, pilot, _) = try await Self.ready { request, _ in Fixture.done(request, screen: chat) }
        _ = try await worker.perform([
            Fixture.call("tap", ["element": 1]),
            Fixture.call("tap", ["x": 300, "y": 300]),
            Fixture.call("type", ["text": "x", "enter": true]),
        ])
        let actions = pilot.requests[1].actions
        #expect(actions.map(\.kind) == [.tap, .tap, .type, .key])
        #expect(actions.map(\.careful) == [nil, true, nil, true])

        // With asking turned off nothing is held.
        let (trusting, trustingPilot, _) = try await Self.ready(confirms: false) { request, _ in Fixture.done(request, screen: chat) }
        _ = try await trusting.perform([Fixture.call("tap", ["element": 1]), Fixture.call("tap", ["element": 2])])
        #expect(trustingPilot.requests[1].actions.map(\.careful) == [nil, nil])
    }

    @Test func whatMovedIsFoundAgainByItsName() async throws {
        let shifted = Fixture.screen([
            Fixture.element("field", "Message", x: 180, y: 400, width: 300),
            Fixture.element("button", "Back", x: 30, y: 80, width: 44),
        ])
        let (worker, pilot, _) = try await Self.ready { request, index in
            if index == 1 {
                return PilotResponse(ok: false, error: "tap: not done.", notes: [], held: nil, moved: true, observation: shifted, ms: 1)
            }
            return Fixture.done(request, screen: shifted)
        }
        let result = try await worker.perform([Fixture.call("tap", ["element": 1], id: "a"), Fixture.call("type", ["text": "hi"], id: "b")])
        #expect(pilot.requests.count == 3)
        #expect(pilot.requests[1].actions.first == PilotAction.tap(180, 700).aiming)
        // Found by its name where it now is, and sent without a second check.
        #expect(pilot.requests[2].actions.map(\.kind) == [.tap, .type])
        #expect(pilot.requests[2].actions[0] == .tap(180, 400))
        #expect(result.outcomes.map(\.failed) == [false, false])
    }

    @Test func aTapAtAPlaceGoesBackToTheModelWhenTheScreenChanged() async throws {
        let (worker, pilot, _) = try await Self.ready { request, index in
            if index == 1 {
                return PilotResponse(ok: false, error: "tap: not done.", notes: [], held: nil, moved: true, observation: chat, ms: 1)
            }
            return Fixture.done(request, screen: chat)
        }
        let first = try await worker.perform([Fixture.call("tap", ["x": 200, "y": 300], id: "a"), Fixture.call("wait", ["seconds": 1], id: "b")])
        #expect(pilot.requests.count == 2)
        #expect(first.outcomes.map(\.failed) == [true, true])
        #expect(first.outcomes[0].text.hasPrefix("Not done: the screen changed"))
        #expect(first.screen != nil)
        // Shown the screen as it is, the model is taken at its word the next time,
        _ = try await worker.perform([Fixture.call("tap", ["x": 200, "y": 300])])
        #expect(pilot.requests[2].actions == [PilotAction.tap(200, 300).carefully])
        // and only that once.
        _ = try await worker.perform([Fixture.call("tap", ["x": 200, "y": 300])])
        #expect(pilot.requests[3].actions == [PilotAction.tap(200, 300).aiming.carefully])
    }

    @Test func stepsBeforeTheChangeStayDoneAndTheRestIsAllOrNothing() async throws {
        let shifted = Fixture.screen([Fixture.element("button", "Back", x: 60, y: 120, width: 44)])
        let (worker, pilot, _) = try await Self.ready { request, index in
            if index == 1 {
                return PilotResponse(ok: false, error: "tap: not done.", notes: ["Typed 2 characters."], held: nil, moved: true, observation: shifted, ms: 1)
            }
            return Fixture.done(request, screen: shifted)
        }
        // Back is still there, but the field is not, so neither tap is tried.
        let result = try await worker.perform([
            Fixture.call("type", ["text": "hi"], id: "a"),
            Fixture.call("tap", ["element": 3], id: "b"),
            Fixture.call("tap", ["element": 1], id: "c"),
        ])
        #expect(pilot.requests.count == 2)
        #expect(result.outcomes.map(\.id) == ["a", "b", "c"])
        #expect(result.outcomes.map(\.failed) == [false, true, true])

        let both = Fixture.screen([
            Fixture.element("button", "Back", x: 60, y: 120, width: 44),
            Fixture.element("field", "Message", x: 180, y: 500, width: 300),
        ])
        let (second, secondPilot, _) = try await Self.ready { request, index in
            if index == 1 {
                return PilotResponse(ok: false, error: "tap: not done.", notes: ["Typed 2 characters."], held: nil, moved: true, observation: both, ms: 1)
            }
            return Fixture.done(request, screen: both)
        }
        let done = try await second.perform([
            Fixture.call("type", ["text": "hi"], id: "a"),
            Fixture.call("tap", ["element": 3], id: "b"),
            Fixture.call("tap", ["element": 1], id: "c"),
        ])
        #expect(secondPilot.requests.count == 3)
        #expect(secondPilot.requests[2].actions.map(\.kind) == [.tap, .tap])
        #expect(secondPilot.requests[2].actions.map(\.x) == [60, 180])
        #expect(secondPilot.requests[2].actions.map(\.y) == [120, 500])
        #expect(secondPilot.requests[2].actions.map(\.aimed) == [nil, nil])
        #expect(done.outcomes.map(\.failed) == [false, false, false])
    }

    @Test func aStepThatFailsStopsTheOnesAfterIt() async throws {
        let (worker, pilot, _) = try await Self.ready { request, _ in
            PilotResponse(ok: false, error: "openApp: com.example.thing could not be opened.", notes: ["Tapped."], held: nil, observation: chat, ms: 1)
        }
        let result = try await worker.perform([
            Fixture.call("tap", ["element": 3], id: "a"),
            Fixture.call("open_app", ["name": "com.example.thing"], id: "b"),
            Fixture.call("wait", ["seconds": 1], id: "c"),
        ])
        #expect(pilot.requests.count == 2)
        #expect(result.outcomes.map(\.failed) == [false, true, true])
        #expect(result.outcomes[1].text == "openApp: com.example.thing could not be opened.")
        #expect(result.outcomes[2].text == "Not done: an earlier step failed.")
        #expect(result.screen != nil)
    }

    @Test func aCallItCannotPlanFailsWithoutTouchingThePhone() async throws {
        let (worker, pilot, _) = try await Self.ready { request, _ in Fixture.done(request, screen: chat) }
        let result = try await worker.perform([
            Fixture.call("tap", ["element": 40], id: "a"),
            Fixture.call("wait", ["seconds": 0], id: "b"),
        ])
        #expect(pilot.requests.count == 1)
        #expect(result.outcomes.map(\.failed) == [true, true])
        #expect(result.outcomes[0].text == "The list has items 1 to 3. There is no item 40.")
        #expect(result.screen == nil)

        var broken = Fixture.call("tap", [:], id: "z")
        broken.problem = "{\"element\":"
        #expect(try await worker.perform([broken]).outcomes[0].text.hasPrefix("The input for tap was not valid JSON"))
    }

    @Test func asksBeforeSendingAndAgainBeforeTheNext() async throws {
        let (worker, pilot, asked) = try await Self.ready(inFront: false, answers: [true, false]) { request, _ in Fixture.done(request, screen: chat) }
        let first = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(asked.questions.map(\.action) == ["Tap “Send”"])
        #expect(asked.questions[0].app == "Messages")
        #expect(first.outcomes.map(\.failed) == [false])
        // It came to the front to ask, went back, looked for the button again, then tapped it.
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[.openApp], [.openApp], [], [.tap]])
        #expect(pilot.requests[1].actions[0].text == "org.kaizosha.mind")
        #expect(pilot.requests[2].actions[0].text == "com.apple.MobileSMS")
        #expect(pilot.requests[4].actions[0] == PilotAction.tap(370, 700).aiming)

        // The answer was for that one message. The next to be sent is asked about like the first.
        let second = try await worker.perform([Fixture.call("tap", ["element": 2], id: "again"), Fixture.call("wait", ["seconds": 0], id: "after")])
        #expect(asked.questions.count == 2)
        #expect(second.outcomes.map(\.failed) == [true, true])
        #expect(second.outcomes[0].text.hasPrefix("The person said no to this."))
        #expect(second.outcomes[1].text == "Not done: the person said no to the step before it.")
    }

    @Test func twoSendsInOneReplyAreTwoQuestions() async throws {
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: [true, true]) { request, _ in Fixture.done(request, screen: chat) }
        let result = try await worker.perform([Fixture.call("tap", ["labels": ["Send", "Send"]], id: "both")])
        #expect(asked.questions.count == 2)
        #expect(result.outcomes.map(\.failed) == [false])
        #expect(pilot.requests.filter { $0.actions.first?.kind == .tap }.count == 2)
    }

    /// A phone whose chat loses its Send button while the person is asked, until the flag is set.
    static func losing(answers: [Bool]) async throws -> (Operator, FakePilot, Asked, Flag) {
        let back = Flag()
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: answers) { request, _ in
            Fixture.done(request, screen: back.value ? chat : gone)
        }
        return (worker, pilot, asked, back)
    }

    @Test func whatWasAllowedAndHadGoneIsNotAskedAboutTwice() async throws {
        let (worker, pilot, asked, back) = try await Self.losing(answers: [true, true])
        let lost = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(lost.outcomes[0].failed)
        #expect(asked.questions.count == 1)
        // Brought back, it is tapped on that same answer,
        back.set(true)
        _ = try await worker.look()
        let done = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(done.outcomes.map(\.failed) == [false])
        #expect(asked.questions.count == 1)
        #expect(pilot.requests.last?.actions == [PilotAction.tap(370, 700).aiming])
        // which was for the one step: the Send after it is asked about.
        _ = try await worker.perform([Fixture.call("tap", ["element": 2], id: "more")])
        #expect(asked.questions.count == 2)
    }

    @Test func aNewTaskForgetsWhatWasAllowed() async throws {
        let (worker, _, asked, back) = try await Self.losing(answers: [true, false])
        _ = try await worker.perform([Fixture.call("tap", ["element": 2])])
        worker.startTask()
        back.set(true)
        _ = try await worker.look()
        let again = try await worker.perform([Fixture.call("tap", ["element": 2])])
        #expect(asked.questions.count == 2)
        #expect(again.outcomes[0].text.hasPrefix("The person said no to this."))
    }

    @Test func whatWasAllowedInOneAppIsNotAllowedInAnother() async throws {
        let mail = Fixture.screen(app: "com.apple.mobilemail", [Fixture.element("button", "Send", x: 370, y: 700, width: 40, height: 40)])
        let moved = Flag()
        let (worker, _, asked) = try await Self.ready(inPlace: true, answers: [true, false]) { request, _ in
            Fixture.done(request, screen: moved.value ? mail : gone)
        }
        _ = try await worker.perform([Fixture.call("tap", ["element": 2])])
        moved.set(true)
        _ = try await worker.look()
        _ = try await worker.perform([Fixture.call("tap", ["element": 1])])
        #expect(asked.questions.map(\.question) == ["Tap “Send” in Messages", "Tap “Send” in Mail"])
    }

    /// The person allowed Send, and it had gone. Tried again after another step, it is looked at first, and
    /// something else that has come under the finger is asked about.
    @Test(arguments: [("Send", 1), ("Pay Now", 2)])
    func whatWasAllowedIsLookedAtAgainAfterAnotherStep(underTheFinger: String, questions: Int) async throws {
        let back = Flag()
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: [true, true]) { request, _ in
            if request.actions.count == 2 {
                return PilotResponse(ok: false, error: "tap: not pressed.", notes: ["Tapped."], held: underTheFinger, observation: pay, ms: 1)
            }
            return Fixture.done(request, screen: back.value ? chat : gone)
        }
        _ = try await worker.perform([Fixture.call("tap", ["element": 2])])
        back.set(true)
        _ = try await worker.look()
        _ = try await worker.perform([Fixture.call("tap", ["element": 1]), Fixture.call("tap", ["element": 2])])
        let together = pilot.requests.first { $0.actions.count == 2 }
        #expect(together?.actions.map(\.careful) == [nil, true])
        #expect(asked.questions.count == questions)
    }

    @Test func askingTurnedOnInTheMiddleOfWorkHoldsFromTheNextStep() async throws {
        let (worker, _, asked) = try await Self.ready(inPlace: true, answers: [true]) { request, _ in Fixture.done(request, screen: chat) }
        let asks = Flag()
        worker.asksFirst = { asks.value }
        worker.startTask()
        _ = try await worker.perform([Fixture.call("tap", ["element": 2])])
        #expect(asked.questions.isEmpty)
        // Turned on in Preferences while the same piece of work goes on.
        asks.set(true)
        _ = try await worker.perform([Fixture.call("tap", ["element": 2])])
        #expect(asked.questions.count == 1)
    }

    @Test func aTapAtAPlaceIsLookedAtFirst() async throws {
        let (worker, pilot, _) = try await Self.ready { request, _ in Fixture.done(request, screen: chat) }
        // The keyboard's own keys are in no list, so a place on it could be its Send.
        _ = try await worker.perform([Fixture.call("tap", ["x": 360, "y": 760])])
        #expect(pilot.requests[1].actions.map(\.careful) == [true])
        // An item of the list is vouched for by the list, and so is a long press on one.
        _ = try await worker.perform([Fixture.call("tap", ["element": 1])])
        _ = try await worker.perform([Fixture.call("tap", ["element": 1, "hold": 0.8])])
        #expect(pilot.requests.suffix(2).map { $0.actions.map(\.careful) } == [[nil], [nil]])
        // After another step a long press is looked at like a tap.
        _ = try await worker.perform([Fixture.call("tap", ["element": 3]), Fixture.call("tap", ["element": 1, "hold": 0.8])])
        #expect(pilot.requests.last?.actions.map(\.careful) == [nil, true])
    }

    @Test func aLineBreakTypedIsAPressOfReturnThatIsLookedAt() async throws {
        let (worker, pilot, asked) = try await Self.ready { request, _ in Fixture.done(request, screen: chat) }
        let result = try await worker.perform([Fixture.call("type", ["text": "one\ntwo\nthree"], id: "lines")])
        let actions = pilot.requests[1].actions
        #expect(actions == [.type("one"), .key("return"), .type("two"), PilotAction.key("return").carefully, .type("three")])
        // The first press is vouched for by the keyboard the model saw. What the key says after it is not known.
        #expect(asked.questions.isEmpty)
        #expect(result.outcomes.map(\.text) == [#"Typed "one" and pressed return. Typed "two" and pressed return. Typed "three"."#])
    }

    @Test func whereReturnSendsEachLineIsAskedAbout() async throws {
        let sending = Fixture.screen(keyboard: true, returnKey: "Send", [Fixture.element("field", "Message", x: 180, y: 700, width: 300, focused: true)])
        let pilot = FakePilot { request, _ in Fixture.done(request, screen: sending) }
        let asked = Asked([true, false])
        let worker = Operator(pilot: pilot, ownBundle: "org.kaizosha.mind")
        worker.ask = { approval in asked.answer(approval) }
        worker.asksInPlace = { true }
        worker.isInFront = { false }
        _ = try await worker.look()
        let result = try await worker.perform([Fixture.call("type", ["text": "one\ntwo", "enter": true], id: "lines")])
        // The first line went out on the first answer. The second is not typed.
        #expect(asked.questions.map(\.action) == ["Press “Send” on the keyboard", "Press “Send” on the keyboard"])
        #expect(pilot.requests.flatMap(\.actions).filter { $0.kind == .type }.map(\.text) == ["one"])
        #expect(result.outcomes.map(\.failed) == [true])
    }

    @Test func whatRanBeforeTheQuestionStillRan() async throws {
        let (worker, pilot, asked) = try await Self.ready(answers: [false]) { request, _ in Fixture.done(request, screen: chat) }
        let result = try await worker.perform([
            Fixture.call("tap", ["element": 1], id: "field"),
            Fixture.call("tap", ["element": 2], id: "send"),
        ])
        #expect(result.outcomes.map(\.failed) == [false, true])
        #expect(asked.questions.count == 1)
        // The tap on the field went out before the person was asked about Send.
        #expect(pilot.requests[1].actions == [PilotAction.tap(180, 700).aiming])
    }

    @Test func aTapThePilotHoldsIsAskedAboutAndThenLetThrough() async throws {
        let (worker, pilot, asked) = try await Self.ready(inFront: false, answers: [true]) { request, index in
            if index == 1 {
                return PilotResponse(ok: false, error: "tap: not pressed.", notes: ["Typed 2 characters."], held: "Send", observation: chat, ms: 1)
            }
            return Fixture.done(request, screen: chat)
        }
        let result = try await worker.perform([
            Fixture.call("type", ["text": "hi"], id: "type"),
            Fixture.call("tap", ["x": 200, "y": 400], id: "send"),
            Fixture.call("wait", ["seconds": 0], id: "wait"),
        ])
        #expect(asked.questions.map(\.action) == ["Tap “Send”"])
        #expect(result.outcomes.map(\.id) == ["type", "send", "wait"])
        #expect(result.outcomes.allSatisfy { !$0.failed })
        let trips = pilot.requests.dropFirst().map { $0.actions.map(\.kind) }
        #expect(trips == [[.type, .tap, .wait], [.openApp], [.openApp], [], [.tap, .wait]])
        #expect(pilot.requests[1].actions[1].careful == true)
        // Allowed, it goes ahead unchecked, at the button's own middle.
        #expect(pilot.requests.last?.actions.first == PilotAction.tap(370, 700).aiming)
    }

    /// What the Pilot found under the finger and the person allowed is allowed that once. When it holds a
    /// tap over a button of the same name again, the person is asked again.
    @Test func whatThePilotHeldIsAskedAboutEachTime() async throws {
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: [true, true]) { request, _ in
            if request.actions.first?.careful == true {
                return PilotResponse(ok: false, error: "tap: not pressed.", notes: [], held: "Send", observation: chat, ms: 1)
            }
            return Fixture.done(request, screen: chat)
        }
        _ = try await worker.perform([Fixture.call("tap", ["x": 200, "y": 400])])
        _ = try await worker.perform([Fixture.call("tap", ["x": 200, "y": 400])])
        #expect(asked.questions.map(\.action) == ["Tap “Send”", "Tap “Send”"])
        // Each was held, the screen was read again once the person had answered, and then it went ahead.
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.careful) } == [[true], [], [nil], [true], [], [nil]])
    }

    @Test func aHeldReturnKeyDoesNotTypeTheTextTwice() async throws {
        let (worker, pilot, asked) = try await Self.ready(inFront: false, answers: [true]) { request, index in
            if index == 1 {
                return PilotResponse(ok: false, error: "key: not pressed.", notes: ["Tapped.", "Typed 2 characters."], held: "Send", observation: chat, ms: 1)
            }
            return Fixture.done(request, screen: chat)
        }
        let result = try await worker.perform([
            Fixture.call("tap", ["element": 1], id: "field"),
            Fixture.call("type", ["text": "hi", "enter": true], id: "type"),
        ])
        #expect(result.outcomes.map(\.failed) == [false, false])
        #expect(asked.questions.map(\.action) == ["Press “Send” on the keyboard"])
        #expect(pilot.requests.last?.actions == [.key("return")])
    }

    @Test func refusedHoldStopsThere() async throws {
        let (worker, pilot, asked) = try await Self.ready(answers: [false]) { request, index in
            index == 1 ? PilotResponse(ok: false, error: "tap: not pressed.", notes: ["Did tap."], held: "Pay Now", observation: chat, ms: 1) : Fixture.done(request, screen: chat)
        }
        let result = try await worker.perform([Fixture.call("tap", ["element": 3], id: "a"), Fixture.call("tap", ["x": 200, "y": 400], id: "b")])
        #expect(asked.questions.map(\.action) == ["Tap “Pay Now”"])
        #expect(result.outcomes.map(\.failed) == [false, true])
        // It came forward to ask and stayed there: nothing was reopened or tapped.
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[.tap, .tap], [.openApp]])
    }

    @Test func saysWhenWhatWasAllowedIsGoneAfterAsking() async throws {
        let empty = Fixture.screen([Fixture.element("button", "Back", x: 30, y: 80)])
        let (worker, _, _) = try await Self.ready(inFront: false, answers: [true]) { request, _ in Fixture.done(request, screen: empty) }
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(result.outcomes[0].failed)
        #expect(result.outcomes[0].text.hasPrefix("The person allowed “Send”, but it was no longer on the screen"))
        #expect(result.screen?.text.contains("Back") == true)
    }

    // MARK: Asked where the person is

    @Test func withTheLiveActivityUpItAsksWithoutLeavingTheApp() async throws {
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: [true]) { request, _ in Fixture.done(request, screen: chat) }
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(asked.questions.map(\.question) == ["Tap “Send” in Messages"])
        // Asked where the person is: mind does not come forward for it, and the Live Activity announces it.
        #expect(asked.questions[0].comesForward == false)
        #expect(asked.questions[0].weight == .sends)
        #expect(result.outcomes.map(\.failed) == [false])
        // mind stayed behind: the button was looked for again where it was, and tapped.
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[], [.tap]])
        #expect(pilot.requests[1].observe?.screenshot == false)
        #expect(pilot.requests[2].actions[0] == PilotAction.tap(370, 700).aiming)
    }

    @Test func refusedWhereThePersonIsNothingIsOpenedOrTapped() async throws {
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: [false]) { request, _ in Fixture.done(request, screen: chat) }
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(asked.questions.count == 1)
        #expect(result.outcomes[0].text.hasPrefix("The person said no to this."))
        // Only the first look: the phone was not touched for the question or after it.
        #expect(pilot.requests.count == 1)
    }

    @Test func aTapThePilotHoldsIsAskedAboutWhereThePersonIs() async throws {
        let (worker, pilot, asked) = try await Self.ready(inPlace: true, answers: [true]) { request, index in
            index == 1 ? PilotResponse(ok: false, error: "tap: not pressed.", notes: [], held: "Pay Now", observation: chat, ms: 1) : Fixture.done(request, screen: pay)
        }
        let result = try await worker.perform([Fixture.call("tap", ["x": 200, "y": 400], id: "pay")])
        #expect(asked.questions.map(\.action) == ["Tap “Pay Now”"])
        // What the button says decides how the question is drawn.
        #expect(asked.questions[0].weight == .spends)
        #expect(result.outcomes.map(\.failed) == [false])
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[.tap], [], [.tap]])
        #expect(pilot.requests.last?.actions.first == PilotAction.tap(200, 600).aiming)
    }

    @Test func aQuestionNobodyAnswersThereBringsMindToTheFront() async throws {
        let forward = Flag()
        let (worker, pilot, _) = try await Self.ready(inPlace: true) { request, _ in
            if request.actions.first?.kind == .openApp {
                forward.set(true)
            }
            return Fixture.done(request, screen: chat)
        }
        worker.patience = .milliseconds(20)
        worker.ask = { _ in
            // Nobody answers until mind has come forward with the question. Waiting for that, and not for
            // a length of time, holds on a Mac too busy to keep time. The limit is for a mind that never
            // comes.
            var waits = 0
            while !forward.value, waits < 2000 {
                try? await Task.sleep(for: .milliseconds(5))
                waits += 1
            }
            return true
        }
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(result.outcomes.map(\.failed) == [false])
        // It came forward with the question after all, so it goes back as it does from its own sheet. The
        // lines after this one read what was asked of the Pilot by its place, so they need it to be so.
        try #require(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[.openApp], [.openApp], [], [.tap]])
        #expect(pilot.requests[1].actions[0].text == "org.kaizosha.mind")
        #expect(pilot.requests[2].actions[0].text == "com.apple.MobileSMS")
    }

    @Test func allowedThereTheStepIsDoneInTheAppItWasAskedAbout() async throws {
        let elsewhere = Fixture.screen(app: "com.apple.mobileslideshow", [Fixture.element("button", "Send", x: 100, y: 100)])
        let (worker, pilot, _) = try await Self.ready(inPlace: true, answers: [true]) { request, index in
            // The person went to another app while they were asked. The first look after the answer finds it.
            Fixture.done(request, screen: index == 1 ? elsewhere : chat)
        }
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(result.outcomes.map(\.failed) == [false])
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[], [.openApp], [.tap]])
        #expect(pilot.requests[2].actions[0].text == "com.apple.MobileSMS")
        // Its own Send, and not the button of the same name in the app that was in front.
        #expect(pilot.requests[3].actions[0] == PilotAction.tap(370, 700).aiming)
    }

    @Test func answeredInMindsOwnSheetItGoesBackToTheApp() async throws {
        // The Live Activity was up, but the person opened mind and answered there.
        let front = Flag()
        let (worker, pilot, _) = try await Self.ready(inPlace: true) { request, _ in
            if request.actions.first?.kind == .openApp {
                front.set(false)
            }
            return Fixture.done(request, screen: chat)
        }
        worker.isInFront = { front.value }
        worker.ask = { _ in
            front.set(true)
            return true
        }
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(result.outcomes.map(\.failed) == [false])
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[.openApp], [], [.tap]])
        #expect(pilot.requests[1].actions[0].text == "com.apple.MobileSMS")
    }

    @Test func aStepWhereTheQuestionWouldOpenIsAskedInMindItself() async throws {
        // Send is at the top of this screen, which is where the Live Activity opens with a question, and
        // where it stays for seconds after the answer. Asked there, the step would wait under it.
        let high = Fixture.screen([Fixture.element("button", "Send", x: 370, y: 60, width: 40, height: 40)])
        let pilot = FakePilot { request, _ in Fixture.done(request, screen: high) }
        let worker = Operator(pilot: pilot, ownBundle: "org.kaizosha.mind")
        worker.isInFront = { false }
        worker.asksInPlace = { true }
        worker.showing = .seconds(30)
        let forward = Flag()
        worker.ask = { approval in
            forward.set(approval.comesForward)
            return true
        }
        _ = try await worker.look()
        let began = ContinuousClock.now
        let result = try await worker.perform([Fixture.call("tap", ["element": 1], id: "send")])
        #expect(result.outcomes.map(\.failed) == [false])
        // It is a question mind brings to the front, and not one for the Live Activity to announce.
        #expect(forward.value)
        #expect(!worker.isAsking)
        // mind comes forward to ask and the app is opened again, as with no Live Activity at all.
        #expect(pilot.requests.dropFirst().map { $0.actions.map(\.kind) } == [[.openApp], [.openApp], [], [.tap]])
        #expect(pilot.requests.dropFirst().first?.actions.first?.text == "org.kaizosha.mind")
        // Nothing was put over the screen, so nothing is waited for.
        #expect(ContinuousClock.now - began < .seconds(10))
    }

    @Test func aTapBelowTheQuestionGoesAhead() async throws {
        // In the chat Send is low on the screen, and a touch there reaches the app while the question is open.
        let (worker, pilot, _) = try await Self.ready(inPlace: true, answers: [true]) { request, _ in Fixture.done(request, screen: chat) }
        worker.showing = .seconds(30)
        let began = ContinuousClock.now
        let result = try await worker.perform([Fixture.call("tap", ["element": 2], id: "send")])
        #expect(result.outcomes.map(\.failed) == [false])
        #expect(ContinuousClock.now - began < .seconds(10))
        #expect(pilot.requests.last?.actions.first == PilotAction.tap(370, 700).aiming)

        // The step after it is aimed under the question, and waits; one aimed lower would not.
        worker.showing = .milliseconds(300)
        worker.startTask()
        let put = Moment()
        worker.ask = { _ in
            put.mark()
            return true
        }
        _ = try await worker.perform([Fixture.call("tap", ["element": 2], id: "again")])
        _ = try await worker.perform([Fixture.call("tap", ["element": 3], id: "back")])
        // Counted from when the question was put, however long the step that put it then took. The
        // question's time begins a moment before the asking does, which is what the slack is for.
        let asked = try #require(put.value)
        #expect(ContinuousClock.now - asked >= .milliseconds(250))
    }

    @Test func willNotWorkItsOwnWindow() async throws {
        let (worker, pilot, _) = try await Self.ready(inFront: true) { request, _ in Fixture.done(request, screen: chat) }
        let blocked = try await worker.perform([Fixture.call("tap", ["element": 3], id: "a"), Fixture.call("wait", ["seconds": 0], id: "b")])
        #expect(blocked.outcomes.map(\.failed) == [true, true])
        #expect(blocked.outcomes[0].text.hasPrefix("mind's own window is in front"))
        #expect(pilot.requests.count == 1)

        // A step that does not touch it runs, and the trip stops short of the one that would.
        let mixed = try await worker.perform([Fixture.call("wait", ["seconds": 0], id: "a"), Fixture.call("tap", ["element": 3], id: "b")])
        #expect(mixed.outcomes.map(\.failed) == [false, true])
        #expect(pilot.requests.last?.actions == [.wait(0)])

        // Leaving it is always allowed, and what follows the leaving goes along.
        let leaving = try await worker.perform([Fixture.call("open_app", ["name": "Settings"]), Fixture.call("tap", ["x": 200, "y": 300])])
        #expect(leaving.outcomes.allSatisfy { !$0.failed })
        #expect(pilot.requests.last?.actions.map(\.kind) == [.openApp, .tap])
    }

    @Test func tellsTheModelWhenAnotherAppCameForward() async throws {
        let (worker, _, _) = try await Self.ready { request, _ in
            PilotResponse(ok: true, error: nil, notes: ["Asked for com.apple.Maps, but com.apple.springboard is in front."], held: nil, observation: chat, ms: 1)
        }
        let result = try await worker.perform([Fixture.call("open_app", ["name": "Maps"])])
        #expect(result.outcomes[0].text == "Asked for com.apple.Maps, but com.apple.springboard is in front.")
    }

    @Test func aPhoneWithNoPilotIsAnErrorNotAResult() async throws {
        let (worker, _, _) = try await Self.ready { _, _ in throw PilotUnreachable(detail: "Could not connect.") }
        await #expect(throws: PilotUnreachable.self) { try await worker.perform([Fixture.call("wait", ["seconds": 0])]) }
    }

    @Test func asksForPicturesAtTheChosenSize() async throws {
        let (worker, pilot, _) = try await Self.ready { request, _ in Fixture.done(request, screen: chat) }
        worker.options.scale = 2
        worker.options.pictures = false
        _ = try await worker.perform([Fixture.call("tap", ["x": 360, "y": 1400])])
        #expect(pilot.requests[1].actions == [PilotAction.tap(180, 700).aiming.carefully])
        #expect(pilot.requests[1].observe?.imageScale == 2)
        #expect(pilot.requests[1].observe?.screenshot == false)
    }
}

/// The conversation with nothing left in it to send.
private let gone = Fixture.screen([Fixture.element("button", "Back", x: 30, y: 80)])

/// A checkout, with the button the Pilot held under the finger.
private let pay = Fixture.screen(app: "com.apple.MobileSMS", [
    Fixture.element("button", "Pay Now", x: 200, y: 600, width: 300),
    Fixture.element("button", "Back", x: 30, y: 80, width: 44),
])

/// A yes or no that the scripted phone and the test both reach.
/// When something happened, for a closure to say and a test to read.
final class Moment: @unchecked Sendable {
    private let lock = NSLock()
    private var held: ContinuousClock.Instant?

    var value: ContinuousClock.Instant? {
        lock.withLock { held }
    }

    func mark() {
        lock.withLock { held = .now }
    }
}

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var held = false

    var value: Bool {
        lock.withLock { held }
    }

    func set(_ value: Bool) {
        lock.withLock { held = value }
    }
}

/// Answers the operator's questions from a list, and keeps the questions.
@MainActor
final class Asked {
    private var answers: [Bool]
    private(set) var questions: [Approval] = []

    init(_ answers: [Bool]) {
        self.answers = answers
    }

    func queue(_ more: [Bool]) {
        answers += more
    }

    func answer(_ approval: Approval) -> Bool {
        questions.append(approval)
        return answers.isEmpty ? false : answers.removeFirst()
    }
}

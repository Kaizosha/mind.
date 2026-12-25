import UIKit

/// A step the person is asked about before it runs.
struct Approval: Sendable, Equatable, Identifiable {
    var id = UUID()
    /// What is about to be done, such as Tap “Send”.
    var action: String
    /// The app it would be done in, when that is known.
    var app: String
    /// What the step does, which decides how the question is drawn.
    var weight = Risk.Weight.sends
    /// Whether mind comes to the front to ask this, having been behind. Such a question is not announced
    /// in the Live Activity: it would open over the app being left, and be gone again.
    var comesForward = false

    /// The whole question in a line: Tap “Send” in Messages.
    var question: String {
        app.isEmpty ? action : "\(action) in \(app)"
    }
}

/// Carries out a model's tool calls on the phone, through the Pilot.
///
/// Calls that arrive together go to the Pilot together, so a tap, some typing and a press of return cost
/// one trip. A step that would send, spend or destroy waits for the person, whether this notices it on the
/// screen the model saw or the Pilot notices it under the finger.
@MainActor
final class Operator {
    struct Options: Sendable, Equatable {
        /// Whether a screenshot goes along with the list of what is on screen.
        var pictures = true
        /// Screenshot pixels for each screen point.
        var scale = 1.0
        var quality = 0.5
        var maxElements = 110
        /// The longest to wait for the screen to stop moving after an action.
        var settleMaxMs = 1500
    }

    struct Performance: Sendable, Equatable {
        var outcomes: [ToolOutcome]
        /// The screen after the last step that ran. Nil when nothing ran.
        var screen: ScreenView?
    }

    let pilot: any PilotControlling
    let ownBundle: String
    var options = Options()
    /// Asks the person whether a step may go ahead.
    var ask: @MainActor (Approval) async -> Bool = { _ in false }
    /// Whether the person wants to be asked before a step that sends, spends or destroys, as they have it
    /// now. It is read at every step, so that turned on in the middle of work it holds from the next one.
    var asksFirst: @MainActor () -> Bool = { true }
    /// Whether mind's own window is what the phone is showing.
    var isInFront: @MainActor () -> Bool = { UIApplication.shared.applicationState == .active }
    /// Whether the person can be asked where they are, in the Live Activity, with mind left behind.
    var asksInPlace: @MainActor () -> Bool = { false }
    /// How long a question put in the Live Activity waits there before mind comes to the front with it.
    var patience = Duration.seconds(15)
    /// How long the Live Activity is taken to stay open over the top of the screen once a question is put
    /// in it: the Dynamic Island, or the banner on an iPhone without one. iOS closes it by itself a little
    /// over six seconds after the question is put, and an answer given in it neither shortens nor
    /// lengthens that. The rest is margin.
    var showing = Duration.milliseconds(7500)
    /// How far down the screen that showing reaches, in points. A touch below it reaches the app beneath,
    /// and one above it would press the Live Activity instead.
    static let reach = 220.0

    /// The screen as the model last saw it. Item numbers in its calls are looked up here.
    private(set) var seen: PilotObservation? {
        didSet {
            if let app = seen?.app, !app.isEmpty, app != ownBundle {
                worked = app
            }
        }
    }

    /// The app that was last worked, which is where to go back to after the person has been asked something.
    private var worked: String?
    /// Whether the person is being asked about a step right now.
    private(set) var isAsking = false
    /// The app a question was put over, in the Live Activity, when it was allowed there with mind left
    /// behind. The step it was about is found again in that app before it is done.
    private var askedOver: String?
    /// Until when a question's showing in the Live Activity may still stand over the top of the screen.
    private var coveredUntil: ContinuousClock.Instant?
    /// A step the person said yes to: the label of what is pressed, in lowercase, and the app it is in.
    private struct Allowance: Hashable {
        var app: String
        var label: String
    }

    /// What the person allowed in this task that could not be done then: it had gone from the screen by the
    /// time they answered, or the screen had moved. Each is good for that one step, so that they are not
    /// asked about it twice, and is spent when the step is tried again.
    private var allowed: Set<Allowance> = []

    private func allowance(for label: String) -> Allowance {
        Allowance(app: seen?.app ?? "", label: label.lowercased())
    }

    init(pilot: any PilotControlling, ownBundle: String = Bundle.main.bundleIdentifier ?? "org.kaizosha.mind") {
        self.pilot = pilot
        self.ownBundle = ownBundle
    }

    /// Set when a step was held back because the screen had changed and could not be aimed again.
    private var insists = false

    /// What each trip to the Pilot in this task cost, in its own words, for finding what is slow. A
    /// question put to the person is in it too: where it was put, and how long the answer took.
    private(set) var journal: [String] = []

    private func note(_ response: PilotResponse, actions: Int) {
        var parts = ["\(actions) actions", "\(Int(response.ms)) ms"]
        for (name, value) in (response.laps ?? [:]).sorted(by: { $0.key < $1.key }) {
            parts.append("\(name) \(Int(value))")
        }
        for (name, value) in (response.observation?.timings ?? [:]).sorted(by: { $0.key < $1.key }) {
            parts.append("see.\(name) \(Int(value))")
        }
        journal.append(parts.joined(separator: ", "))
    }

    /// Forgets what the person allowed, for a new task.
    func startTask() {
        allowed = []
        insists = false
        journal = []
    }

    /// Forgets the screen, for a new conversation.
    func forget() {
        seen = nil
        worked = nil
        allowed = []
    }

    /// Whether the name of an app may stand for something in the app in front: a button or a tab that is
    /// called the same, or settings of its own.
    func shows(_ app: String) -> Bool {
        guard let seen, seen.app != ownBundle, seen.app != AppDirectory.homeScreen else { return false }
        return app == "Settings" || (seen.elements ?? []).contains { $0.label.localizedCaseInsensitiveContains(app) }
    }

    /// Whether no app is in front that the person's words could be about: mind's own window is, or the Home Screen.
    var isBetweenApps: Bool {
        seen?.app == ownBundle || seen?.app == AppDirectory.homeScreen
    }

    /// Brings back the app that was being worked, when mind's own window has come in front of it.
    func returnToWork() async throws {
        guard isInFront(), let worked else { return }
        var options = observing
        options.screenshot = false
        let response = try await pilot.run(PilotRequest(actions: [.openApp(worked)], observe: options, askerInFront: true))
        if let observation = response.observation {
            seen = observation
        }
    }

    private var observing: PilotObserveOptions {
        PilotObserveOptions(
            screenshot: options.pictures,
            imageScale: options.scale,
            quality: options.quality,
            elements: true,
            maxElements: options.maxElements,
            settle: true,
            settleMaxMs: options.settleMaxMs
        )
    }

    /// Reads the screen without touching it.
    func look() async throws -> ScreenView {
        if isInFront() {
            // mind's own window is all there is to see, and nothing in it is to be worked. The Pilot is
            // asked only whether it is there, which saves reading a screen that would be thrown away.
            let status = try await pilot.status()
            let own = PilotObservation(
                app: ownBundle, screenWidth: status.screenWidth, screenHeight: status.screenHeight, landscape: false,
                keyboard: false, returnKey: nil, changed: nil, elements: nil, image: nil, imageWidth: nil,
                imageHeight: nil, timings: [:]
            )
            seen = own
            return ScreenText.view(of: own, scale: options.scale, ownBundle: ownBundle)
        }
        let response = try await pilot.run(PilotRequest(actions: [], observe: observing))
        note(response, actions: 0)
        guard let observation = response.observation else {
            throw PilotUnreachable(detail: "It sent no screen.")
        }
        seen = observation
        return ScreenText.view(of: observation, scale: options.scale, ownBundle: ownBundle)
    }

    private struct Item {
        var call: ToolCall
        var plan: Plan?
        var failure = ""
        /// The answer it goes ahead on, when it is a step the person was asked about.
        var allowance: Allowance?
    }

    /// Runs the calls of one reply in order and gives a result for each. It throws only when the Pilot cannot
    /// be reached or the task is cancelled; a step that fails is a result, and the steps after it are not run.
    /// Without `looks` it is over with the last step, and what the screen then shows is not waited for.
    func perform(_ calls: [ToolCall], looks: Bool = true, progress: (String) -> Void = { _ in }) async throws -> Performance {
        let before = seen
        // Told once that the screen had changed, the model has looked again: what it now aims at a place goes ahead.
        let insisting = insists
        insists = false
        let items = calls.flatMap(Planner.parts(of:)).map { call -> Item in
            if let problem = call.problem {
                return Item(call: call, failure: "The input for \(call.name) was not valid JSON: \(problem.clipped(to: 200))")
            }
            do {
                var plan = try Planner.plan(call, on: before, scale: options.scale)
                if insisting, plan.aim == nil {
                    for index in plan.actions.indices {
                        plan.actions[index].aimed = nil
                    }
                }
                return Item(call: call, plan: plan)
            } catch let failure as ToolFailure {
                return Item(call: call, failure: failure.message)
            } catch {
                return Item(call: call, failure: error.localizedDescription)
            }
        }

        var outcomes: [ToolOutcome] = []
        var latest: PilotObservation?
        var pending: [Item] = []
        var halted: String?
        // Whether a step before this one may have changed the screen since the model saw it.
        var disturbed = false

        func record(_ item: Item, _ text: String, failed: Bool = false) {
            outcomes.append(ToolOutcome(id: item.call.id, name: item.call.name, text: text, failed: failed))
        }

        /// What was allowed and then not tried stays allowed, for when the model comes back to it.
        func keep(_ item: Item) {
            if let allowance = item.allowance {
                allowed.insert(allowance)
            }
        }

        func halt(_ reason: String, skipping rest: [Item]) {
            halted = reason
            for item in rest {
                record(item, "Not done: \(reason)", failed: true)
                keep(item)
            }
        }

        /// Sends what is waiting to the Pilot. False when a step failed, and the rest were given up.
        func flush() async throws -> Bool {
            var queue = pending
            pending = []
            while let first = queue.first, first.plan != nil {
                try Task.checkCancellation()
                // Nothing may touch mind's own window, so a trip stops short of the first step that would.
                var size = queue.count
                if isInFront() {
                    for (index, item) in queue.enumerated() {
                        guard let waiting = item.plan, !waiting.leaves else { break }
                        if waiting.touches {
                            size = index
                            break
                        }
                    }
                }
                guard size > 0 else {
                    record(first, "mind's own window is in front and cannot be worked. Open the app you need with open_app or open_url, or press home, then go on.", failed: true)
                    keep(first)
                    halt("an earlier step failed.", skipping: Array(queue.dropFirst()))
                    return false
                }
                let trip = Array(queue.prefix(size))
                for item in trip {
                    if let doing = item.plan?.doing {
                        progress(doing)
                    }
                }
                let sent = trip.flatMap { $0.plan?.actions ?? [] }
                try await clearTheTop(for: sent)
                let response = try await pilot.run(PilotRequest(actions: sent, observe: looks ? observing : nil, askerInFront: isInFront()))
                note(response, actions: sent.count)
                if let observation = response.observation {
                    latest = observation
                    seen = observation
                }
                // The Pilot gives a note for each action that ran, so whole steps are counted off from the front.
                var ran = response.ok ? Int.max : response.notes.count
                var notes = response.notes[...]
                var counted = 0
                while counted < size, let item = queue.first, let itemPlan = item.plan, ran >= itemPlan.actions.count {
                    record(item, Self.account(of: itemPlan, notes: Array(notes.prefix(itemPlan.actions.count))))
                    notes = notes.dropFirst(itemPlan.actions.count)
                    if !response.ok {
                        ran -= itemPlan.actions.count
                    }
                    queue.removeFirst()
                    counted += 1
                }
                if response.ok {
                    continue
                }
                guard let stuck = queue.first, var stuckPlan = stuck.plan, !stuckPlan.actions.isEmpty else {
                    return true
                }
                if response.moved == true {
                    // The screen was not as the model saw it. What was aimed at a thing is found again by its name
                    // on the screen as it is now; what was aimed at a place goes back to the model.
                    var again = queue
                    again[0].plan?.actions.removeFirst(min(ran, stuckPlan.actions.count - 1))
                    var found = false
                    if let fresh = response.observation, fresh.app != ownBundle {
                        found = true
                        for index in again.indices {
                            guard let waiting = again[index].plan, waiting.isAimed else { continue }
                            guard let aimed = Planner.retarget(waiting, on: fresh) else {
                                found = false
                                break
                            }
                            again[index].plan = aimed
                        }
                    }
                    guard found else {
                        insists = true
                        record(stuck, Self.shifted, failed: true)
                        keep(stuck)
                        halt("the screen changed, so it has to be looked at again.", skipping: Array(queue.dropFirst()))
                        return false
                    }
                    queue = again
                    continue
                }
                guard let held = response.held else {
                    record(stuck, response.error ?? "The step failed.", failed: true)
                    halt("an earlier step failed.", skipping: Array(queue.dropFirst()))
                    return false
                }
                // What this step had already done is not done twice.
                stuckPlan.actions.removeFirst(min(ran, stuckPlan.actions.count - 1))
                let met = allowance(for: held)
                // Asking may have been turned off since this was sent to be looked at. Otherwise an answer is
                // good for one step: this one's, when it was given for this very control and the control
                // could not be pressed then.
                let asks = asksFirst()
                var approved = !asks || stuck.allowance == met || allowed.remove(met) != nil
                var left = false
                if !approved {
                    let pressing = stuckPlan.actions[0].kind == .key
                    (approved, left) = try await confirm(pressing ? "Press “\(held)” on the keyboard" : "Tap “\(held)”", label: held, for: stuckPlan.actions)
                }
                guard approved else {
                    record(stuck, Self.refusal, failed: true)
                    halt("the person said no to the step before it.", skipping: Array(queue.dropFirst()))
                    return false
                }
                if let other = stuck.allowance, other != met {
                    // It had leave for something else, which is not what it met. That is still to be done.
                    allowed.insert(other)
                }
                queue[0].allowance = asks ? met : nil
                // Allowed, it goes ahead without being looked at again.
                stuckPlan.actions[0].careful = nil
                if left {
                    switch try await aimAgain(stuckPlan, label: held) {
                    case .ready(let aimed):
                        stuckPlan = aimed
                    case .lost(let why):
                        record(stuck, why, failed: true)
                        keep(queue[0])
                        halt("the screen changed while the person was asked.", skipping: Array(queue.dropFirst()))
                        return false
                    }
                }
                queue[0].plan = stuckPlan
            }
            return true
        }

        enum Aimed {
            case ready(Plan)
            case lost(String)
        }

        /// Coming back from mind's own window can move things, and so can the time a question takes, so a
        /// step that was allowed is found again by its label before it is done.
        func aimAgain(_ plan: Plan, label: String) async throws -> Aimed {
            var options = observing
            options.screenshot = false
            let over = askedOver
            askedOver = nil
            var response = try await pilot.run(PilotRequest(actions: [], observe: options))
            if let over, let app = response.observation?.app, !app.isEmpty, app != over {
                // Asked where they were, the person has gone elsewhere since. The step belongs to the app it
                // was asked about, and is looked for there.
                response = try await pilot.run(PilotRequest(actions: [.openApp(over)], observe: options, askerInFront: isInFront()))
            }
            guard let observation = response.observation, var first = plan.actions.first else {
                return .ready(plan)
            }
            switch first.kind {
            case .tap, .doubleTap, .longPress:
                let matches = (observation.elements ?? []).filter { $0.label.caseInsensitiveCompare(label) == .orderedSame }
                let fromX = first.x ?? 0
                let fromY = first.y ?? 0
                guard let nearest = matches.min(by: { hypot($0.x - fromX, $0.y - fromY) < hypot($1.x - fromX, $1.y - fromY) }) else {
                    latest = observation
                    seen = observation
                    return .lost("The person allowed “\(label)”, but it was no longer on the screen after they were asked. Bring it back and tap it again; they will not be asked twice.")
                }
                first.x = nearest.x
                first.y = nearest.y
                var aimed = plan
                aimed.actions[0] = first
                return .ready(aimed)
            case .key:
                guard observation.keyboard else {
                    latest = observation
                    seen = observation
                    return .lost("The person allowed pressing “\(label)”, but the keyboard went away while they were asked. Tap the field and press return again; they will not be asked twice.")
                }
                return .ready(plan)
            default:
                return .ready(plan)
            }
        }

        // Whether the step before this one was a press on one of an app's own keys.
        var afterKey = false
        for (position, planned) in items.enumerated() {
            var item = planned
            if let halted {
                record(item, "Not done: \(halted)", failed: true)
                continue
            }
            guard var plan = item.plan else {
                if try await flush() {
                    record(item, item.failure, failed: true)
                    halted = "an earlier step failed."
                } else {
                    record(item, "Not done: \(halted ?? "an earlier step failed.")", failed: true)
                }
                continue
            }
            if asksFirst() {
                // Whether the person has just said yes to this very step.
                var answered = false
                if let risk = plan.risk, let label = plan.riskLabel {
                    // An answer is good for one step, so a second Send is asked about like the first. The one
                    // answer that is still good is for a step that was allowed and could not be done then.
                    if allowed.remove(allowance(for: label)) == nil {
                        guard try await flush() else {
                            record(item, "Not done: \(halted ?? "an earlier step failed.")", failed: true)
                            continue
                        }
                        let (approved, left) = try await confirm(risk, label: label, for: plan.actions)
                        guard approved else {
                            record(item, Self.refusal, failed: true)
                            halted = "the person said no to the step before it."
                            continue
                        }
                        item.allowance = allowance(for: label)
                        if left, plan.touches {
                            switch try await aimAgain(plan, label: plan.aim?.label ?? label) {
                            case .ready(let aimed):
                                plan = aimed
                            case .lost(let why):
                                record(item, why, failed: true)
                                keep(item)
                                halted = "the screen changed while the person was asked."
                                continue
                            }
                        }
                        answered = true
                    } else {
                        item.allowance = allowance(for: label)
                    }
                }
                if !answered {
                    // A tap on an item of the list the model has just seen is vouched for by that list. One that
                    // follows other steps is not, and neither is one at a place the model gave, which could be on
                    // anything: the Pilot looks under the finger before those land. That goes for a step allowed
                    // before too: the person allowed the button by that name, and not whatever has come to stand
                    // where it was. A key pressed straight after another is on the same pad, which those presses
                    // leave as it was.
                    for index in plan.actions.indices where plan.actions[index].canBeHeld {
                        let isKey = plan.actions[index].kind == .key
                        let vouched = !disturbed && before != nil && (isKey ? before?.keyboard == true : plan.listed)
                        if !vouched, !(afterKey && plan.pressesKey) {
                            plan.actions[index].careful = true
                        }
                    }
                }
            }
            if plan.pressesKey, items.indices.contains(position + 1), items[position + 1].plan?.pressesKey == true {
                // Another key follows, so the screen is not waited on in between.
                plan.actions[0].brisk = true
            }
            afterKey = plan.pressesKey
            if plan.actions.contains(where: { $0.kind != .wait }) {
                disturbed = true
            }
            item.plan = plan
            pending.append(item)
        }
        _ = try await flush()

        return Performance(
            outcomes: Self.together(outcomes),
            screen: latest.map { ScreenText.view(of: $0, scale: options.scale, ownBundle: ownBundle) }
        )
    }

    /// One result for each call. A call that stood for several presses is told of them all in one.
    nonisolated static func together(_ outcomes: [ToolOutcome]) -> [ToolOutcome] {
        var joined: [ToolOutcome] = []
        for outcome in outcomes {
            guard let last = joined.last, last.id == outcome.id else {
                joined.append(outcome)
                continue
            }
            if !last.text.hasSuffix(outcome.text) {
                joined[joined.count - 1].text += " " + outcome.text
            }
            joined[joined.count - 1].failed = last.failed || outcome.failed
        }
        return joined
    }

    private static let shifted = "Not done: the screen changed before this could be done, so it would not have landed where it was aimed. The screen as it is now follows. Decide again from that."

    private static let refusal = "The person said no to this. Do not try to do it another way. Tell them it was not done and ask what they would like instead."

    /// What to tell the model a step did.
    private static func account(of plan: Plan, notes: [String]) -> String {
        if plan.reportsNotes, let odd = notes.first(where: { $0.hasPrefix("Asked for") }) {
            return odd
        }
        return plan.done
    }

    /// Whether one of these actions would put a finger where the Live Activity opens with a question.
    private func reachesTheShowing(_ actions: [PilotAction]) -> Bool {
        // With the screen on its side the showing is somewhere else on it, so every touch counts.
        let turned = seen?.landscape == true
        return actions.contains { action in
            switch action.kind {
            case .tap, .doubleTap, .longPress, .swipe:
                turned || (action.y ?? .infinity) < Self.reach || (action.y2 ?? .infinity) < Self.reach
            default:
                false
            }
        }
    }

    /// Waits for the Live Activity's showing of a question to close, when one of these actions would put a
    /// finger under it: there the finger would press the Live Activity, and not the app. A touch lower down
    /// reaches the app while the showing is still open, and is not held up.
    private func clearTheTop(for actions: [PilotAction]) async throws {
        guard let until = coveredUntil else { return }
        guard ContinuousClock.now < until else {
            coveredUntil = nil
            return
        }
        guard reachesTheShowing(actions) else { return }
        try await Task.sleep(until: until, clock: .continuous)
        coveredUntil = nil
    }

    /// Asks the person. With another app showing they are asked where they are, in the Live Activity, when
    /// there is one to ask in and the question would not open over the very thing that is to be pressed;
    /// mind comes to the front with the question only if nobody answers it there. Otherwise it comes to
    /// the front at once. left is true when the step has to be found again before it is done: the app
    /// that was being worked was left, or the question stood over it.
    ///
    /// - Parameter actions: What the step would do, for knowing where on the screen it lands.
    private func confirm(_ question: String, label: String, for actions: [PilotAction]) async throws -> (approved: Bool, left: Bool) {
        isAsking = true
        defer { isAsking = false }
        askedOver = nil
        let target = seen?.app ?? ""
        let elsewhere = !target.isEmpty && target != ownBundle
        let away = !isInFront()
        // A step at the top of the screen is asked about in mind itself: the question would open over it,
        // and stay there for seconds after the answer, with the step waiting under it.
        let there = away && asksInPlace() && !reachesTheShowing(actions)
        let approval = Approval(
            action: question,
            app: elsewhere ? AppDirectory.name(for: target) : "",
            weight: Risk.weight(of: label),
            comesForward: away && !there
        )
        var summons: Task<Bool, Never>?
        if there {
            // Put there, the question opens over the top of the screen, and stays a while whatever is answered.
            coveredUntil = ContinuousClock.now + showing
            summons = Task { [pilot, ownBundle, patience] in
                guard (try? await Task.sleep(for: patience)) != nil else { return false }
                // Begun, it is seen through: given up half way, there would be no telling which app is in front.
                return await Task { (try? await pilot.run(PilotRequest(actions: [.openApp(ownBundle)], observe: nil))) != nil }.value
            }
        } else if away {
            _ = try await pilot.run(PilotRequest(actions: [.openApp(ownBundle)], observe: nil))
        }
        let put = ContinuousClock.now
        let approved = await ask(approval)
        summons?.cancel()
        let summoned = await summons?.value ?? false
        let took = (ContinuousClock.now - put).components
        journal.append([
            "asked " + (summons != nil ? "in the Live Activity" : away ? "in mind, brought to the front" : "in mind"),
            (approved ? "allowed" : "refused") + " after \(took.seconds * 1000 + took.attoseconds / 1_000_000_000_000_000) ms",
        ].joined(separator: ", ") + (summoned ? ", mind having come to the front" : ""))
        try Task.checkCancellation()
        guard approved, away, elsewhere else { return (approved, false) }
        if summons != nil, !summoned, !isInFront() {
            // Allowed where the person was. Nothing was left, but the question took its time.
            askedOver = target
        } else {
            _ = try await pilot.run(PilotRequest(actions: [.openApp(target)], observe: nil, askerInFront: isInFront()))
        }
        return (true, true)
    }
}

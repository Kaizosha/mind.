import ActivityKit
import Foundation

/// Keeps the Live Activity in step with what mind is doing: starts it, updates it, and ends it.
///
/// iOS starts a Live Activity only for an app that is in front, so the first showing waits for that: it is
/// asked for whenever the app is not behind, asked again a moment after a refusal, and asked for once more
/// when the app comes to the front. Once it is up it is updated from the background too. Every showing is given two minutes to live and is
/// renewed each minute, so that if the app is ever ended behind its back the activity says so, and does
/// not go on claiming that it listens.
///
/// One showing is given no end: a session whose microphone the person turned off. Nothing is running
/// then, and nothing needs to be: the activity stays so that the microphone can be turned on from it, and
/// what it says is true whether the app is running or not.
@MainActor
final class ActivityKeeper {
    typealias State = MindActivityAttributes.ContentState

    /// The activity that is up, by the name the system gave it.
    private var current: String?
    private var shown: State?
    /// Updates go out one at a time, in the order they were made.
    private var last: Task<Void, Never>?
    private var renewing: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    /// A line for the record when the system would not start it.
    var note: (String) -> Void = { _ in }
    /// Called when the activity was taken off the screen by the person or by the system, and not from here.
    var removed: () -> Void = {}
    /// Called a moment after the system would not start it, to have it asked for again: an app on its way
    /// to the front is refused, and is in front a moment later.
    var again: () -> Void = {}
    private var attempts = 0
    private var retrying: Task<Void, Never>?
    /// Whether a new question comes with the system's sound, as a notification does. Without, it comes silently.
    var sounds = true

    private nonisolated static let life: TimeInterval = 120

    /// Whether the person lets this app show Live Activities at all.
    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Whether an activity is on the screen now, for a question to be put in.
    var isShowing: Bool {
        current.map { Self.isUp($0) } ?? false
    }

    /// Takes up what an earlier run of the app left on the screen, so that it is brought up to date or
    /// ended from here, and ends any others. Gives what the one taken up says: a session whose microphone
    /// was turned off is still there after the app has been ended and started again.
    @discardableResult
    func adopt() -> State? {
        guard current == nil else { return shown }
        let left = Activity<MindActivityAttributes>.activities.filter { Self.isUp($0.activityState) }
        guard let first = left.first else { return nil }
        let id = first.id
        current = id
        shown = first.content.state
        if left.count > 1 {
            send { await Self.end(allBut: id) }
        }
        renew()
        watch(id)
        return shown
    }

    /// Shows this state, or with nil, nothing.
    /// - Parameters:
    ///   - inFront: Whether the app is on the screen, which is the only time an activity can start.
    ///   - announcing: Whether a new question may be announced. One that mind is coming to the front to
    ///     ask in its own sheet is not: it would open over the app being left, and be gone again.
    func show(_ state: State?, inFront: Bool, announcing: Bool = true) {
        guard let state else {
            settle()
            end()
            return
        }
        if let current, !Self.isUp(current) {
            // Taken off the screen behind the app's back. A session that was only waiting there is over.
            forget()
            if state.phase == .muted {
                removed()
                return
            }
        }
        if let current {
            guard state != shown else { return }
            // A question that was not there before is announced when the app is behind: the Dynamic Island
            // opens with it and the Lock Screen lights, so that it can be answered where the person is.
            let asks = announcing && !inFront && state.phase == .asking && state.question != nil && state.question != shown?.question
            shown = state
            let sounds = sounds
            send { await Self.update(current, to: state, announcing: asks ? sounds : nil) }
        } else if inFront, isAllowed {
            do {
                let content = ActivityContent(state: state, staleDate: Self.staleDate(for: state))
                let id = try Activity.request(attributes: MindActivityAttributes(), content: content, pushType: nil).id
                current = id
                shown = state
                settle()
                renew()
                watch(id)
            } catch {
                note("the Live Activity did not start: " + error.localizedDescription)
                tryAgain()
            }
        }
    }

    /// Asks again shortly, a few times and no more: an app that stays behind is refused every time, and is
    /// asked for the activity when it next comes to the front.
    private func tryAgain() {
        guard attempts < 3, retrying == nil else { return }
        attempts += 1
        retrying = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self, !Task.isCancelled else { return }
            self.retrying = nil
            self.again()
        }
    }

    private func settle() {
        attempts = 0
        retrying?.cancel()
        retrying = nil
    }

    /// Waits until everything asked for so far has reached the system. A button in the activity has the
    /// system run the app for a moment, and what the button did has to show before that moment is over.
    func settled() async {
        await last?.value
    }

    private func end() {
        guard let current else { return }
        forget()
        send { await Self.end(current) }
    }

    private func forget() {
        renewing?.cancel()
        renewing = nil
        watching?.cancel()
        watching = nil
        shown = nil
        current = nil
    }

    /// Gives what is showing another two minutes, each minute, for as long as it is showing.
    private func renew() {
        renewing?.cancel()
        renewing = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self, !Task.isCancelled, let current = self.current, let shown = self.shown else { return }
                guard shown.phase != .muted else { continue }
                self.send { await Self.update(current, to: shown) }
            }
        }
    }

    /// Notices when the activity is taken off the screen from outside: swiped away, or ended by the system
    /// after its hours.
    private func watch(_ id: String) {
        watching?.cancel()
        watching = Task { [weak self] in
            guard await Self.gone(id), !Task.isCancelled, let self, self.current == id else { return }
            self.forget()
            self.removed()
        }
    }

    private func send(_ work: @escaping @Sendable () async -> Void) {
        let before = last
        last = Task {
            await before?.value
            await work()
        }
    }

    // The system's activities are looked up by name each time, away from the main actor: they are not
    // values that may be carried from one to the other.

    private nonisolated static func isUp(_ state: ActivityState) -> Bool {
        state == .active || state == .stale
    }

    private nonisolated static func isUp(_ id: String) -> Bool {
        Activity<MindActivityAttributes>.activities.contains { $0.id == id && isUp($0.activityState) }
    }

    /// A session with its microphone off has no end to announce. Everything else is believed for two minutes.
    private nonisolated static func staleDate(for state: State) -> Date? {
        state.phase == .muted ? nil : Date().addingTimeInterval(life)
    }

    /// A sound file that holds silence. An announcement has to name a sound, and has no way to name none.
    nonisolated static let quiet = "Quiet.wav"

    /// - Parameter announcing: With a value the update is announced, as a notification is. True gives it
    ///   the system's sound; false keeps it silent.
    private nonisolated static func update(_ id: String, to state: State, announcing: Bool? = nil) async {
        for activity in Activity<MindActivityAttributes>.activities where activity.id == id {
            let content = ActivityContent(state: state, staleDate: staleDate(for: state))
            if let announcing {
                let alert = AlertConfiguration(title: "Allow this?", body: "\(state.line)", sound: announcing ? .default : .named(quiet))
                await activity.update(content, alertConfiguration: alert)
            } else {
                await activity.update(content)
            }
        }
    }

    /// Ends the activity of this name.
    private nonisolated static func end(_ id: String) async {
        for activity in Activity<MindActivityAttributes>.activities where activity.id == id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func end(allBut id: String) async {
        for activity in Activity<MindActivityAttributes>.activities where activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Returns true once the activity of this name is no longer on the screen.
    private nonisolated static func gone(_ id: String) async -> Bool {
        guard let activity = Activity<MindActivityAttributes>.activities.first(where: { $0.id == id }) else { return true }
        for await state in activity.activityStateUpdates where state == .dismissed || state == .ended {
            return true
        }
        return false
    }
}

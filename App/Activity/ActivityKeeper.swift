import ActivityKit
import Foundation

/// Keeps the Live Activity in step with what mind is doing: starts it, updates it, and ends it.
///
/// iOS starts a Live Activity only for an app that is in front, so the first showing waits for that. Once
/// it is up it is updated from the background too. Every showing is given two minutes to live and is
/// renewed each minute, so that if the app is ever ended behind its back the activity says so, and does
/// not go on claiming that it listens.
@MainActor
final class ActivityKeeper {
    typealias State = MindActivityAttributes.ContentState

    /// The activity that is up, by the name the system gave it.
    private var current: String?
    private var shown: State?
    /// Updates go out one at a time, in the order they were made.
    private var last: Task<Void, Never>?
    private var renewing: Task<Void, Never>?
    /// A line for the record when the system would not start it.
    var note: (String) -> Void = { _ in }

    private static let life: TimeInterval = 120

    /// Whether the person lets this app show Live Activities at all.
    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Ends what an earlier run of the app left behind.
    func clearLeftovers() {
        guard current == nil else { return }
        send { await Self.end(nil) }
    }

    /// Shows this state, or with nil, nothing.
    /// - Parameter inFront: Whether the app is on the screen, which is the only time an activity can start.
    func show(_ state: State?, inFront: Bool) {
        guard let state else {
            end()
            return
        }
        if let current {
            guard state != shown else { return }
            shown = state
            send { await Self.update(current, to: state) }
        } else if inFront, isAllowed {
            do {
                let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(Self.life))
                current = try Activity.request(attributes: MindActivityAttributes(), content: content, pushType: nil).id
                shown = state
                renew()
            } catch {
                note("the Live Activity did not start: " + error.localizedDescription)
            }
        }
    }

    private func end() {
        renewing?.cancel()
        renewing = nil
        shown = nil
        guard let current else { return }
        self.current = nil
        send { await Self.end(current) }
    }

    /// Gives what is showing another two minutes, each minute, for as long as it is showing.
    private func renew() {
        renewing?.cancel()
        renewing = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self, !Task.isCancelled, let current = self.current, let shown = self.shown else { return }
                self.send { await Self.update(current, to: shown) }
            }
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

    private nonisolated static func update(_ id: String, to state: State) async {
        for activity in Activity<MindActivityAttributes>.activities where activity.id == id {
            await activity.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(life)))
        }
    }

    /// Ends the activity of this name, or with nil, every one this app has up.
    private nonisolated static func end(_ id: String?) async {
        for activity in Activity<MindActivityAttributes>.activities where id == nil || activity.id == id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

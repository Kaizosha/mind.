import Foundation

/// What the Live Activity shows for how things stand: the work, the microphone, and a session whose
/// microphone the person turned off. It is worked out here, apart from the Hub, so that it can be checked
/// on its own.
struct ActivityPicture {
    var phase: Agent.Phase
    /// How many steps the work in hand has taken on the phone, and when it began.
    var steps = 0
    var since: Date?
    var listening = false
    var resting = false
    /// Something else has the microphone.
    var waiting = false
    /// The person turned the microphone off and kept the session.
    var muted = false
    /// What to do about a microphone that would not be turned on from the activity.
    var trouble: String?

    /// Nil when there is nothing to show: no work under way, the microphone closed, and no session kept.
    var state: MindActivityAttributes.ContentState? {
        func working(_ phase: MindActivityAttributes.ContentState.Phase, _ line: String = "") -> MindActivityAttributes.ContentState {
            .init(phase: phase, line: line.clipped(to: 80), since: since, steps: steps, hears: listening)
        }
        switch phase {
        case .asking(let approval):
            var state = working(.asking, approval.question)
            state.question = approval.id.uuidString
            state.costs = approval.weight.costs
            return state
        case .paused:
            return working(.paused)
        case .acting(let doing):
            return working(.acting, doing)
        case .thinking:
            return working(.thinking)
        case .idle:
            if listening {
                return .init(phase: waiting ? .waiting : (resting ? .resting : .listening), hears: true)
            }
            guard muted else { return nil }
            return .init(phase: .muted, line: trouble ?? "", hears: false)
        }
    }
}

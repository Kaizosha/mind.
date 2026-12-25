import XCTest

/// Waiting for the screen without losing time over it. XCTest's own waitForExistence takes its first look
/// after a whole second, whether or not the thing is there already, and an expectation looks once a second.
/// The checks wait more than a hundred times on each device, mostly for what is there already. These look at
/// once, and then many times a second.
@MainActor
extension XCUIElement {
    /// Whether it is on the screen within this many seconds.
    func comes(within seconds: TimeInterval = 5) -> Bool {
        holds(within: seconds) { self.exists }
    }

    /// Whether it is off the screen within this many seconds. What is leaving is given the time to leave.
    func goes(within seconds: TimeInterval = 5) -> Bool {
        holds(within: seconds) { !self.exists }
    }
}

/// Whether something is so within this many seconds.
@MainActor
func holds(within seconds: TimeInterval = 5, _ isSo: () -> Bool) -> Bool {
    let end = Date(timeIntervalSinceNow: seconds)
    while !isSo() {
        guard Date() < end else { return false }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
    }
    return true
}

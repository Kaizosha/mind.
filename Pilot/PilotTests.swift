import XCTest

/// Not a test. The one "test" here starts the Pilot and never finishes: while it
/// runs, the runner app holds an XCTest automation session, which is what lets
/// it touch the screen and read other apps.
final class PilotTests: XCTestCase {
    override func record(_ issue: XCTIssue) {
        // A failure inside XCTest, such as opening an app that is not installed, is an answer for the caller. It must not end the run.
        Automation.lastIssue = issue.compactDescription
    }

    func testServe() throws {
        continueAfterFailure = true
        executionTimeAllowance = 60 * 60 * 24 * 365
        stallOnceIfAsked()
        let pilot = try Pilot()
        try pilot.start()
        pilot.handBack()
        pilot.serve()
    }

    /// For trying what happens when Apple's test tools never come to the Pilot. A file named stall-once in
    /// the Pilot's Documents folder, put there from a Mac, makes the next start hang, that once.
    private func stallOnceIfAsked() {
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let flag = folder.appendingPathComponent("stall-once")
        guard FileManager.default.fileExists(atPath: flag.path) else { return }
        try? FileManager.default.removeItem(at: flag)
        Thread.sleep(forTimeInterval: 60)
    }
}

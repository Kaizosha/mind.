import Observation

/// What stands above Home. One sheet at a time: asking for another closes the one that is up first.
@MainActor
@Observable
final class Stage {
    enum Sheet: String, Identifiable {
        /// The conversation.
        case session
        case preferences
        /// What is new in this build, shown once.
        case news
        /// What mind. takes before it can be asked anything, on the way to a conversation.
        case setup

        var id: String { rawValue }
    }

    /// The sheet that is up. Clearing it closes the sheet.
    var sheet: Sheet?
    /// What comes up once the sheet that is up has gone.
    @ObservationIgnored private var next: Sheet?
    /// Called when a sheet has gone and Home is in full view again.
    @ObservationIgnored var uncovered: () -> Void = {}
    /// What the person set out to do when Setup came up. It is done when they go on from Setup.
    @ObservationIgnored private var afterSetup: (@MainActor () -> Void)?

    func show(_ wanted: Sheet) {
        guard sheet != wanted else { return }
        if sheet == nil {
            sheet = wanted
        } else {
            next = wanted
            sheet = nil
        }
    }

    /// A sheet has closed, however it was closed. What was waiting for it comes up.
    func closed() {
        guard let next else {
            uncovered()
            return
        }
        self.next = nil
        sheet = next
    }

    // MARK: Setup

    /// Brings Setup up on the way to something, which is done when the person goes on from it.
    func setUp(then work: @escaping @MainActor () -> Void) {
        afterSetup = work
        show(.setup)
    }

    /// The person has gone on from Setup. What waited for it is done, and Setup gives way to whatever
    /// that brings up, or closes.
    func confirmSetup() {
        let work = afterSetup
        afterSetup = nil
        work?()
        if sheet == .setup {
            sheet = nil
        }
    }

    /// Setup has closed. Closed without going on, what waited for it is dropped.
    func setupClosed() {
        afterSetup = nil
        closed()
    }

    /// Into the conversation with the microphone on: a new one, unless a session or work is under way.
    /// Setup comes first while mind. is not ready to be spoken to, and the first time whatever is ready.
    func speak(_ hub: Hub) {
        let begin: @MainActor () -> Void = { [self] in
            if !hub.isLive {
                hub.startOver()
            }
            show(.session)
            hub.openMicrophone()
        }
        if hub.setsUpFirst(for: .speak) {
            setUp(then: begin)
        } else {
            begin()
        }
    }
}

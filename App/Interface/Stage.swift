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

        var id: String { rawValue }
    }

    /// The sheet that is up. Clearing it closes the sheet.
    var sheet: Sheet?
    /// What comes up once the sheet that is up has gone.
    @ObservationIgnored private var next: Sheet?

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
        guard let next else { return }
        self.next = nil
        sheet = next
    }
}

import Foundation

/// How the kept conversations stand on Home: in what order, and under what headings.
enum Shelving {
    /// Where Home's two choices are saved: the order, and whether it is a list.
    static let orderKey = "home.order"
    static let rowsKey = "home.rows"

    /// Puts Home's choices back to what they are on a new install.
    static func restoreChoices(_ store: UserDefaults = .standard) {
        store.removeObject(forKey: orderKey)
        store.removeObject(forKey: rowsKey)
    }

    /// Where Home's choices are saved in this run. A run whose conversations are not the device's keeps
    /// its choices to itself as well, and begins as a new install does: a trial changes nothing a
    /// person chose.
    @MainActor static func choices(for launch: Launch) -> UserDefaults {
        launch.library == .device ? .standard : trial
    }

    /// Emptied once, when a trial first asks for it.
    @MainActor private static let trial: UserDefaults = {
        let name = "org.kaizosha.mind.trial"
        guard let store = UserDefaults(suiteName: name) else { return .standard }
        store.removePersistentDomain(forName: name)
        return store
    }()

    enum Order: String, CaseIterable, Identifiable, Sendable {
        case newest
        case oldest
        case title

        var id: String { rawValue }

        var name: String {
            switch self {
            case .newest: "Newest First"
            case .oldest: "Oldest First"
            case .title: "Title"
            }
        }
    }

    enum Heading: Hashable, Sendable {
        case pinned
        case today
        case yesterday
        /// The seven days before yesterday.
        case week
        /// A month of this year, by its first day.
        case month(Date)
        /// An earlier year.
        case year(Int)
        /// Everything, when the order is not by date.
        case all
        /// What a search found.
        case found
    }

    struct Section: Identifiable, Equatable, Sendable {
        var heading: Heading
        var talks: [Talk]

        var id: Heading { heading }
    }

    /// The conversations as Home shows them. Pinned ones come first, under a heading of their own. Those
    /// that a search found all stand under one.
    static func sections(of talks: [Talk], order: Order = .newest, found: Bool = false, now: Date = Date(), calendar: Calendar = .current) -> [Section] {
        let kept = talks.filter { !$0.lines.isEmpty }
        if found {
            return kept.isEmpty ? [] : [Section(heading: .found, talks: sorted(kept, by: order))]
        }
        var sections: [Section] = []
        let pinned = sorted(kept.filter(\.pinned), by: order)
        if !pinned.isEmpty {
            sections.append(Section(heading: .pinned, talks: pinned))
        }
        let rest = sorted(kept.filter { !$0.pinned }, by: order)
        guard !rest.isEmpty else { return sections }
        if order == .title {
            sections.append(Section(heading: .all, talks: rest))
            return sections
        }
        // Already in order of time, so each heading's conversations are together and in order too.
        for talk in rest {
            let heading = heading(for: talk.changed, now: now, calendar: calendar)
            if sections.last?.heading == heading {
                sections[sections.count - 1].talks.append(talk)
            } else {
                sections.append(Section(heading: heading, talks: [talk]))
            }
        }
        return sections
    }

    static func sorted(_ talks: [Talk], by order: Order) -> [Talk] {
        switch order {
        case .newest:
            talks.sorted { ($0.changed, $0.id) > ($1.changed, $1.id) }
        case .oldest:
            talks.sorted { ($0.changed, $0.id) < ($1.changed, $1.id) }
        case .title:
            // Each title is made once, and not again at every comparison.
            talks.map { (title: $0.title, talk: $0) }.sorted {
                let way = $0.title.localizedStandardCompare($1.title)
                return way == .orderedSame ? $0.talk.changed > $1.talk.changed : way == .orderedAscending
            }.map(\.talk)
        }
    }

    static func heading(for date: Date, now: Date, calendar: Calendar) -> Heading {
        let today = calendar.startOfDay(for: now)
        if date >= today {
            return .today
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), date >= yesterday {
            return .yesterday
        }
        if let week = calendar.date(byAdding: .day, value: -8, to: today), date >= week {
            return .week
        }
        let year = calendar.component(.year, from: date)
        if year == calendar.component(.year, from: now), let month = calendar.dateInterval(of: .month, for: date)?.start {
            return .month(month)
        }
        return .year(year)
    }

    /// A heading's words.
    static func title(of heading: Heading, calendar: Calendar = .current, locale: Locale = .current) -> String {
        switch heading {
        case .pinned: return "Pinned"
        case .today: return "Today"
        case .yesterday: return "Yesterday"
        case .week: return "Previous 7 Days"
        case .month(let start):
            // In the calendar's own time zone: the first of a month is the last of the month before, a few hours west.
            return start.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide))
        case .year(let year): return String(year)
        case .all: return "Conversations"
        case .found: return "Found"
        }
    }
}

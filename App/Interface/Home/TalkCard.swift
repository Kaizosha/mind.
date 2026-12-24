import InterfaceKit
import SwiftUI

/// One kept conversation on Home: what was asked, and the last thing said in answer.
struct TalkCard: View {
    var talk: Talk
    /// One to a line, with less of each.
    var row = false
    /// Whether it is the conversation in hand with a session or work under way in it.
    var live = false
    var now = Date()
    var calendar = Calendar.current

    static let corner: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                if live {
                    LiveMarks()
                } else {
                    marks
                }
                Spacer(minLength: 8)
                Text(verbatim: Self.stamp(talk.changed, now: now, calendar: calendar))
                    .foregroundStyle(.secondary)
            }
            .font(.system(.caption2, design: .monospaced).weight(.medium))
            .lineLimit(1)
            .frame(minHeight: 14)
            Text(verbatim: Self.heading(of: talk))
                .font(.system(.title3, design: .serif))
                .lineLimit(row ? 2 : 3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !talk.preview.isEmpty {
                Text(verbatim: talk.preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(row ? 2 : 4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: row ? 0 : 104, alignment: .topLeading)
        .contentShape(.rect(cornerRadius: Self.corner))
    }

    /// What stands at the head of the card: a pin, a warning that it ended in trouble, and how much was
    /// done on the phone.
    @ViewBuilder private var marks: some View {
        if talk.pinned {
            Image(systemName: "pin.fill")
        }
        if talk.endedInTrouble {
            Image(systemName: "exclamationmark.triangle")
        }
        if talk.steps > 0 {
            Text(verbatim: talk.steps == 1 ? "1 STEP" : "\(talk.steps) STEPS")
                .foregroundStyle(.secondary)
        }
    }

    /// Its name as given, or what was first asked, set as speech.
    static func heading(of talk: Talk) -> String {
        talk.name.trimmed.isEmpty && talk.asked > 0 ? "“\(talk.title)”" : talk.title
    }

    /// When it was last used, as briefly as the day allows: the time for today and yesterday, the day of
    /// the week for the week before, the day and month earlier in the year, and the month and year before that.
    static func stamp(_ date: Date, now: Date, calendar: Calendar, locale: Locale = .current) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        switch Shelving.heading(for: date, now: now, calendar: calendar) {
        case .today, .yesterday:
            return date.formatted(style.hour().minute())
        case .week:
            return date.formatted(style.weekday(.abbreviated)).uppercased()
        case .year:
            return date.formatted(style.month(.abbreviated).year()).uppercased()
        default:
            return date.formatted(style.day().month(.abbreviated)).uppercased()
        }
    }

    /// What VoiceOver says after the title.
    static func spoken(_ talk: Talk, now: Date = Date(), calendar: Calendar = .current) -> String {
        var parts: [String] = []
        if talk.pinned {
            parts.append("Pinned")
        }
        if !talk.preview.isEmpty {
            parts.append(talk.preview)
        }
        if talk.steps > 0 {
            parts.append(talk.steps == 1 ? "1 step" : "\(talk.steps) steps")
        }
        parts.append(talk.changed.formatted(date: .abbreviated, time: .shortened))
        return parts.joined(separator: ", ")
    }
}

/// The head of the card of the conversation in hand: the dot, alive, and what it is doing. It reads the
/// microphone's level itself, so that only this much of Home is drawn again as the level moves.
private struct LiveMarks: View {
    @Environment(Hub.self) private var hub

    var body: some View {
        let mood = LiveDot.Mood(hub)
        LiveDot(mood: mood, size: 7)
        Text(verbatim: mood.spoken.uppercased())
    }
}

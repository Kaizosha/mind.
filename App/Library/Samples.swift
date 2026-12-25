#if DEBUG
import Foundation

/// Conversations made up for checks and pictures of Home. Nothing here is ever written to the disk.
enum Samples {
    static func talks(now: Date = Date(), calendar: Calendar = .current) -> [Talk] {
        func ago(days: Int = 0, minutes: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: -days, to: now) ?? now
            return day.addingTimeInterval(TimeInterval(-60 * minutes))
        }
        func talk(_ number: Int, _ when: Date, pinned: Bool = false, name: String = "", _ lines: [Talk.Line]) -> Talk {
            // The same names each time, so a check can ask for one.
            let id = UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", number)) ?? UUID()
            return Talk(id: id, name: name, began: when.addingTimeInterval(-90), changed: when, pinned: pinned, model: "Claude Sonnet 5.6", lines: lines)
        }
        return [
            talk(1, ago(minutes: 4), [
                .init(kind: .person, text: "Set a timer for ten minutes"),
                .init(kind: .step, text: "Open Clock"),
                .init(kind: .step, text: "Tap “Timers”"),
                .init(kind: .step, text: "Tap “Start”"),
                .init(kind: .reply, text: "Your ten minute timer is running."),
            ]),
            talk(2, ago(minutes: 50), pinned: true, name: "Morning", [
                .init(kind: .person, text: "What is on my calendar today?"),
                .init(kind: .step, text: "Open Calendar"),
                .init(kind: .reply, text: "Two things: the dentist at eleven, and dinner with Mei at seven."),
                .init(kind: .person, text: "And the weather?"),
                .init(kind: .step, text: "Open Weather"),
                .init(kind: .reply, text: "Clear and cold, four degrees now, with a high of nine."),
            ]),
            talk(3, ago(minutes: 170), [
                .init(kind: .person, text: "Find coffee near me in Maps"),
                .init(kind: .step, text: "Open Maps"),
                .init(kind: .step, text: "Type “coffee” in the search field"),
                .init(kind: .reply, text: "The nearest is Kissa Mori, three minutes on foot and open until six."),
            ]),
            talk(4, ago(days: 1, minutes: 30), [
                .init(kind: .person, text: "Read me the headline in Safari"),
                .init(kind: .step, text: "Open Safari"),
                .init(kind: .reply, text: "The page open in Safari is headed “A Small Bridge Reopens After a Year”."),
                .init(kind: .person, text: "Read me the rest of it"),
                .init(kind: .step, text: "Scroll down"),
                // Long enough to scroll on every device.
                .init(kind: .reply, text: """
                The footbridge over the mill stream is open again, a year after the flood that took its railings and two of its planks.

                The village mended it by itself. A carpenter gave the oak, the school painted the railings, and a retired surveyor checked every bolt twice, once in the rain.

                For most of the year the way to the station went round by the road, which is twenty minutes longer. The baker, who opens at six, says she counted the days.

                On Saturday the oldest person in the village and the youngest one at school walked over it first, from either side, and met in the middle. Nobody had planned who would step aside. They both did, and laughed, and everyone else followed.

                It carries eight people at once. A small sign says so, and beneath it somebody has written: nine, if they are thin.

                The next thing to be mended is the clock on the hall, which has said ten past four since the spring. There is a jar for it in the bakery, beside the rolls.
                """),
            ]),
            talk(5, ago(days: 1, minutes: 400), [
                .init(kind: .person, text: "Delete the note called Shopping"),
                .init(kind: .step, text: "Open Notes"),
                .init(kind: .note, text: "Not allowed: Tap “Delete”."),
                .init(kind: .reply, text: "I left the note where it is."),
            ]),
            talk(6, ago(days: 4), [
                .init(kind: .person, text: "Turn on Do Not Disturb until tomorrow"),
                .init(kind: .step, text: "Open Settings"),
                .init(kind: .problem, text: "The Pilot is not running on this iPhone."),
            ]),
            talk(7, ago(days: 40), [
                .init(kind: .person, text: "How do I say “see you there” in Japanese?"),
                .init(kind: .reply, text: "「そこで会いましょう」, soko de aimashō."),
            ]),
        ]
    }
}
#endif

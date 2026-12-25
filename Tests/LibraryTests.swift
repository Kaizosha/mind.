import Foundation
import Testing
@testable import mind

private func line(_ kind: Talk.Line.Kind, _ text: String) -> Talk.Line {
    Talk.Line(kind: kind, text: text)
}

struct TalkTests {
    @Test func itIsCalledByWhatWasFirstAskedUntilItIsNamed() {
        var talk = Talk(lines: [line(.note, "Started."), line(.person, "Set a timer\nfor ten   minutes"), line(.reply, "Done.")])
        #expect(talk.title == "Set a timer for ten minutes")
        talk.name = "  Tea  "
        #expect(talk.title == "Tea")
        talk.name = "   "
        #expect(talk.title == "Set a timer for ten minutes")
        #expect(Talk().title == "New Conversation")
        let long = Talk(lines: [line(.person, String(repeating: "word ", count: 60))])
        #expect(long.title.count == 80)
        #expect(long.title.hasSuffix("…"))
    }

    @Test func thePreviewIsTheLastAnswerOnOneLine() {
        let talk = Talk(lines: [
            line(.person, "What is on today?"),
            line(.reply, "Two things."),
            line(.person, "And tomorrow?"),
            line(.step, "Open Calendar"),
            line(.reply, "Nothing\nat all."),
            line(.note, "Stopped."),
        ])
        #expect(talk.preview == "Nothing at all.")
        #expect(talk.steps == 1)
        #expect(talk.asked == 2)
        #expect(!talk.endedInTrouble)
        #expect(Talk(lines: [line(.person, "Hello")]).preview == "")
    }

    @Test func troubleIsTheLastThingThatHappened() {
        let failed = Talk(lines: [line(.person, "Open Settings"), line(.problem, "The Pilot is not running."), line(.note, "Stopped.")])
        #expect(failed.endedInTrouble)
        #expect(failed.preview == "The Pilot is not running.")
        let mended = Talk(lines: failed.lines + [line(.person, "Again"), line(.reply, "Done.")])
        #expect(!mended.endedInTrouble)
    }

    @Test func aFileFromAnotherBuildIsStillRead() throws {
        let id = UUID()
        let early = #"{"id":"\#(id.uuidString)","lines":[{"kind":"person","text":"Hello"},{"kind":"thought","text":"From a later build"}]}"#
        let talk = try JSONDecoder().decode(Talk.self, from: Data(early.utf8))
        #expect(talk.id == id)
        #expect(talk.name == "")
        #expect(!talk.pinned)
        #expect(talk.changed == talk.began)
        #expect(talk.lines == [line(.person, "Hello"), line(.note, "From a later build")])
    }

    @Test func itComesBackFromItsFileAsItWent() throws {
        let talk = Talk(name: "Tea", began: Date(timeIntervalSince1970: 1_800_000_000.25), changed: Date(timeIntervalSince1970: 1_800_000_100.5), pinned: true, model: "A Model", lines: [line(.person, "Hello"), line(.reply, "Hello.")])
        let back = try JSONDecoder().decode(Talk.self, from: JSONEncoder().encode(talk))
        #expect(back == talk)
    }

    @Test func itsTextIsWhatWasSaidAndDone() {
        let talk = Talk(began: Date(timeIntervalSince1970: 1_800_000_000), lines: [
            line(.person, "Set a timer"),
            line(.step, "Open Clock"),
            line(.note, "Allowed: Tap “Start”."),
            line(.reply, "It is running."),
            line(.person, "Open Settings"),
            line(.problem, "The Pilot is not running."),
        ])
        let text = talk.text()
        let lines = text.components(separatedBy: "\n")
        #expect(lines[0] == "Set a timer")
        #expect(lines[2] == "")
        #expect(lines[3...].joined(separator: "\n") == """
        You: Set a timer
            → Open Clock
            (Allowed: Tap “Start”.)
        mind.: It is running.

        You: Open Settings
        mind. could not: The Pilot is not running.

        """)
    }

    @Test func aFileNameHasNothingAFileSystemMinds() {
        #expect(Talk(lines: [line(.person, "What is 2/3 of a cup: in ml?")]).fileName == "What is 2 3 of a cup in ml.txt")
        #expect(Talk(lines: [line(.person, "???")]).fileName == "Conversation.txt")
        #expect(Talk(name: "Tea-time").fileName == "Tea-time.txt")
    }
}

struct ShelvingTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Noon on the 24th of December 2026.
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 12)) ?? Date()
    }

    private func talk(_ words: String, daysAgo: Double, pinned: Bool = false, name: String = "") -> Talk {
        let when = now.addingTimeInterval(-daysAgo * 86_400)
        return Talk(name: name, began: when, changed: when, pinned: pinned, lines: [line(.person, words), line(.reply, "Done.")])
    }

    private func headings(_ sections: [Shelving.Section]) -> [String] {
        sections.map { Shelving.title(of: $0.heading, calendar: calendar, locale: Locale(identifier: "en_US")) }
    }

    @Test func eachStandsUnderTheDayItWasLastUsed() {
        let talks = [
            talk("this morning", daysAgo: 0.2),
            talk("last night", daysAgo: 0.7),
            talk("two days ago", daysAgo: 2),
            talk("eight days ago", daysAgo: 8),
            talk("in November", daysAgo: 30),
            talk("last year", daysAgo: 400),
            talk("just now", daysAgo: 0.01),
        ]
        let sections = Shelving.sections(of: talks.shuffled(), now: now, calendar: calendar)
        #expect(headings(sections) == ["Today", "Yesterday", "Previous 7 Days", "November", "2025"])
        #expect(sections[0].talks.map(\.title) == ["just now", "this morning"])
        #expect(sections[2].talks.map(\.title) == ["two days ago", "eight days ago"])
    }

    @Test func pinnedOnesComeFirstUnderAHeadingOfTheirOwn() {
        let talks = [talk("new", daysAgo: 0.1), talk("old and pinned", daysAgo: 90, pinned: true), talk("pinned", daysAgo: 3, pinned: true)]
        let sections = Shelving.sections(of: talks, now: now, calendar: calendar)
        #expect(headings(sections) == ["Pinned", "Today"])
        #expect(sections[0].talks.map(\.title) == ["pinned", "old and pinned"])
    }

    @Test func oldestFirstTurnsItAllRound() {
        let talks = [talk("new", daysAgo: 0.1), talk("older", daysAgo: 1), talk("oldest", daysAgo: 400)]
        let sections = Shelving.sections(of: talks, order: .oldest, now: now, calendar: calendar)
        #expect(headings(sections) == ["2025", "Yesterday", "Today"])
    }

    @Test func byTitleThereIsOneHeading() {
        let talks = [talk("pear", daysAgo: 1), talk("Apple 10", daysAgo: 2), talk("apple 9", daysAgo: 3), talk("zebra", daysAgo: 400, pinned: true)]
        let sections = Shelving.sections(of: talks, order: .title, now: now, calendar: calendar)
        #expect(headings(sections) == ["Pinned", "Conversations"])
        #expect(sections[1].talks.map(\.title) == ["apple 9", "Apple 10", "pear"])
    }

    @Test func whatASearchFoundStandsUnderOneHeading() {
        let talks = [talk("more coffee", daysAgo: 40, pinned: true), talk("coffee near me", daysAgo: 0.1)]
        let found = Shelving.sections(of: talks, found: true, now: now, calendar: calendar)
        #expect(found.map(\.heading) == [.found])
        #expect(found[0].talks.map(\.title) == ["coffee near me", "more coffee"])
        #expect(Shelving.sections(of: [], found: true, now: now, calendar: calendar).isEmpty)
    }

    @Test func aConversationWithNothingInItIsNotShown() {
        let sections = Shelving.sections(of: [Talk(began: now), talk("something", daysAgo: 0.1)], now: now, calendar: calendar)
        #expect(sections.flatMap(\.talks).map(\.title) == ["something"])
        #expect(Shelving.sections(of: [Talk(began: now)], now: now, calendar: calendar).isEmpty)
    }
}

@MainActor
struct LibraryTests {
    /// A folder of its own for one test, taken away afterwards.
    private func withFolder(_ work: (URL) async throws -> Void) async rethrows {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mind-library-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await work(folder)
    }

    private func talk(_ words: String) -> Talk {
        Talk(lines: [line(.person, words), line(.reply, "Done.")])
    }

    @Test func whatIsKeptIsReadBackAfterwards() async {
        await withFolder { folder in
            let first = Library(folder: folder)
            await first.open().value
            #expect(first.isOpen)
            #expect(first.talks.isEmpty)
            let one = talk("one")
            var two = talk("two")
            first.keep(one)
            first.keep(two)
            two.lines.append(line(.person, "and more"))
            first.keep(two)
            await first.settled()

            let second = Library(folder: folder)
            #expect(!second.isOpen)
            await second.open().value
            #expect(Set(second.talks.map(\.id)) == [one.id, two.id])
            #expect(second[two.id] == two)
            #expect(await second.size() > 0)
        }
    }

    @Test func namingPinningAndRemovingReachTheDisk() async {
        await withFolder { folder in
            let library = Library(folder: folder)
            await library.open().value
            let kept = talk("keep me"), gone = talk("drop me")
            library.keep(kept)
            library.keep(gone)
            library.rename(kept.id, to: "  A Name  ")
            library.pin(kept.id, true)
            library.remove([gone.id])
            await library.settled()

            let again = Library(folder: folder)
            await again.open().value
            #expect(again.talks.map(\.id) == [kept.id])
            #expect(again[kept.id]?.name == "A Name")
            #expect(again[kept.id]?.pinned == true)
            // Naming and pinning are not the conversation going on.
            #expect(again[kept.id]?.changed == kept.changed)

            again.removeAll()
            await again.settled()
            let empty = Library(folder: folder)
            await empty.open().value
            #expect(empty.talks.isEmpty)
            #expect(await empty.size() == 0)
        }
    }

    @Test func whatIsKeptWhileItReadsIsTheNewer() async {
        await withFolder { folder in
            let before = Library(folder: folder)
            await before.open().value
            var mine = talk("as it was")
            before.keep(mine)
            before.keep(talk("another"))
            await before.settled()

            let library = Library(folder: folder)
            let opening = library.open()
            mine.lines.append(line(.person, "and now"))
            library.keep(mine)
            await opening.value
            #expect(library.talks.count == 2)
            #expect(library[mine.id] == mine)
        }
    }

    @Test func whatIsDeletedWhileItReadsStaysDeleted() async {
        await withFolder { folder in
            let before = Library(folder: folder)
            await before.open().value
            before.keep(talk("gone"))
            await before.settled()

            let library = Library(folder: folder)
            let opening = library.open()
            library.removeAll()
            await opening.value
            #expect(library.isOpen)
            #expect(library.talks.isEmpty)
        }
    }

    @Test func aSearchTakesEveryWordAndMindsNeitherCaseNorAccents() {
        var morning = Talk(name: "Morning", lines: [
            line(.person, "Find a café near me"),
            line(.step, "Open Maps"),
            line(.reply, "Kissa Mori is three minutes away."),
        ])
        let library = Library(folder: nil, holding: [morning, talk("tea")])
        func finds(_ words: String) -> [String] { library.matching(words).map(\.title) }
        #expect(finds("cafe") == ["Morning"])
        #expect(finds("KISSA cafe") == ["Morning"])
        #expect(finds("morning") == ["Morning"])
        #expect(finds("   ") == ["Morning", "tea"])
        #expect(finds("cafe tea").isEmpty)
        // What was done on the phone is not what was said.
        #expect(finds("maps").isEmpty)

        // What is said after a search is found by the next one.
        morning.lines.append(line(.person, "Is it open on Sundays?"))
        library.keep(morning)
        #expect(finds("sundays") == ["Morning"])
    }

    @Test func aFileThatCannotBeReadIsPassedOver() async throws {
        try await withFolder { folder in
            let library = Library(folder: folder)
            await library.open().value
            let good = talk("good")
            library.keep(good)
            await library.settled()
            try Data("not a conversation".utf8).write(to: folder.appendingPathComponent(UUID().uuidString + ".json"))
            try Data("{}".utf8).write(to: folder.appendingPathComponent("notes.txt"))

            let again = Library(folder: folder)
            await again.open().value
            #expect(again.talks.map(\.id) == [good.id])
        }
    }

    @Test func withNoFolderNothingIsWritten() async {
        let library = Library(folder: nil, holding: [talk("made up")])
        #expect(library.isOpen)
        var told = 0
        library.changed = { _ in told += 1 }
        library.keep(talk("another"))
        library.keep(library.talks[0])
        await library.settled()
        #expect(library.talks.count == 2)
        // Keeping what is already kept is no change.
        #expect(told == 1)
        #expect(await library.size() == 0)
    }
}

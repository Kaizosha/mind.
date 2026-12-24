import Foundation
import InterfaceKit
import Testing
import UIKit
@testable import mind

/// How the cards on Home are laid out.
struct ColumnsTests {
    @Test func aNarrowPageHasTwoColumnsAndAWideOneMore() {
        #expect(Columns.count(for: 280, single: false) == 1)
        #expect(Columns.count(for: 370, single: false) == 2)
        #expect(Columns.count(for: 700, single: false) == 3)
        #expect(Columns.count(for: 1000, single: false) == 4)
        #expect(Columns.count(for: 2400, single: false) == 4)
        #expect(Columns.count(for: 1000, single: true) == 1)
        #expect(Columns.column(for: 370, spacing: 12, single: false) == 179)
        #expect(Columns.column(for: 370, spacing: 12, single: true) == 370)
    }

    @Test func eachCardGoesToTheShortestColumn() {
        let frames = Columns.arrange([100, 200, 50, 50, 50], width: 370, spacing: 12, single: false)
        #expect(frames.map(\.minX) == [0, 191, 0, 0, 191])
        #expect(frames.map(\.minY) == [0, 0, 112, 174, 212])
        #expect(frames.allSatisfy { $0.width == 179 })
        #expect(frames.map(\.height) == [100, 200, 50, 50, 50])
    }

    @Test func columnsThatAreLevelToTheEyeAreFilledFromTheFirst() {
        // The second is a little shorter than the first. The third still begins the next line at the leading side.
        let frames = Columns.arrange([149, 145, 214], width: 370, spacing: 12, single: false)
        #expect(frames.map(\.minX) == [0, 191, 0])
        #expect(frames[2].minY == 161)
    }

    @Test func aListIsOneColumnAsWideAsThePage() {
        let frames = Columns.arrange([80, 60, 90], width: 370, spacing: 12, single: true)
        #expect(frames.map(\.minX) == [0, 0, 0])
        #expect(frames.map(\.minY) == [0, 92, 164])
        #expect(frames.allSatisfy { $0.width == 370 })
        #expect(Columns.arrange([], width: 370, spacing: 12, single: false).isEmpty)
    }
}

/// What a card says of its conversation.
struct TalkCardTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// The stamp with the spaces a clock is written with made plain.
    private func stamp(_ date: Date, now: Date) -> String {
        TalkCard.stamp(date, now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @Test func theStampIsAsShortAsTheDayAllows() {
        // A Thursday.
        let now = date(2026, 12, 24, 12)
        #expect(stamp(date(2026, 12, 24, 9, 5), now: now) == "9:05 AM")
        #expect(stamp(date(2026, 12, 23, 18, 30), now: now) == "6:30 PM")
        #expect(stamp(date(2026, 12, 20, 8), now: now) == "SUN")
        #expect(stamp(date(2026, 12, 3, 8), now: now) == "DEC 3")
        #expect(stamp(date(2026, 3, 9, 8), now: now) == "MAR 9")
        #expect(stamp(date(2025, 11, 2, 8), now: now) == "NOV 2025")
    }

    @Test func whatWasAskedIsSetAsSpeechAndAGivenNameIsNot() {
        let asked = Talk(lines: [Talk.Line(kind: .person, text: "Set a timer")])
        #expect(TalkCard.heading(of: asked) == "“Set a timer”")
        var named = asked
        named.name = "Tea"
        #expect(TalkCard.heading(of: named) == "Tea")
        #expect(TalkCard.heading(of: Talk()) == "New Conversation")
    }

    @Test func voiceOverIsToldWhatTheCardShows() {
        let talk = Talk(pinned: true, lines: [
            Talk.Line(kind: .person, text: "Set a timer"),
            Talk.Line(kind: .step, text: "Open Clock"),
            Talk.Line(kind: .step, text: "Tap Start"),
            Talk.Line(kind: .reply, text: "It is running."),
        ])
        let spoken = TalkCard.spoken(talk)
        #expect(spoken.hasPrefix("Pinned, It is running., 2 steps, "))
        var plain = talk
        plain.pinned = false
        plain.lines.remove(at: 2)
        #expect(TalkCard.spoken(plain).hasPrefix("It is running., 1 step, "))
    }
}

/// What the app remembers of its own beginnings.
@MainActor
struct StartupTests {
    private func store() -> UserDefaults {
        let name = "mind.tests.startup." + UUID().uuidString
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }

    @Test func startIsShownUntilItIsPassed() {
        let store = store()
        let launch = Launch(environment: [:])
        #expect(Startup.showsStart(launch, store: store))
        // Nothing is news to whoever has not been here before.
        #expect(!Startup.owesNews(launch, version: "1.0", store: store))
        Startup.passStart(launch, version: "1.0", store: store)
        #expect(!Startup.showsStart(launch, store: store))
        #expect(!Startup.owesNews(launch, version: "1.0", store: store))
    }

    @Test func whatIsNewIsOwedOnceAfterAnUpdate() {
        let store = store()
        let launch = Launch(environment: [:])
        Startup.passStart(launch, version: "1.0", store: store)
        #expect(Startup.owesNews(launch, version: "1.1", store: store))
        Startup.sawNews(version: "1.1", store: store)
        #expect(!Startup.owesNews(launch, version: "1.1", store: store))
        #expect(!Startup.showsStart(launch, store: store))
    }

    @Test func aRunToldWhatToShowRemembersNothing() {
        let store = store()
        let shown = Launch(environment: ["MIND_START": "1"])
        let passed = Launch(environment: ["MIND_START": "0"])
        #expect(Startup.showsStart(shown, store: store))
        #expect(!Startup.showsStart(passed, store: store))
        Startup.passStart(shown, version: "1.0", store: store)
        #expect(Startup.showsStart(Launch(environment: [:]), store: store))
        #expect(!Startup.owesNews(passed, version: "2.0", store: store))
    }

    @Test func theHooksForHomeAreRead() {
        #expect(Launch(environment: [:]).library == .device)
        #expect(Launch(environment: ["MIND_LIBRARY": "none"]).library == .none)
        #expect(Launch(environment: ["MIND_LIBRARY": "sample"]).library == .sample)
        #expect(Launch(environment: ["MIND_LIBRARY": "elsewhere"]).library == .device)
        #expect(Launch(environment: [:]).start == nil)
        #expect(Launch(environment: ["MIND_START": "yes"]).start == nil)
        #expect(!Launch(environment: [:]).news)
        #expect(Launch(environment: ["MIND_NEWS": "1"]).news)
    }

    @Test func homesChoicesAreRestored() {
        let store = store()
        store.set("title", forKey: Shelving.orderKey)
        store.set(true, forKey: Shelving.rowsKey)
        Shelving.restoreChoices(store)
        #expect(store.object(forKey: Shelving.orderKey) == nil)
        #expect(store.object(forKey: Shelving.rowsKey) == nil)
    }

    @Test func aTrialKeepsHomesChoicesToItself() {
        #expect(Shelving.choices(for: Launch(environment: [:])) === UserDefaults.standard)
        let trial = Shelving.choices(for: Launch(environment: ["MIND_LIBRARY": "sample"]))
        #expect(trial !== UserDefaults.standard)
        #expect(Shelving.choices(for: Launch(environment: ["MIND_LIBRARY": "none"])) === trial)
    }

    /// The quick actions are named in Info.plist, and each has to be one the app answers.
    @Test func everyQuickActionOnTheIconIsOneTheAppKnows() {
        let items = Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems") as? [[String: Any]] ?? []
        let types = items.compactMap { $0["UIApplicationShortcutItemType"] as? String }
        #expect(types.count == 2)
        for type in types {
            #expect(MindInterface.QuickAction(rawValue: type) != nil, "\(type)")
        }
        #expect(items.allSatisfy { ($0["UIApplicationShortcutItemTitle"] as? String)?.isEmpty == false })
    }
}

/// The sheets that ask about a kept conversation.
@MainActor
struct TalkSheetsTests {
    @Test func renamingBeginsFromWhatItIsCalledAndAnEmptyNameGoesBack() {
        let talk = Talk(lines: [Talk.Line(kind: .person, text: "Set a timer")])
        let library = Library(folder: nil, holding: [talk])
        let sheet = TalkSheets.rename(talk, in: library, prefix: "home")
        #expect(sheet.initialName == "Set a timer")
        #expect(sheet.allowsEmpty)
        #expect(sheet.fieldIdentifier == "home.rename.field")
        #expect(sheet.saveIdentifier == "home.rename.save")
        sheet.save("  Tea  ")
        #expect(library[talk.id]?.name == "Tea")
        #expect(library[talk.id]?.title == "Tea")
        sheet.save("")
        #expect(library[talk.id]?.title == "Set a timer")
        // Renaming is not using it: it keeps its place on Home.
        #expect(library[talk.id]?.changed == talk.changed)
    }

    @Test func deletingAsksInTheNameOfTheConversation() {
        var done = false
        let talk = Talk(name: "Tea", lines: [Talk.Line(kind: .person, text: "Set a timer")])
        let sheet = TalkSheets.delete(talk, prefix: "session") { done = true }
        #expect(sheet.identifier == "session.delete.confirm")
        #expect(sheet.role == .destructive)
        sheet.perform()
        #expect(done)
    }
}

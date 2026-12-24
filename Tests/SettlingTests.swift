import Foundation
import Testing
@testable import mind

/// Screens here are made up: 32 cells by 64 of one grey, with parts of them painted over.
struct SettlingTests {
    static let width = 32
    static let cells = 32 * 64
    /// A tap, where no page is waited on to arrive: most of what is tried here is the watching itself.
    static let tap = Settling.Pace(floor: 0.1, patience: 0.6, quiet: 0.35, arrival: 0)

    static func plain(_ shade: UInt8 = 200) -> [UInt8] {
        [UInt8](repeating: shade, count: cells)
    }

    static func painting(_ screen: [UInt8], rows: Range<Int>, columns: Range<Int> = 0..<32, _ shade: UInt8) -> [UInt8] {
        var next = screen
        for row in rows {
            for column in columns {
                next[row * width + column] = shade
            }
        }
        return next
    }

    static func mask(rows: Range<Int>, columns: Range<Int> = 0..<32) -> [Bool] {
        painting(plain(0), rows: rows, columns: columns, 1).map { $0 == 1 }
    }

    /// Shows the watch a picture every twentieth of a second until it gives a verdict, or the time is up.
    static func watching(_ watch: inout Settling, until end: Double = 3, _ picture: (_ time: Double, _ frame: Int) -> [UInt8]) -> (at: Double, verdict: Settling.Verdict) {
        var frame = 0
        while true {
            let time = 0.02 + Double(frame) * 0.05
            let verdict = watch.see(picture(time, frame), at: time)
            if verdict != .wait || time >= end {
                return (time, verdict)
            }
            frame += 1
        }
    }

    /// A page that slides up over the old one and is all there after arrives seconds.
    static func page(at time: Double, arrives: Double = 0.4) -> [UInt8] {
        let rows = min(Int(time / arrives * 64), 64)
        return painting(plain(), rows: 0..<rows, 60)
    }

    /// A page that takes a whole second to arrive, with less of it moving in every picture.
    static func easing(at time: Double) -> [UInt8] {
        let share = min(time, 1)
        return painting(plain(), rows: 0..<Int((2 * share - share * share) * 64), 60)
    }

    /// A video in the top twenty rows: every cell of it changes with every picture.
    static func video(on screen: [UInt8], frame: Int) -> [UInt8] {
        painting(screen, rows: 0..<20, frame.isMultiple(of: 2) ? 40 : 160)
    }

    @Test func aScreenThatNeverChangesIsGivenUpOnWhenPatienceRunsOut() {
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { _, _ in Self.plain() }
        #expect(end.verdict == .unchanged)
        #expect(end.at >= 0.6 && end.at < 0.66)
        #expect(!watch.began && !watch.large)
    }

    @Test func aNewPageIsStillSoonAfterItStops() {
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { time, _ in Self.page(at: time) }
        #expect(end.verdict == .still)
        #expect(watch.large)
        // All there at 0.4 s, and held still for an eighth of a second after.
        #expect(end.at >= 0.52 && end.at < 0.6)
    }

    @Test func aSpinnerOnANewPageIsGivenUpOnOnceThePageIsBehindIt() {
        // A spinner: six cells that never rest.
        let spinner = Self.mask(rows: 30..<32, columns: 14..<17)
        func spinning(_ screen: [UInt8], _ frame: Int) -> [UInt8] {
            Self.painting(screen, rows: 30..<32, columns: 14..<17, frame.isMultiple(of: 2) ? 0 : 255)
        }
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { time, frame in spinning(Self.page(at: time), frame) }
        // Not while the page's arrival is among what was seen lately: its tail has to be waited out.
        #expect(end.verdict == .moving)
        #expect(end.at >= 1.2 && end.at < 1.35)
        #expect(watch.ambientAfter([]) == spinner)

        // Known for what it is, it keeps nobody waiting the next time.
        var next = Settling(after: spinning(Self.plain(60), 1), pace: Self.tap, ignoring: spinner)
        let again = Self.watching(&next) { time, frame in spinning(Self.painting(Self.plain(60), rows: 0..<min(Int(time / 0.4 * 64), 64), 200), frame) }
        #expect(again.verdict == .still)
        #expect(again.at >= 0.52 && again.at < 0.6)
        #expect(next.ambientAfter(spinner) == spinner)
    }

    @Test func aPageThatSlidInIsGivenTimeToArrive() {
        // It has stopped moving at 0.4 s. What was there before it is taken away some tenths later, with
        // nothing to see of that, so the page is not called still until three quarters of a second after
        // it began to come.
        var watch = Settling(after: Self.plain(), pace: Settling.Pace(floor: 0.1, patience: 0.6, quiet: 0.35))
        let end = Self.watching(&watch) { time, _ in Self.page(at: time) }
        #expect(end.verdict == .still)
        // It first counted as a large change in the picture at 0.07 s.
        #expect(end.at >= 0.82 && end.at < 0.9)
        #expect(abs((watch.due ?? 0) - 0.82) < 0.0001)

        // A page that is simply there, as one on the web is, left nothing behind it.
        var instant = Settling(after: Self.plain(), pace: Settling.Pace(floor: 0.1, patience: 0.6, quiet: 0.35))
        let there = Self.watching(&instant) { time, _ in time < 0.1 ? Self.plain() : Self.plain(60) }
        #expect(there.verdict == .still)
        #expect(there.at >= 0.22 && there.at < 0.3)

        // One still moving when its time is up is waited for as ever.
        var slow = Settling(after: Self.plain(), pace: Settling.Pace(floor: 0.1, patience: 0.6, quiet: 0.35))
        let late = Self.watching(&slow) { time, _ in Self.easing(at: time) }
        #expect(late.verdict == .still)
        #expect(late.at >= 1.0 && late.at < 1.25)
    }

    @Test func aPageIsNotStillWhileAnythingOnItFades() {
        // The page is all there at 0.4 s. A bar of the page before goes on fading out at its foot until
        // 0.8 s, a shade or two with every picture: in the list of what is on the screen until it is gone.
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { time, _ in
            let fading = max(min(Int((time - 0.4) / 0.05), 8), 0)
            return Self.painting(Self.page(at: time), rows: 58..<62, columns: 2..<30, UInt8(60 + fading * 4))
        }
        #expect(end.verdict == .still)
        // Not before the last of it has gone, at 0.82 s.
        #expect(end.at >= 0.82 && end.at < 0.95)
    }

    @Test func aFadeOverTheWholeScreenIsNotStillness() {
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { time, _ in
            // The page is there at 0.2 s, and then goes two shades lighter with every picture until 0.7 s:
            // too little between two pictures for any one cell to count as changed.
            let steps = max(min(Int((time - 0.2) / 0.05), 10), 0)
            return Self.page(at: time, arrives: 0.2).map { $0 &+ UInt8(steps * 2) }
        }
        #expect(end.verdict == .still)
        #expect(end.at >= 0.82 && end.at < 0.95)
    }

    @Test func aSmallChangeIsGivenLongerToBecomeALargeOne() {
        // A switch flips: four cells, a twentieth of a second after the tap.
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { time, _ in
            time < 0.05 ? Self.plain() : Self.painting(Self.plain(), rows: 10..<12, columns: 28..<30, 90)
        }
        #expect(end.verdict == .still)
        #expect(!watch.large)
        #expect(end.at >= 0.42 && end.at < 0.5)

        // A row lights up, and a quarter of a second later its page slides in.
        var second = Settling(after: Self.plain(), pace: Self.tap)
        let later = Self.watching(&second) { time, _ in
            time < 0.3 ? Self.painting(Self.plain(), rows: 10..<13, 170) : Self.page(at: time - 0.3)
        }
        #expect(later.verdict == .still)
        #expect(second.large)
        #expect(later.at >= 0.82 && later.at < 0.9)
    }

    @Test func aVideoIsGivenUpOnAsMovingAndLearned() {
        let before = Self.video(on: Self.plain(), frame: 1)
        var watch = Settling(after: before, pace: Self.tap)
        let end = Self.watching(&watch) { _, frame in Self.video(on: Self.plain(), frame: frame) }
        #expect(end.verdict == .moving)
        #expect(end.at >= 0.8 && end.at < 0.9)
        #expect(watch.ambientAfter([]) == Self.mask(rows: 0..<20))
    }

    @Test func whatIsKnownToMoveIsLeftOut() {
        let video = Self.mask(rows: 0..<20)
        let before = Self.video(on: Self.plain(), frame: 1)

        // Nothing but the video moves: the tap did nothing.
        var idle = Settling(after: before, pace: Self.tap, ignoring: video)
        let nothing = Self.watching(&idle) { _, frame in Self.video(on: Self.plain(), frame: frame) }
        #expect(nothing.verdict == .unchanged)
        #expect(nothing.at < 0.66)
        // It went on moving, so it is still known to.
        #expect(idle.ambientAfter(video) == video)

        // A switch below the video flips.
        var small = Settling(after: before, pace: Self.tap, ignoring: video)
        let flipped = Self.watching(&small) { time, frame in
            let screen = time < 0.05 ? Self.plain() : Self.painting(Self.plain(), rows: 40..<42, columns: 28..<30, 90)
            return Self.video(on: screen, frame: frame)
        }
        #expect(flipped.verdict == .still)
        #expect(flipped.at < 0.5)

        // A sheet comes up over the lower half.
        var sheet = Settling(after: before, pace: Self.tap, ignoring: video)
        let raised = Self.watching(&sheet) { time, frame in
            let rows = min(Int(time / 0.3 * 32), 32)
            return Self.video(on: Self.painting(Self.plain(), rows: (64 - rows)..<64, 60), frame: frame)
        }
        #expect(raised.verdict == .still)
        #expect(sheet.large)
        #expect(raised.at >= 0.42 && raised.at < 0.5)
        #expect(sheet.ambientAfter(video) == video)
    }

    @Test func whatStoppedMovingIsForgotten() {
        let video = Self.mask(rows: 0..<20)
        // The video has been paused, and the tap does nothing.
        var paused = Settling(after: Self.plain(), pace: Self.tap, ignoring: video)
        _ = Self.watching(&paused) { _, _ in Self.plain() }
        #expect(paused.ambientAfter(video).isEmpty)

        // A new page with no video on it.
        var gone = Settling(after: Self.video(on: Self.plain(), frame: 1), pace: Self.tap, ignoring: video)
        let end = Self.watching(&gone) { time, _ in Self.page(at: time) }
        #expect(end.verdict == .still)
        #expect(gone.ambientAfter(video).isEmpty)

        // Too short a look to tell leaves what is known as it was.
        var short = Settling(after: Self.plain(), pace: Settling.Pace(floor: 0, patience: 0.1, quiet: 0.12), ignoring: video)
        _ = Self.watching(&short) { _, _ in Self.plain() }
        #expect(short.ambientAfter(video) == video)
    }

    @Test func aScreenThatMovesAllOverIsWatchedWhole() {
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { _, frame in Self.plain(frame.isMultiple(of: 2) ? 40 : 160) }
        #expect(end.verdict == .moving)
        #expect(watch.ambientAfter([]).isEmpty)
    }

    @Test func aPageThatIsSlowingDownIsWaitedFor() {
        // Longer than a video is watched for, but it is plainly on its way to stopping.
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        let end = Self.watching(&watch) { time, _ in Self.easing(at: time) }
        #expect(end.verdict == .still)
        #expect(end.at >= 1.0 && end.at < 1.25)
    }

    @Test func whatWasFlungIsNotGivenUpOn() {
        var pace = Settling.Pace(floor: 0.15, patience: 0.4, quiet: 0.12)
        pace.restless = .infinity
        // A list that scrolls at an even speed for a second and a half.
        func scrolled(_ frame: Int) -> [UInt8] {
            (0..<Self.cells).map { ($0 / Self.width + min(frame, 30)).isMultiple(of: 2) ? 60 : 200 }
        }
        var watch = Settling(after: scrolled(0), pace: pace)
        let end = Self.watching(&watch) { _, frame in scrolled(frame) }
        #expect(end.verdict == .still)
        #expect(end.at >= 1.6 && end.at < 1.75)

        // When the time allowed runs out first, it is taken for what it is: moving.
        var cut = Settling(after: scrolled(0), pace: pace)
        let short = Self.watching(&cut, until: 1.2) { _, frame in scrolled(frame) }
        #expect(short.verdict == .wait)
        cut.giveUp()
        #expect(cut.lingering.filter { $0 }.count == Self.cells)
    }

    @Test func saysWhenTheNextPictureIsWorthTaking() {
        var watch = Settling(after: Self.plain(), pace: Self.tap)
        #expect(watch.see(Self.plain(), at: 0.02) == .wait)
        // Nothing yet: the next moment that matters is when patience runs out.
        #expect(watch.due == 0.6)
        #expect(watch.see(Self.page(at: 0.4), at: 0.1) == .wait)
        // A new page, last seen moving at 0.1 s: due an eighth of a second later.
        #expect(abs((watch.due ?? 0) - 0.22) < 0.0001)
        #expect(watch.see(Self.page(at: 0.4), at: 0.21) == .wait)
        #expect(watch.see(Self.page(at: 0.4), at: 0.23) == .still)
    }

    @Test func fillsInARectangleThatIsMostlyMoving() {
        var holed = Self.mask(rows: 4..<14, columns: 2..<30)
        for index in stride(from: 4 * Self.width + 2, to: 14 * Self.width, by: 3) {
            holed[index] = false
        }
        #expect(Settling.filled(holed) == Self.mask(rows: 4..<14, columns: 2..<30))

        // Two small things far apart are not one large one.
        var apart = Self.mask(rows: 2..<4, columns: 2..<4)
        apart[60 * Self.width + 30] = true
        #expect(Settling.filled(apart) == apart)
    }

    @Test func comparesPicturesLeavingOutWhatMoves() {
        let first = Self.plain()
        let second = Self.painting(Self.plain(), rows: 0..<20, 60)
        #expect(Settling.cells(between: first, and: second) == 20 * Self.width)
        #expect(Settling.difference(first, second) == 20.0 / 64.0)
        #expect(!Settling.same(first, second))
        let video = Self.mask(rows: 0..<20)
        #expect(Settling.cells(between: first, and: second, ignoring: video) == 0)
        #expect(Settling.same(first, second, ignoring: video))
        // Pictures of different sizes cannot be compared, and so are not the same.
        #expect(!Settling.same(first, []))
        #expect(Settling.difference(first, []) == 1)
    }
}

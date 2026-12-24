import Foundation

/// Watches a screen that was just acted on, one small picture at a time, and says when it has answered.
///
/// It is handed grey pictures of the screen, 32 cells by 64, and the time each was taken. It has no clock
/// and no camera of its own, so what it decides can be tried without a phone.
///
/// Stillness is exact: every cell, for an eighth of a second. A page that looks arrived is not finished
/// while a bar of the page before is still fading out over it, and until then that bar is still in the
/// list of what is on the screen. Trying it showed as much: called still any sooner, one list in three
/// had something of the page before in it.
///
/// What moves without end is another matter. A video, a spinner or a map that drifts would keep a screen
/// from ever being still, so motion that goes on as strongly as ever is given up on as moving, and the
/// cells it is in are left out of the next watch.
struct Settling {
    /// How long to give the screen after an action, in seconds.
    struct Pace: Equatable, Sendable {
        /// The least time to wait, however still the screen is.
        var floor: Double
        /// How long to wait for a first change before deciding that nothing will happen.
        var patience: Double
        /// How long the screen must hold still after only a small change. A row lights up a moment before
        /// its page opens, so a small change is given longer than a large one to turn into something more.
        var quiet: Double
        /// How long motion is watched before it can be taken for something that will not stop. Without end
        /// after a swipe: what was flung goes on a long while, and does stop.
        var restless = Settling.restlessness
        /// How long after a page began to slide in it is taken to have arrived. Nothing after a swipe,
        /// which moves a page about and brings no new one.
        var arrival = Settling.arrival
    }

    enum Verdict: Equatable, Sendable {
        /// Not known yet: look again.
        case wait
        /// Nothing happened, and it has been given long enough to.
        case unchanged
        /// It changed, and has come to rest.
        case still
        /// It changed, and what still moves on it is not going to stop.
        case moving
    }

    /// One picture, as the account of a wait keeps it.
    struct Sample: Equatable, Sendable {
        /// Seconds since the wait began.
        var at: Double
        /// Cells that differ from the picture before this one.
        var stirred: Int
        /// Cells that differ from the screen as it was before the action.
        var changed: Int
        /// How far the cells that did not change wandered from the picture before, averaged over the
        /// screen, out of 255. A slow fade shows here and nowhere else.
        var drift: Double
        /// How far all cells are from where they were in the picture before, on average: how much is moving.
        var motion: Double
    }

    /// The pictures are this many cells across.
    static let width = 32

    /// A cell has changed when it is lighter or darker by more than this, out of 255.
    static let shade = 10

    /// How far cells may wander on average, out of 255, with the screen still counted as the same. A slow
    /// fade over the whole of it moves every cell by less than a shade between two pictures.
    static let wander = 0.5

    /// How long the screen must hold still to count as settled.
    static let stillness = 0.12

    /// The share of the screen that has to differ for a change to count as a large one, such as a new page.
    static let largeChange = 0.08

    /// Less of the screen than this, changing while its list is read, is a scroll bar fading or a cursor
    /// blinking, and no reason to read the screen again.
    static let trifle = 0.015

    /// How long motion is watched before it can be taken for something that will not stop, and the stretch
    /// over which it has to have gone on as strongly as ever. A page takes less than this to arrive.
    static let restlessness = 0.8

    /// A cell that stirred this lately counts as still moving when a screen is given up on as moving.
    static let lately = 0.3

    /// How long after a page began to slide in it has arrived. iOS goes on with a page for some tenths of
    /// a second after it has stopped moving, and only then takes away what was there before: until it
    /// does, a bar of the page that left is still in the list of what is on the screen. Measured on
    /// iOS 27 over pages opened and closed in Settings, the list was final 0.72 to 0.80 s after the change
    /// first counted as a large one, with the pixels still since 0.3 to 0.5 s. The list is then read
    /// twice, which covers the tenth of a second after this.
    static let arrival = 0.75

    /// A change that went on for this long after it first counted as a large one slid in. One that was
    /// simply there, as a page on the web is, has nothing of the page before left to take away.
    static let slide = 0.2

    /// Whether anything has changed since the action.
    private(set) var began: Bool
    /// Whether as much has changed as a new page changes.
    private(set) var large: Bool
    private(set) var samples: [Sample] = []

    private let mark: [UInt8]
    private let pace: Pace
    /// Cells known to move by themselves. They are watched, and not counted.
    private let ambient: [Bool]
    private var previous: [UInt8]?
    // Stillness is measured from one picture, not from each to the next: a slow fade changes too little
    // between two pictures to notice, and plenty over the whole of the wait.
    private var anchor: [UInt8]?
    private var stillSince = 0.0
    /// When the motion now being watched began. Nil while the screen is still.
    private var restlessSince: Double?
    /// When the change first counted as a large one. Nil until it does, and when the screen was moving
    /// before the watch began.
    private var largeSince: Double?
    /// When each cell last stirred. Less than nothing for one that never has.
    private var stirredAt: [Double] = []
    private var verdict = Verdict.wait
    private var decidedAt = 0.0

    /// An empty mark means the screen is already known to be moving.
    init(after mark: [UInt8], pace: Pace, ignoring ambient: [Bool] = []) {
        self.mark = mark
        self.pace = pace
        self.ambient = ambient
        began = mark.isEmpty
        large = mark.isEmpty
    }

    /// When the next picture is worth taking, if nothing moves before then: the moment the screen will have
    /// been still for long enough, or will have been given up on. Nil when no such moment is in sight.
    var due: Double? {
        if !began {
            return pace.patience
        }
        return max(stillSince + (large ? Self.stillness : max(pace.quiet, Self.stillness)), pace.floor, arrives ?? 0)
    }

    /// When a page that slid in will have arrived. Nil when none did.
    private var arrives: Double? {
        guard let largeSince, stillSince - largeSince >= Self.slide else { return nil }
        return largeSince + pace.arrival
    }

    mutating func see(_ picture: [UInt8], at time: Double) -> Verdict {
        let count = picture.count
        if stirredAt.count != count {
            stirredAt = [Double](repeating: -1, count: count)
        }
        let masked = ambient.count == count
        var stirred = 0
        var total = 0
        var wandered = 0
        var watched = 0
        if let previous, previous.count == count {
            for index in 0..<count {
                let distance = abs(Int(picture[index]) - Int(previous[index]))
                if distance > Self.shade {
                    stirredAt[index] = time
                }
                if masked, ambient[index] {
                    continue
                }
                watched += 1
                total += distance
                if distance > Self.shade {
                    stirred += 1
                } else {
                    wandered += distance
                }
            }
        }
        let drift = watched > 0 ? Double(wandered) / Double(watched) : 0
        let changed = mark.isEmpty ? 0 : Self.cells(between: mark, and: picture, ignoring: ambient)
        samples.append(Sample(at: time, stirred: stirred, changed: changed, drift: drift, motion: watched > 0 ? Double(total) / Double(watched) : 0))

        if !large {
            began = began || changed > 0 || !Self.same(mark, picture, ignoring: ambient)
            large = Double(changed) / Double(max(count, 1)) >= Self.largeChange
            if large {
                largeSince = time
            }
        }
        var moved = true
        if let held = anchor, Self.same(held, picture, ignoring: ambient) {
            moved = false
        } else {
            anchor = picture
        }
        previous = picture
        if moved {
            stillSince = time
            restlessSince = restlessSince ?? time
        } else if time - stillSince >= Self.stillness {
            restlessSince = nil
        }

        verdict = .wait
        decidedAt = time
        let needed = large ? Self.stillness : max(pace.quiet, Self.stillness)
        if began, time - stillSince >= needed, time >= pace.floor, time >= arrives ?? 0 {
            verdict = .still
        } else if !began, time >= pace.patience {
            verdict = .unchanged
        } else if began, time >= pace.floor, let since = restlessSince, time - since >= pace.restless, isSteady(at: time) {
            verdict = .moving
        }
        return verdict
    }

    /// Called when the time allowed has run out with no verdict. A screen that changed and is moving yet
    /// is then one that moves, whatever it might have done with longer.
    mutating func giveUp() {
        if verdict == .wait, began, restlessSince != nil {
            verdict = .moving
        }
    }

    /// The cells that were still stirring when the verdict was given: on a screen given up on as moving,
    /// what moved lately; on one that came to rest, what is left out of the watch and went on moving while
    /// the rest held still.
    var lingering: [Bool] {
        let since = verdict == .still ? stillSince : decidedAt - Self.lately
        return stirredAt.map { $0 > since }
    }

    /// Which cells stirred at all while this watched, from its second picture on.
    var stirring: [Bool] {
        stirredAt.map { $0 >= 0 }
    }

    /// How long this has watched.
    var length: Double {
        samples.last?.at ?? 0
    }

    /// Whether what moves is moving as much as it has all along: over the last fifth of a second, against
    /// the whole stretch. A video does. A page does not: it arrives in a burst, and what follows the burst
    /// is its tail, which has to be waited out.
    private func isSteady(at time: Double) -> Bool {
        var recent = (sum: 0.0, count: 0)
        var whole = (sum: 0.0, count: 0)
        for sample in samples.reversed() {
            let age = time - sample.at
            if age >= pace.restless {
                break
            }
            whole.sum += sample.motion
            whole.count += 1
            if age < 0.2 {
                recent.sum += sample.motion
                recent.count += 1
            }
        }
        guard recent.count > 0, whole.count > recent.count, whole.sum > 0 else { return false }
        return recent.sum / Double(recent.count) >= 0.6 * whole.sum / Double(whole.count)
    }

    /// One cell is about a centimetre of screen, so a switch that flips or a row that highlights counts as a change.
    static func same(_ first: [UInt8], _ second: [UInt8], ignoring ambient: [Bool] = []) -> Bool {
        guard !first.isEmpty, first.count == second.count else { return false }
        let masked = ambient.count == first.count
        var total = 0
        var watched = 0
        for index in first.indices where !(masked && ambient[index]) {
            let distance = abs(Int(first[index]) - Int(second[index]))
            if distance > shade {
                return false
            }
            total += distance
            watched += 1
        }
        return watched == 0 || Double(total) / Double(watched) < wander
    }

    /// How many cells differ by more than a shade or two. Pictures that cannot be compared differ in all.
    static func cells(between first: [UInt8], and second: [UInt8], ignoring ambient: [Bool] = []) -> Int {
        guard !first.isEmpty, first.count == second.count else { return max(first.count, second.count) }
        let masked = ambient.count == first.count
        var cells = 0
        for index in first.indices where abs(Int(first[index]) - Int(second[index])) > shade && !(masked && ambient[index]) {
            cells += 1
        }
        return cells
    }

    /// The share of the cells that differ by more than a shade or two.
    static func difference(_ first: [UInt8], _ second: [UInt8], ignoring ambient: [Bool] = []) -> Double {
        guard !first.isEmpty, first.count == second.count else { return 1 }
        return Double(cells(between: first, and: second, ignoring: ambient)) / Double(first.count)
    }

    /// What is known to move by itself after a watch, given what was known before it.
    ///
    /// A screen given up on as moving teaches which part of it moves. What was known before is believed
    /// for as long as some of it goes on moving: on a new page, while the page held still; otherwise at any
    /// time in a watch long enough to have seen it. It is kept or dropped whole, since not every cell of a
    /// video moves at every moment.
    func ambientAfter(_ before: [Bool]) -> [Bool] {
        let count = stirredAt.count
        guard count > 0 else { return before }
        var next = [Bool](repeating: false, count: count)
        var marked = 0
        if before.count == count {
            let telling = large || length >= 0.6
            let seen = large ? lingering : stirring
            var known = 0
            var alive = 0
            for index in 0..<count where before[index] {
                known += 1
                if seen[index] {
                    alive += 1
                }
            }
            if known > 0, !telling || Double(alive) / Double(known) >= 0.1 {
                next = before
                marked = known
            }
        }
        if verdict == .moving {
            for (index, moves) in Self.filled(lingering).enumerated() where moves && !next[index] {
                next[index] = true
                marked += 1
            }
        }
        // With most of the screen moving there is nothing left to watch, so it is watched whole.
        return marked == 0 || Double(marked) / Double(count) > 0.6 ? [] : next
    }

    /// The cells with the rectangle around them filled in, when most of that rectangle is theirs: a video
    /// is a rectangle, and at any moment parts of it are not moving.
    static func filled(_ cells: [Bool]) -> [Bool] {
        guard !cells.isEmpty, cells.count % width == 0 else { return cells }
        var rows = (first: Int.max, last: -1)
        var columns = (first: Int.max, last: -1)
        var marked = 0
        for (index, on) in cells.enumerated() where on {
            marked += 1
            rows = (min(rows.first, index / width), max(rows.last, index / width))
            columns = (min(columns.first, index % width), max(columns.last, index % width))
        }
        guard marked > 0 else { return cells }
        let box = (rows.last - rows.first + 1) * (columns.last - columns.first + 1)
        guard Double(marked) / Double(box) >= 0.4 else { return cells }
        var whole = cells
        for row in rows.first...rows.last {
            for column in columns.first...columns.last {
                whole[row * width + column] = true
            }
        }
        return whole
    }
}

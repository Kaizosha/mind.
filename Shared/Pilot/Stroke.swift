import Foundation

/// The way a finger takes across the screen: where it is, and when.
///
/// The test daemon plays a way one stretch at a time, in sixtieths of a second. A stretch a little longer
/// than one of those is played in two, and one a little shorter in none, so a way made of many short
/// stretches runs at a speed of the daemon's choosing: measured, the same curve took 0.45 s where 0.28 was
/// asked for, and 0.15 s where 0.36 was. So a way has few stretches, each a whole number of sixtieths long
/// and three at the least.
enum Stroke {
    struct Step: Equatable {
        var x: Double
        var y: Double
        var time: Double
    }

    /// A finger that goes straight across and lets go at speed: what it dragged is flung on.
    static func flinging(from: (x: Double, y: Double), to: (x: Double, y: Double), seconds: Double) -> [Step] {
        [Step(x: from.x, y: from.y, time: 0), Step(x: to.x, y: to.y, time: seconds)]
    }

    /// A finger that puts down what it drags, so that it stays where it was put.
    ///
    /// It starts gently, because what is dragged follows only once the finger has gone a little way, and
    /// from where the finger is by then: after a fast start a list was found as much as two fifths of
    /// the way short. Then it goes fast, slower and slow, and is still creeping over the last point of
    /// the way when it lifts. A finger that stops dead is heard from no more, so the system goes by the
    /// speed it last had: one that rested for a third of a second before lifting still flung a page four
    /// fifths as far as one that never rested.
    ///
    /// seconds is how long it takes to get there and rest how long it creeps, each made long enough for
    /// its stretches.
    static func placing(from: (x: Double, y: Double), to: (x: Double, y: Double), seconds: Double, rest: Double) -> [Step] {
        let length = hypot(to.x - from.x, to.y - from.y)
        guard length > 4 else {
            // Too short to shape. It rests where it ends.
            return [Step(x: from.x, y: from.y, time: 0), Step(x: to.x, y: to.y, time: seconds), Step(x: to.x, y: to.y, time: seconds + rest)]
        }
        func along(_ distance: Double, at time: Double) -> Step {
            Step(x: from.x + (to.x - from.x) * distance / length, y: from.y + (to.y - from.y) * distance / length, time: time)
        }
        func sixtieths(_ time: Double) -> Double {
            Double(max(Int((time * 60).rounded()), shortest))
        }
        let lead = min(18, length / 4)
        let way = length - lead - 1
        let left = max(seconds - Double(shortest) / 60, 0)
        let gently = Double(shortest)
        let fast = gently + sixtieths(left * 0.4)
        let slower = fast + sixtieths(left * 0.3)
        let slow = slower + sixtieths(left * 0.3)
        let lifts = slow + sixtieths(rest)
        return [
            Step(x: from.x, y: from.y, time: 0),
            along(lead, at: gently / 60),
            along(lead + way * 0.78, at: fast / 60),
            along(lead + way * 0.96, at: slower / 60),
            along(length - 1, at: slow / 60),
            Step(x: to.x, y: to.y, time: lifts / 60),
        ]
    }

    /// The fewest sixtieths of a second a stretch may last.
    static let shortest = 3
}

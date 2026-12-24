import Foundation

/// Where each part of the mark is at each moment of the opening.
///
/// The dot is a bubble. It swells out of nothing, past its size, and settles. The ring leaves it, the beads
/// spread from the ring, and then the mark beats twice: the dot first and each ring a moment after it, as a
/// ripple goes outward. To leave, it is zoomed into. The dot grows until the whole screen is inside it, and
/// clears as it grows, so what was behind it is what is there.
enum OpeningMotion {
    /// How a part is drawn: how large beside its size at rest, how solid, and how far turned, in radians.
    struct Pose: Equatable {
        var scale: Double
        var opacity: Double
        var turn = 0.0
    }

    /// How long the mark plays before it leaves.
    static let duration = 1.5
    /// How long the dot takes to swell and settle.
    static let swelling = 0.5
    /// When the ring leaves the dot and how long it takes to reach its place, and the same for the beads.
    static let ringLeaves = 0.16
    static let ringTravels = 0.46
    static let beadsLeave = 0.3
    static let beadsTravel = 0.5
    /// When the first beat is felt, and the second, lighter one.
    static let contact = 0.9
    static let echo = 1.12
    /// How long one beat takes, out and back.
    static let beat = 0.22
    /// How long after the dot the ring beats, and the beads after the ring.
    static let ripple = 0.05
    /// How far the beads turn as they spread, counted in the gaps between them.
    static let gapsTurned = 1.5

    static func dot(at time: Double) -> Pose {
        Pose(scale: swell(time / swelling) * (1 + beats(at: time, first: 0.22, second: 0.12)), opacity: 1)
    }

    /// The ring begins on the dot's edge.
    static func ring(at time: Double) -> Pose {
        let out = eased((time - ringLeaves) / ringTravels)
        let start = Emblem.dot / Emblem.ring
        return Pose(
            scale: (start + (1 - start) * out) * (1 + beats(at: time - ripple, first: 0.11, second: 0.06)),
            opacity: clamped((time - ringLeaves) / 0.12)
        )
    }

    /// The beads begin where the ring will rest, and turn a little as they spread.
    static func beads(at time: Double) -> Pose {
        let out = eased((time - beadsLeave) / beadsTravel)
        let start = Emblem.ring / Emblem.orbit
        return Pose(
            scale: (start + (1 - start) * out) * (1 + beats(at: time - 2 * ripple, first: 0.07, second: 0.04)),
            opacity: clamped((time - beadsLeave) / 0.12),
            turn: -(1 - out) * gapsTurned * 2 * .pi / Double(Emblem.beads)
        )
    }

    // MARK: Leaving

    /// How long the mark takes to leave.
    static let leaving = 0.5
    /// With motion reduced nothing moves: the mark stands this long, and then the screen fades for this long.
    static let standing = 0.4
    static let fading = 0.25

    /// How many times its size the whole mark is drawn, a fraction of the way through leaving, for a dot of
    /// this radius to end as wide as cover. It grows by the same share in each moment, as a thing does that
    /// is being moved toward, and gathers pace.
    static func zoom(at fraction: Double, dot radius: Double, cover: Double) -> Double {
        guard radius > 0, cover > radius else { return 1 }
        return pow(cover / radius, pow(clamped(fraction), 1.5))
    }

    /// The dot clears as it grows. It is a window well before it is the screen.
    static func dotOpacity(leaving fraction: Double) -> Double {
        1 - smooth(fraction / 0.4)
    }

    /// The rings go out ahead of the dot and fade on the way.
    static func ringsOpacity(leaving fraction: Double) -> Double {
        1 - smooth((fraction - 0.05) / 0.5)
    }

    // MARK: Drawing it

    /// The moments a move of this length is worked out at: a hundred and twenty a second, the first and the
    /// last among them.
    static func moments(over length: Double) -> [Double] {
        let count = max(Int((length * 120).rounded()), 1)
        return (0...count).map { length * Double($0) / Double(count) }
    }

    // MARK: Curves

    /// How far past its size the dot swells: about a sixth.
    private static let overshoot = 2.2

    /// From nothing, quickly past full size, and back to it.
    private static func swell(_ through: Double) -> Double {
        let left = clamped(through) - 1
        return 1 + (overshoot + 1) * left * left * left + overshoot * left * left
    }

    /// How much larger a part is drawn for its two beats.
    private static func beats(at time: Double, first: Double, second: Double) -> Double {
        first * pulse((time - contact) / beat) + second * pulse((time - echo) / beat)
    }

    /// Out and back, once: nothing at either end.
    private static func pulse(_ through: Double) -> Double {
        guard through > 0, through < 1 else { return 0 }
        let height = sin(.pi * through)
        return height * height
    }

    /// Quick to leave and slow to arrive.
    private static func eased(_ through: Double) -> Double {
        let left = 1 - clamped(through)
        return 1 - left * left * left
    }

    private static func smooth(_ through: Double) -> Double {
        let value = clamped(through)
        return value * value * (3 - 2 * value)
    }

    private static func clamped(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}

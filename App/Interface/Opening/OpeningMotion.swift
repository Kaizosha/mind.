import CoreGraphics

/// How long each part of the opening takes, and which way the grains of the dot go.
enum OpeningMotion {
    /// How long the dot stands whole once the app is up. The launch screen has shown it until then.
    static let standing = 0.5
    /// From the moment the first grains leave until the last are gone.
    static let dissolving = 1.0
    /// How long one group of grains is on its way. The groups leave in turn over what is left of the time.
    static let travelling = 0.6
    /// How long the screen's own color takes to clear, and show the app's first screen.
    static let clearing = 0.45
    /// With motion reduced nothing moves. All of it fades, for this long.
    static let fading = 0.3

    /// How many groups the grains leave in, and how wide a grain is, in points.
    static let groups = 24
    static let grain = 1.0

    /// When a group leaves, counted from the first.
    static func leaves(_ group: Int) -> Double {
        (dissolving - travelling) * Double(group) / Double(groups - 1)
    }

    /// Where a group ends: out from the middle of a dot side wide, a little to a side of its own, and turned a
    /// little. Each group's side is a golden angle from the one before it, so between them they go every way.
    static func end(_ group: Int, side: Double) -> CGAffineTransform {
        let angle = Double(group) * .pi * (3 - 5.0.squareRoot())
        return CGAffineTransform(translationX: cos(angle) * side * 0.1, y: sin(angle) * side * 0.1)
            .rotated(by: group.isMultiple(of: 2) ? 0.16 : -0.16)
            .scaledBy(x: 1.55, y: 1.55)
    }
}

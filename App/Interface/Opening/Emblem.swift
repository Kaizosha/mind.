import CoreGraphics
import Foundation

/// The mark on the app's icon: the full stop of mind., a ring around it, and a ring of beads around that.
///
/// The measures are the icon's own, on its canvas of 1024 points (Resources/AppIcon.icon), so that what opens
/// the app is what was touched to open it. Change one and change the other.
enum Emblem {
    /// The radius of the dot.
    static let dot = 112.0
    /// The middle line of the ring, and how thick the ring is.
    static let ring = 214.0
    static let stroke = 40.0
    /// The circle the beads sit on, the radius of each, and how many there are.
    static let orbit = 330.0
    static let bead = 20.0
    static let beads = 20
    /// From the middle of the mark to its edge.
    static let reach = orbit + bead

    /// How long one point of the icon's canvas is when the whole mark is side wide.
    private static func unit(_ side: Double) -> Double { side / (2 * reach) }

    /// The dot's radius when the whole mark is side wide.
    static func dotRadius(side: Double) -> Double { dot * unit(side) }

    /// The middles of the beads in a square side wide: the first at the top, the rest clockwise from it.
    static func beadCentres(side: Double) -> [CGPoint] {
        let unit = unit(side), middle = side / 2
        return (0..<beads).map { index in
            let angle = Double(index) / Double(beads) * 2 * .pi - .pi / 2
            return CGPoint(x: middle + orbit * unit * cos(angle), y: middle + orbit * unit * sin(angle))
        }
    }

    /// Each part is drawn about the middle of a square side wide.
    static func dotPath(side: Double) -> CGPath {
        circle(dot * unit(side), about: CGPoint(x: side / 2, y: side / 2))
    }

    /// The ring, for the even-odd rule: what is inside its inner edge stays empty.
    static func ringPath(side: Double) -> CGPath {
        let path = CGMutablePath(), middle = CGPoint(x: side / 2, y: side / 2)
        path.addPath(circle((ring + stroke / 2) * unit(side), about: middle))
        path.addPath(circle((ring - stroke / 2) * unit(side), about: middle))
        return path
    }

    static func beadsPath(side: Double) -> CGPath {
        let path = CGMutablePath()
        for centre in beadCentres(side: side) {
            path.addPath(circle(bead * unit(side), about: centre))
        }
        return path
    }

    static func circle(_ radius: Double, about middle: CGPoint) -> CGPath {
        CGPath(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2), transform: nil)
    }
}

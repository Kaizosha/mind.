import CoreGraphics
import Foundation
import Testing
@testable import mind

struct OpeningTests {
    static let parts: [@Sendable (Double) -> OpeningMotion.Pose] = [OpeningMotion.dot(at:), OpeningMotion.ring(at:), OpeningMotion.beads(at:)]

    /// The largest a part is drawn between two moments, and when.
    static func peak(_ part: (Double) -> OpeningMotion.Pose, from start: Double, to end: Double) -> (time: Double, scale: Double) {
        stride(from: start, through: end, by: 0.001).map { (time: $0, scale: part($0).scale) }.max { $0.scale < $1.scale } ?? (0, 0)
    }

    // MARK: The mark

    @Test func thePartsOfTheMarkKeepClearOfEachOther() {
        // The dot, then the ring, then the beads, with room between.
        #expect(Emblem.dot < Emblem.ring - Emblem.stroke / 2)
        #expect(Emblem.ring + Emblem.stroke / 2 < Emblem.orbit - Emblem.bead)
        // Neighboring beads do not touch: the gap between two is wider than a bead.
        let centres = Emblem.beadCentres(side: 2 * Emblem.reach)
        #expect(centres.count == Emblem.beads)
        let gap = hypot(centres[1].x - centres[0].x, centres[1].y - centres[0].y) - 2 * Emblem.bead
        #expect(gap > 2 * Emblem.bead)
        // The first is at the top, and they go round clockwise.
        #expect(abs(centres[0].x - Emblem.reach) < 0.001 && abs(centres[0].y - Emblem.bead) < 0.001)
        #expect(centres[1].x > centres[0].x && centres[1].y > centres[0].y)
    }

    @Test func theMarkIsDrawnToTheSizeAsked() {
        let side = 188.0
        let whole = Emblem.beadsPath(side: side).boundingBoxOfPath
        #expect(abs(whole.minX) < 0.001 && abs(whole.minY) < 0.001)
        #expect(abs(whole.width - side) < 0.001 && abs(whole.height - side) < 0.001)
        // Everything is about the middle of the square.
        for path in [Emblem.dotPath(side: side), Emblem.ringPath(side: side)] {
            let box = path.boundingBoxOfPath
            #expect(abs(box.midX - side / 2) < 0.001 && abs(box.midY - side / 2) < 0.001)
        }
        #expect(abs(Emblem.dotPath(side: side).boundingBoxOfPath.width - 2 * Emblem.dotRadius(side: side)) < 0.001)
        // The ring's hole is inside it, and the dot inside the hole.
        let ring = Emblem.ringPath(side: side)
        #expect(ring.contains(CGPoint(x: side / 2 + Emblem.ring * side / (2 * Emblem.reach), y: side / 2), using: .evenOdd))
        #expect(!ring.contains(CGPoint(x: side / 2, y: side / 2), using: .evenOdd))
    }

    // MARK: Playing

    @Test func theDotSwellsOutOfNothingPastItsSizeAndSettles() {
        #expect(OpeningMotion.dot(at: 0).scale == 0)
        let scales = (0...50).map { OpeningMotion.dot(at: Double($0) / 100).scale }
        let most = scales.max() ?? 0
        #expect(most > 1.1 && most < 1.25)
        // Up, and then back down to its size.
        let top = scales.firstIndex(of: most) ?? 0
        #expect(zip(scales[...top], scales[...top].dropFirst()).allSatisfy { $1 >= $0 })
        #expect(zip(scales[top...], scales[top...].dropFirst()).allSatisfy { $1 <= $0 })
        #expect(abs(OpeningMotion.dot(at: OpeningMotion.swelling).scale - 1) < 1e-9)
        // There it stays until the first beat.
        #expect(OpeningMotion.dot(at: 0.7).scale == 1)
        #expect(OpeningMotion.dot(at: OpeningMotion.contact).scale == 1)
    }

    @Test func theRingsLeaveInTurn() {
        // Nothing of the ring until it leaves, and then it starts on the dot's edge.
        #expect(OpeningMotion.ring(at: 0.1).opacity == 0)
        #expect(abs(OpeningMotion.ring(at: OpeningMotion.ringLeaves).scale * Emblem.ring - Emblem.dot) < 1e-9)
        // The beads start later, where the ring will rest, turned a gap and a half back.
        #expect(OpeningMotion.beadsLeave > OpeningMotion.ringLeaves)
        #expect(OpeningMotion.beads(at: 0.25).opacity == 0)
        let first = OpeningMotion.beads(at: OpeningMotion.beadsLeave)
        #expect(abs(first.scale * Emblem.orbit - Emblem.ring) < 1e-9)
        #expect(abs(first.turn + 1.5 * 2 * .pi / Double(Emblem.beads)) < 1e-9)
        // Each only ever goes outward on its way, and is solid well before it arrives.
        for part in Self.parts.dropFirst() {
            let scales = (0...85).map { part(Double($0) / 100).scale }
            #expect(zip(scales, scales.dropFirst()).allSatisfy { $1 >= $0 })
        }
        #expect(OpeningMotion.ring(at: 0.3).opacity == 1)
        #expect(OpeningMotion.beads(at: 0.45).opacity == 1)
        // Both are in place before the first beat reaches them.
        for part in Self.parts {
            let pose = part(OpeningMotion.contact)
            #expect(abs(pose.scale - 1) < 1e-9 && pose.opacity == 1 && pose.turn == 0)
        }
    }

    @Test func itBeatsTwiceAndEachBeatGoesOutwardAsARipple() {
        var firsts: [Double] = []
        for (index, part) in Self.parts.enumerated() {
            let delay = Double(index) * OpeningMotion.ripple
            let first = Self.peak(part, from: OpeningMotion.contact + delay, to: OpeningMotion.contact + delay + OpeningMotion.beat)
            let second = Self.peak(part, from: OpeningMotion.echo + delay, to: OpeningMotion.echo + delay + OpeningMotion.beat)
            // Out and back, largest in the middle of the beat, and the second beat lighter than the first.
            #expect(abs(first.time - (OpeningMotion.contact + delay + OpeningMotion.beat / 2)) < 0.002)
            #expect(abs(second.time - (OpeningMotion.echo + delay + OpeningMotion.beat / 2)) < 0.002)
            #expect(first.scale > second.scale && second.scale > 1.02)
            firsts.append(first.scale)
        }
        // The dot most of all, and each ring less than what is inside it.
        #expect(abs(firsts[0] - 1.22) < 0.001)
        #expect(firsts == firsts.sorted(by: >))
        // The first beat is over as the second begins: in and out, in and out.
        #expect(abs(OpeningMotion.contact + OpeningMotion.beat - OpeningMotion.echo) < 1e-9)
    }

    @Test func itIsAtRestWhenItHasPlayed() {
        for part in Self.parts {
            let pose = part(OpeningMotion.duration)
            #expect(abs(pose.scale - 1) < 1e-9 && pose.opacity == 1 && pose.turn == 0)
        }
        // The last beat is over a little before, so the mark is seen still before it leaves.
        #expect(OpeningMotion.echo + 2 * OpeningMotion.ripple + OpeningMotion.beat < OpeningMotion.duration)
    }

    // MARK: Leaving

    @Test func leavingZoomsIntoTheDotUntilTheScreenIsInsideIt() {
        let radius = Emblem.dotRadius(side: 188), cover = 502.0
        #expect(OpeningMotion.zoom(at: 0, dot: radius, cover: cover) == 1)
        #expect(abs(OpeningMotion.zoom(at: 1, dot: radius, cover: cover) * radius - cover) < 1e-6)
        let zooms = OpeningMotion.moments(over: OpeningMotion.leaving).map {
            OpeningMotion.zoom(at: $0 / OpeningMotion.leaving, dot: radius, cover: cover)
        }
        // It only grows, and faster as it goes.
        #expect(zip(zooms, zooms.dropFirst()).allSatisfy { $1 > $0 })
        let steps = zip(zooms, zooms.dropFirst()).map { $1 - $0 }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $1 >= $0 })
        // The dot is clear while it is still about twice its size, and the rings are gone before the end.
        #expect(OpeningMotion.dotOpacity(leaving: 0) == 1)
        #expect(OpeningMotion.dotOpacity(leaving: 0.4) == 0)
        #expect(OpeningMotion.zoom(at: 0.4, dot: radius, cover: cover) < 2.5)
        #expect(OpeningMotion.ringsOpacity(leaving: 0.05) == 1)
        #expect(OpeningMotion.ringsOpacity(leaving: 0.55) == 0)
        let fading = stride(from: 0.0, through: 1.0, by: 0.05).map { OpeningMotion.dotOpacity(leaving: $0) }
        #expect(zip(fading, fading.dropFirst()).allSatisfy { $1 <= $0 })
        // A window with no room for a mark leaves nothing to zoom into.
        #expect(OpeningMotion.zoom(at: 0.5, dot: 0, cover: cover) == 1)
    }

    @Test func aMoveIsWorkedOutFromItsFirstMomentToItsLast() {
        let moments = OpeningMotion.moments(over: OpeningMotion.duration)
        #expect(moments.first == 0 && moments.last == OpeningMotion.duration)
        #expect(moments.count == 181)
        #expect(zip(moments, moments.dropFirst()).allSatisfy { $1 > $0 })
        #expect(OpeningMotion.moments(over: OpeningMotion.leaving).count == 61)
    }
}

import Foundation
import Testing
@testable import mind

struct StrokeTests {
    /// How fast the finger goes over each stretch, in points a second.
    static func speeds(_ way: [Stroke.Step]) -> [Double] {
        zip(way, way.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) / ($1.time - $0.time) }
    }

    @Test func aFlingGoesStraightAcross() {
        let way = Stroke.flinging(from: (200, 700), to: (200, 100), seconds: 0.2)
        #expect(way == [Stroke.Step(x: 200, y: 700, time: 0), Stroke.Step(x: 200, y: 100, time: 0.2)])
    }

    @Test func whatIsPutDownIsBroughtToRest() {
        let way = Stroke.placing(from: (200, 700), to: (200, 100), seconds: 0.22, rest: 0.06)
        #expect(way.first == Stroke.Step(x: 200, y: 700, time: 0))
        #expect(way.last?.x == 200 && way.last?.y == 100)
        // It keeps to the line and never turns back.
        #expect(way.allSatisfy { $0.x == 200 })
        #expect(zip(way, way.dropFirst()).allSatisfy { $1.y < $0.y })
        // Gently at first: what is dragged follows from where the finger is once it has gone a little way.
        #expect(700 - way[1].y <= 18)
        // Then ever slower from its fastest, and all but still as it lifts.
        let speeds = Self.speeds(way)
        #expect(speeds[1] == speeds.max())
        #expect(zip(speeds.dropFirst(), speeds.dropFirst(2)).allSatisfy { $1 < $0 / 2 })
        #expect((speeds.last ?? 1000) <= 21)
        #expect(abs(hypot(way[way.count - 2].x - 200, way[way.count - 2].y - 100) - 1) < 0.001)
    }

    @Test func everyStretchIsAWholeNumberOfSixtieths() {
        for (seconds, rest) in [(0.22, 0.06), (0.05, 0.0), (0.3, 0.3), (1.0, 0.5), (0.18, 0.04), (0.37, 0.11)] {
            let way = Stroke.placing(from: (0, 0), to: (300, 40), seconds: seconds, rest: rest)
            #expect(way.count == 6)
            for (first, second) in zip(way, way.dropFirst()) {
                let sixtieths = (second.time - first.time) * 60
                #expect(abs(sixtieths - sixtieths.rounded()) < 0.000_001)
                #expect(sixtieths.rounded() >= Double(Stroke.shortest))
            }
        }
    }

    @Test func itTakesAboutAsLongAsAsked() {
        let way = Stroke.placing(from: (0, 0), to: (0, 400), seconds: 0.6, rest: 0.2)
        #expect(abs((way.last?.time ?? 0) - 0.8) < 0.02)
        // However little time it is given, each stretch has its three sixtieths.
        let quick = Stroke.placing(from: (0, 0), to: (0, 400), seconds: 0.05, rest: 0)
        #expect(abs((quick.last?.time ?? 0) - 0.25) < 0.001)
        // A scroll's drag.
        let scroll = Stroke.placing(from: (0, 600), to: (0, 100), seconds: 0.22, rest: 0.06)
        #expect(abs((scroll.last?.time ?? 0) - 17.0 / 60) < 0.001)
    }

    @Test func aShortDragKeepsItsShape() {
        // A slider moved a little way.
        let nudge = Stroke.placing(from: (100, 300), to: (130, 300), seconds: 0.3, rest: 0.2)
        #expect(nudge.count == 6)
        #expect(zip(nudge, nudge.dropFirst()).allSatisfy { $1.x > $0.x })
        #expect(nudge[1].x - 100 <= 7.5)
        // Too short to shape: it goes there and rests.
        let tiny = Stroke.placing(from: (10, 10), to: (12, 10), seconds: 0.2, rest: 0.1)
        #expect(tiny.count == 3)
        #expect(tiny[1].x == 12 && tiny[2].x == 12)
        #expect(abs(tiny[2].time - 0.3) < 0.000_001)
    }
}

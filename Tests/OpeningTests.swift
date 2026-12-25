import Foundation
import Testing
import UIKit
@testable import mind

struct OpeningTests {
    // MARK: The dot

    /// The icon is drawn from files that are not in the app, so they are read where the project is.
    @Test func theDotThatOpensTheAppIsTheOneOnItsIcon() throws {
        let resources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Resources")
        /// The line a drawing's cracks follow, which is the long one in it.
        func cracks(_ path: String) throws -> Substring {
            let drawing = try String(contentsOf: resources.appending(path: path), encoding: .utf8)
            return try #require(drawing.split(separator: "\"").max { $0.count < $1.count })
        }
        let icon = try cracks("AppIcon.icon/Assets/Cracks.svg")
        #expect(icon.count > 1_000)
        #expect(try cracks("Assets.xcassets/Dot.imageset/Dot.svg") == icon)
        #expect(try cracks("Assets.xcassets/Dot.imageset/Dot-dark.svg") == icon)
    }

    @Test @MainActor func theLaunchScreenShowsThatDot() throws {
        let screen = try #require(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        let name = try #require(screen["UIImageName"] as? String)
        #expect(name == "Dot")
        #expect(UIImage(named: name)?.size == CGSize(width: 120, height: 120))
    }

    // MARK: The grains

    /// A black dot 90 pixels wide with a gray crack down the middle of it.
    private func dot() throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let canvas = try #require(CGContext(
            data: nil, width: 90, height: 90, bitsPerComponent: 8, bytesPerRow: 360, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        canvas.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        canvas.fillEllipse(in: CGRect(x: 0, y: 0, width: 90, height: 90))
        canvas.setFillColor(CGColor(srgbRed: 0.15, green: 0.15, blue: 0.15, alpha: 1))
        canvas.fill(CGRect(x: 44, y: 1, width: 2, height: 88))
        return try #require(canvas.makeImage())
    }

    private func pixels(_ image: CGImage) throws -> [UInt32] {
        let data = try #require(image.dataProvider?.data as Data?)
        return data.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
    }

    @Test func theGrainsTogetherAreTheDotAndNothingElse() throws {
        let dot = try dot(), whole = try pixels(dot)
        let groups = try Dust.groups(of: dot, count: 6, grain: 3).map(pixels)
        #expect(groups.count == 6)
        // Each pixel is in one group as it was, and in no other.
        let once = whole.indices.allSatisfy { index in
            groups.map { $0[index] }.filter { $0 != 0 } == (whole[index] == 0 ? [] : [whole[index]])
        }
        #expect(once)
        // No group is left without grains.
        #expect(groups.allSatisfy { group in group.contains { $0 != 0 } })
    }

    @Test func itComesApartFromItsCracksAndItsRim() throws {
        let grain = 3, columns = 30
        let depth = Dust.depths(try pixels(dot()), width: 90, grain: grain, columns: columns)
        #expect(depth.count == columns * columns)
        // Nothing beside the crack or outside the dot, and most in the middle of either half.
        #expect(depth[15 * columns + 14] == 0 && depth[15 * columns + 15] == 0 && depth[0] == 0)
        #expect(depth[15 * columns + 13] == 1 && depth[15 * columns + 12] == 2)
        let deepest = try #require(depth.indices.max { depth[$0] < depth[$1] })
        #expect(abs(abs(Double(deepest % columns) - 14.5) - 7) <= 2 && depth[deepest] > 5)

        // So the first grains to go are nearer to an edge than the last.
        let groups = try Dust.groups(of: dot(), count: 6, grain: grain).map(pixels)
        func average(_ group: [UInt32]) -> Double {
            let of = group.indices.filter { group[$0] != 0 }.map { depth[$0 / 90 / grain * columns + $0 % 90 / grain] }
            return of.reduce(0, +) / Double(of.count)
        }
        #expect(average(groups[0]) + 2 < average(groups[5]))
    }

    // MARK: Leaving

    @Test func theGroupsLeaveInTurnAndTheLastIsGoneInTime() {
        let leaves = (0..<OpeningMotion.groups).map(OpeningMotion.leaves)
        #expect(leaves.first == 0)
        #expect(zip(leaves, leaves.dropFirst()).allSatisfy { $0 < $1 })
        #expect(abs((leaves.last ?? 0) + OpeningMotion.travelling - OpeningMotion.dissolving) < 1e-9)
        // The first screen is there while the dot is still going.
        #expect(OpeningMotion.clearing < OpeningMotion.dissolving)
    }

    @Test func theGrainsGoOutwardAndEveryWay() {
        let ends = (0..<OpeningMotion.groups).map { OpeningMotion.end($0, side: 120) }
        // Each group's own way is short beside the dot, and between them they lead nowhere.
        #expect(ends.allSatisfy { abs(hypot($0.tx, $0.ty) - 12) < 1e-9 })
        #expect(abs(ends.map(\.tx).reduce(0, +)) < 12 && abs(ends.map(\.ty).reduce(0, +)) < 12)
        // What was at the rim ends well outside it.
        #expect(ends.allSatisfy { hypot($0.a, $0.b) > 1.3 })
    }
}

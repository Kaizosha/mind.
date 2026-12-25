import CoreGraphics

/// A picture taken apart into grains, for the opening to dissolve the dot.
///
/// The picture is shared out between groups of small squares. Every pixel is in exactly one group, so that laid
/// over each other the groups are the picture again, and nothing is seen of them until they move. The grains
/// beside a crack or the rim are in the first groups and those farthest from either in the last, with chance
/// enough in it that no line shows between two groups. When the groups leave in turn, the cracks open first.
enum Dust {
    /// - Parameter grain: How many pixels wide a grain is.
    static func groups(of picture: CGImage, count: Int, grain: Int) -> [CGImage] {
        let width = picture.width, height = picture.height
        guard count > 0, grain > 0 else { return [] }
        var pixels = [UInt32](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { bytes in
            canvas(width, height, bytes.baseAddress)?.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        let columns = (width + grain - 1) / grain
        let depth = depths(pixels, width: width, grain: grain, columns: columns)
        let deepest = max(depth.max() ?? 0, 1)
        let group = depth.map { min(count - 1, Int((0.6 * $0 / deepest + 0.4 * .random(in: 0..<1)) * Double(count))) }

        var parts = [UInt32](repeating: 0, count: pixels.count * count)
        for y in 0..<height {
            for x in 0..<width {
                let pixel = y * width + x
                parts[group[y / grain * columns + x / grain] * pixels.count + pixel] = pixels[pixel]
            }
        }
        return parts.withUnsafeMutableBytes { bytes in
            (0..<count).compactMap { canvas(width, height, bytes.baseAddress?.advanced(by: $0 * pixels.count * 4))?.makeImage() }
        }
    }

    /// How far each grain is from the nearest crack or the rim, counted in grains. A crack is known by its shade:
    /// it is not quite the one that most of the picture has.
    static func depths(_ pixels: [UInt32], width: Int, grain: Int, columns: Int) -> [Double] {
        func shade(_ pixel: UInt32) -> Int { Int(pixel & 0xFF) }
        func isSolid(_ pixel: UInt32) -> Bool { pixel >> 24 == 0xFF }
        var shades = [Int](repeating: 0, count: 256)
        for pixel in pixels where isSolid(pixel) {
            shades[shade(pixel)] += 1
        }
        let most = shades.indices.max { shades[$0] < shades[$1] } ?? 0

        let rows = (pixels.count / width + grain - 1) / grain
        var depth = [Double](repeating: .greatestFiniteMagnitude, count: columns * rows)
        for (index, pixel) in pixels.enumerated() where !isSolid(pixel) || abs(shade(pixel) - most) > 8 {
            depth[index / width / grain * columns + index % width / grain] = 0
        }
        // Each grain is one step deeper than its nearest neighbor: once over the picture from the top, and once
        // from the bottom.
        let steps = [(-1, 0, 1), (0, -1, 1), (-1, -1, 2.0.squareRoot()), (1, -1, 2.0.squareRoot())]
        for way in [1, -1] {
            for index in way > 0 ? Array(depth.indices) : depth.indices.reversed() {
                let x = index % columns, y = index / columns
                for (across, down, step) in steps {
                    let nextX = x + across * way, nextY = y + down * way
                    guard (0..<columns).contains(nextX), (0..<rows).contains(nextY) else { continue }
                    depth[index] = min(depth[index], depth[nextY * columns + nextX] + step)
                }
            }
        }
        return depth
    }

    private static func canvas(_ width: Int, _ height: Int, _ data: UnsafeMutableRawPointer?) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(
            data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
}

import SwiftUI

/// Cards in columns of equal width, each card as tall as its words, and each put in whichever column is
/// shortest so far. A narrow screen has two columns, a wide one more, and the largest type one.
struct Columns: Layout {
    var spacing: CGFloat = 12
    /// One column: for a list, and for type too large to share a line.
    var single = false

    struct Cache {
        var width: CGFloat = -1
        var frames: [CGRect] = []
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = Cache()
    }

    /// How many columns a width holds. A card is never narrower than a short line of its title needs,
    /// and there are never more than four across.
    static func count(for width: CGFloat, single: Bool) -> Int {
        if single || width < 300 {
            return 1
        }
        return min(4, max(2, Int(width / 230)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 360
        let height = frames(subviews, width: width, cache: &cache).map(\.maxY).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let frames = frames(subviews, width: bounds.width, cache: &cache)
        for (view, frame) in zip(subviews, frames) {
            view.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    /// Where each card stands, from the top leading corner.
    func frames(_ subviews: Subviews, width: CGFloat, cache: inout Cache) -> [CGRect] {
        if cache.width == width, cache.frames.count == subviews.count {
            return cache.frames
        }
        let heights = Self.column(for: width, spacing: spacing, single: single)
        cache.width = width
        cache.frames = Self.arrange(subviews.map { $0.sizeThatFits(ProposedViewSize(width: heights, height: nil)).height }, width: width, spacing: spacing, single: single)
        return cache.frames
    }

    /// How wide one column is.
    static func column(for width: CGFloat, spacing: CGFloat, single: Bool) -> CGFloat {
        let columns = CGFloat(count(for: width, single: single))
        return max(1, (width - spacing * (columns - 1)) / columns)
    }

    /// The frames of cards of these heights, in order: each goes to the column that is shortest so far.
    /// Columns that end within the gap between cards of each other are level to the eye, and the first
    /// of them is taken, so that cards read across before they read down.
    static func arrange(_ heights: [CGFloat], width: CGFloat, spacing: CGFloat, single: Bool) -> [CGRect] {
        let columns = count(for: width, single: single)
        let column = column(for: width, spacing: spacing, single: single)
        var bottoms = [CGFloat](repeating: 0, count: columns)
        return heights.map { height in
            let shortest = bottoms.min() ?? 0
            let index = bottoms.firstIndex { $0 <= shortest + spacing } ?? 0
            let frame = CGRect(x: CGFloat(index) * (column + spacing), y: bottoms[index], width: column, height: height)
            bottoms[index] = frame.maxY + spacing
            return frame
        }
    }
}

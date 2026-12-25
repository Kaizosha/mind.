import InterfaceKit
import SwiftUI

/// Asks the person about a step that cannot be taken back. It is laid out as the kit's own question
/// sheets are, with one difference that matters here: both answers are buttons, and closing the sheet any
/// other way is a refusal.
///
/// The two answers are the kit's segmented actions, as an action sheet's are: Don’t Allow where Cancel
/// stands there, and Allow beside it. When the step costs money or something that was kept, Allow is
/// drawn in red, and the Live Activity keeps that rule too.
struct ApprovalSheet: View {
    var approval: Approval
    var decide: (Bool) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Text(approval.question)
                        .font(.system(.title3, design: .serif))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("approval.action")
                    Text("it is not done until you allow it. saying “no” refuses it too.")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, InterfaceLayout.contentInset)
                .padding(.vertical, InterfaceLayout.groupedContentInset)
            }
            .scrollBounceBehavior(.basedOnSize)
            .containerBackground(.clear, for: .navigation)
            .navigationTitle("Allow This?")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaBar(edge: .bottom) {
                Answers {
                    InterfaceSegmentAction("Don’t Allow", symbol: "xmark", role: .cancel, identifier: "approval.refuse") {
                        decide(false)
                    }
                    InterfaceSegmentAction(
                        "Allow", symbol: "checkmark", role: approval.weight.costs ? .destructive : nil, identifier: "approval.allow"
                    ) {
                        decide(true)
                    }
                }
                // Up to this size of type the longer answer has room on the narrowest iPhone.
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                .frame(maxWidth: 480)
                .padding(.horizontal, InterfaceLayout.contentInset)
                .padding(.vertical, InterfaceLayout.groupedContentInset)
            }
        }
    }
}

/// Sets two answers as the kit's action sheet sets its own: side by side while each has the room its
/// words need, and otherwise one above the other, the second of them on top. How much room an answer
/// needs is asked of the answer itself.
private struct Answers: Layout {
    private let spacing = InterfaceLayout.rowSpacing

    /// The least width that holds the longest of them.
    private func least(_ subviews: Subviews) -> CGFloat {
        subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    }

    /// The width each has when they share a line, or nil when that is too little for one of them.
    private func shared(_ width: CGFloat, by subviews: Subviews) -> CGFloat? {
        guard subviews.count > 1 else { return nil }
        let each = (width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        return each >= least(subviews) ? each : nil
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // Asked what it would like, it names the least it can be: as wide as its longest answer.
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? least(subviews)
        if let each = shared(width, by: subviews) {
            let tallest = subviews.map { $0.sizeThatFits(ProposedViewSize(width: each, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: tallest)
        }
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if let each = shared(bounds.width, by: subviews) {
            var x = bounds.minX
            for subview in subviews {
                subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: each, height: bounds.height))
                x += each + spacing
            }
        } else {
            var y = bounds.minY
            for subview in subviews.reversed() {
                let height = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
                // In a place narrower than its words an answer stands out evenly on both sides.
                subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top, proposal: ProposedViewSize(width: bounds.width, height: height))
                y += height + spacing
            }
        }
    }
}

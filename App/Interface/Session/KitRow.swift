import InterfaceKit
import SwiftUI

/// The kit's glass row in SwiftUI content, so that a row here is the same row as in Preferences.
struct KitRow: UIViewRepresentable {
    var title: String
    var value: String?
    var destination: RowDestination
    var identifier: String
    var action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> GlassRowButton {
        GlassRowButton(title: title, value: value, destination: destination, identifier: identifier) { [coordinator = context.coordinator] in
            coordinator.action()
        }
    }

    func updateUIView(_ row: GlassRowButton, context: Context) {
        context.coordinator.action = action
        if row.rowTitle != title {
            row.rowTitle = title
        }
        if row.rowValue != value {
            row.rowValue = value
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView row: GlassRowButton, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 320
        let fitted = row.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return CGSize(width: width, height: max(fitted.height, InterfaceLayout.rowMinimumHeight))
    }

    @MainActor
    final class Coordinator {
        var action: () -> Void = {}
    }
}

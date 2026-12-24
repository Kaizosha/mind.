import InterfaceKit
import SwiftUI

/// The kit's action button in SwiftUI content: the prominent one for the thing a sheet is for, and the
/// quiet one for what stands beside it. They are the buttons of Start and of the kit's pages, so two
/// answers drawn with them are told apart the way the kit tells any two actions apart.
struct KitAction: UIViewRepresentable {
    var title: String
    var symbol: String?
    var style = ActionButton.Style.prominent
    /// Draws it in the system's red, in place of the app's one color: for allowing what costs something.
    var warns = false
    var identifier: String
    var action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ActionButton {
        ActionButton(title: title, symbol: symbol, style: style, identifier: identifier) { [coordinator = context.coordinator] in
            coordinator.action()
        }
    }

    func updateUIView(_ button: ActionButton, context: Context) {
        context.coordinator.action = action
        if button.actionTitle != title {
            button.actionTitle = title
        }
        // Nil hands the color back to the window, which the kit keeps at the one color.
        button.tintColor = warns ? .systemRed : nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView button: ActionButton, context: Context) -> CGSize? {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 320
        let fitted = button.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        return CGSize(width: width, height: max(fitted.height, ActionButton.minimumHeight))
    }

    @MainActor
    final class Coordinator {
        var action: () -> Void = {}
    }
}

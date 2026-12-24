import InterfaceKit
import SwiftUI
import UIKit

/// The measures of the bar beneath Home: a round control at each end, and the wide action between them.
enum HomeBar {
    /// How tall its controls are, and how wide a round one is.
    static let height: CGFloat = 48
    static let spacing: CGFloat = 10
    /// How far the outer controls stand from the edges of the page.
    static let inset: CGFloat = 28
    /// The wide action is never narrower than this, nor wider than a hand wants on a large screen.
    static let leastAction: CGFloat = 72
    static let mostAction: CGFloat = 340

    /// How wide the action in the middle is, on a page of this width.
    static func actionWidth(in page: CGFloat) -> CGFloat {
        let width = page > 0 ? page : 320
        return min(mostAction, max(leastAction, width - 2 * inset - 2 * height - 4 * spacing))
    }
}

/// One control of the bar, with glass of its own: the bar's would stretch a round control to an oval.
@ToolbarContentBuilder
func homeBarItem<Content: View>(@ViewBuilder content: () -> Content) -> some ToolbarContent {
    if #available(iOS 27, *) {
        ToolbarItem(placement: .bottomBar, content: content)
            .sharedBackgroundVisibility(.hidden)
            .contentMarginsRemoved()
    } else {
        ToolbarItem(placement: .bottomBar, content: content)
            .sharedBackgroundVisibility(.hidden)
    }
}

/// A round glass control at an end of the bar, which opens a menu or does one thing. It is UIKit's own
/// button: a bar lays out a control it knows, and can drop one that SwiftUI draws.
struct BarRoundButton: UIViewRepresentable {
    var symbol: String
    var label: String
    var identifier: String
    /// Changes when the menu has to be made again. The menu is left alone otherwise, so that one that
    /// is open is not closed under the finger.
    var menuKey = ""
    var menu: (() -> UIMenu)?
    var action: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(configuration: .glass())
        button.preferredMenuElementOrder = .fixed
        button.addAction(UIAction { [coordinator = context.coordinator] _ in coordinator.action() }, for: .primaryActionTriggered)
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.action = action
        if coordinator.symbol != symbol {
            coordinator.symbol = symbol
            var configuration = UIButton.Configuration.glass()
            configuration.cornerStyle = .capsule
            configuration.image = UIImage(systemName: symbol)
            configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            configuration.baseForegroundColor = .label
            configuration.contentInsets = .zero
            button.configuration = configuration
        }
        button.isEnabled = context.environment.isEnabled
        button.accessibilityLabel = label
        button.accessibilityIdentifier = identifier
        if let menu {
            if coordinator.menuKey != menuKey || button.menu == nil {
                coordinator.menuKey = menuKey
                button.menu = menu()
            }
            button.showsMenuAsPrimaryAction = true
        } else {
            button.menu = nil
            button.showsMenuAsPrimaryAction = false
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize? {
        CGSize(width: HomeBar.height, height: HomeBar.height)
    }

    @MainActor
    final class Coordinator {
        var action: () -> Void = {}
        var symbol = ""
        var menuKey = ""
    }
}

/// The wide action in the middle of the bar: the kit's segment action, a symbol and its word, held to
/// the bar's height and to the width the page leaves it.
struct BarAction: UIViewRepresentable {
    var title: String
    var symbol: String
    var identifier: String
    var width: CGFloat
    var action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SegmentActionControl {
        SegmentActionControl(identifier: identifier) { [coordinator = context.coordinator] in coordinator.action() }
    }

    func updateUIView(_ control: SegmentActionControl, context: Context) {
        context.coordinator.action = action
        control.setContent(symbol: symbol, title: title)
        control.isEnabled = context.environment.isEnabled
        control.accessibilityLabel = title
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SegmentActionControl, context: Context) -> CGSize? {
        CGSize(width: width, height: HomeBar.height)
    }

    @MainActor
    final class Coordinator {
        var action: () -> Void = {}
    }
}

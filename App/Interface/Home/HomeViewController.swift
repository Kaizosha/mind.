import SwiftUI
import UIKit

/// Home, as the whole screen. It takes the window from the opening, and every sheet stands above it.
final class HomeViewController: UIViewController {
    private let host: UIHostingController<AnyView>

    init(hub: Hub, stage: Stage) {
        let home = HomeView(choices: Shelving.choices(for: hub.launch))
        host = UIHostingController(rootView: AnyView(home.environment(hub).environment(stage)))
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        addChild(host)
        host.view.backgroundColor = .clear
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    // One switch for the status bar: statusBarHidden in app.json sets UIStatusBarHidden, and every kit
    // sheet shows the status bar only when the screen beneath it does.
    override var prefersStatusBarHidden: Bool {
        Bundle.main.object(forInfoDictionaryKey: "UIStatusBarHidden") as? Bool ?? false
    }
}

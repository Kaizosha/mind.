import SwiftUI
import UIKit

/// Home, as the whole screen. It takes the window from the opening, and every sheet stands above it.
final class HomeViewController: UIViewController {
    private let host: UIHostingController<AnyView>

    init(hub: Hub, stage: Stage) {
        let home = HomeView(choices: Shelving.choices(for: hub.launch))
        host = UIHostingController(rootView: AnyView(home.environment(hub).environment(stage)))
        super.init(nibName: nil, bundle: nil)
        stage.uncovered = { [weak self] in self?.measureAgain() }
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

    /// Has SwiftUI look again at where Home stands. A sheet at full height moves Home back and makes it smaller, and
    /// SwiftUI is not told: what it draws of Home meanwhile it reports to VoiceOver and Voice Control at the place it
    /// has then, and goes on doing so once Home is back. Moved a point aside and back, before anything is shown of
    /// that, it measures again.
    private func measureAgain() {
        let place = host.view.frame
        host.view.frame = place.offsetBy(dx: 1, dy: 0)
        host.view.layoutIfNeeded()
        host.view.frame = place
    }

    // One switch for the status bar: statusBarHidden in app.json sets UIStatusBarHidden, and every kit
    // sheet shows the status bar only when the screen beneath it does.
    override var prefersStatusBarHidden: Bool {
        Bundle.main.object(forInfoDictionaryKey: "UIStatusBarHidden") as? Bool ?? false
    }
}

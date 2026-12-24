import UIKit

/// The first thing in the window: the screen's own color, and the mark of mind. playing on it. The screen that
/// follows can be made ready behind the mark meanwhile. When the mark has come to rest it says so. Whoever is
/// told puts the app's first screen in the window, moves the mark above it and has it leave.
final class OpeningViewController: UIViewController {
    let mark: OpeningView
    /// Called once, when the mark has played.
    var onPlayed: (() -> Void)?
    private var hasPlayed = false

    /// - Parameter label: What VoiceOver says while the mark plays.
    init(label: String) {
        mark = OpeningView(label: label)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        mark.frame = view.bounds
        mark.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(mark)
    }

    /// The screen that follows, made ready behind the mark while it plays.
    private var waiting: UIViewController?

    /// Puts the screen that follows behind the mark, to be made and laid out while the mark plays. Nothing is
    /// seen of it there, VoiceOver is told nothing of it, and no touch reaches it.
    func ready(_ next: UIViewController) {
        guard waiting == nil, isViewLoaded else { return }
        waiting = next
        addChild(next)
        next.view.frame = view.bounds
        next.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        next.view.accessibilityElementsHidden = true
        view.insertSubview(next.view, belowSubview: mark)
        next.didMove(toParent: self)
    }

    /// Takes the screen that was made ready out again, for whoever puts it in the window.
    func release() {
        guard let next = waiting else { return }
        waiting = nil
        next.willMove(toParent: nil)
        next.view.removeFromSuperview()
        next.removeFromParent()
        next.view.accessibilityElementsHidden = false
    }

    // As in every Kaizōsha app, the status bar keeps out of the opening.
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !hasPlayed else { return }
        hasPlayed = true
        mark.play { [weak self] in self?.onPlayed?() }
    }
}

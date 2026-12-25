import InterfaceKit
import UIKit

/// The dot of mind., as it opens the app: the one on its icon, on a screen of the screen's own color. The launch
/// screen shows the same picture in the same place, so the dot is there from the first moment. Once the app's
/// first screen is in the window beneath it, it dissolves: its cracks open, and it comes apart along them into
/// grains that drift off and are gone.
///
/// The grains are the dot's own, shared out between a few layers (Dust). Every move is handed to the system whole,
/// so it runs on smoothly while the app is busy with its first screen.
final class OpeningView: UIView {
    /// The screen's color, over whatever is in the window beneath.
    private let curtain = CALayer()
    private let dot = CALayer()
    private var picture: CGImage?
    /// The dot again, in its groups of grains. They lie beneath the whole one until it dissolves.
    private var grains: [CALayer] = []
    private var standing: Task<Void, Never>?
    private var isLeaving = false

    /// - Parameter label: What VoiceOver says while the dot stands.
    init(label: String) {
        super.init(frame: .zero)
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = label
        accessibilityIdentifier = "launch.dot"
        layer.addSublayer(curtain)
        layer.addSublayer(dot)
        draw()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (view: OpeningView, _) in view.draw() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The dot in the colors of the moment: black on white, or white on black.
    private func draw() {
        let image = UIImage(named: "Dot", in: .main, compatibleWith: traitCollection)
        guard !isLeaving, let image, image.cgImage !== picture else { return }
        picture = image.cgImage
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        curtain.backgroundColor = UIColor.systemBackground.resolvedColor(with: traitCollection).cgColor
        dot.contents = picture
        dot.bounds = CGRect(origin: .zero, size: image.size)
        for layer in grains {
            layer.removeFromSuperlayer()
        }
        grains = []
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        curtain.frame = bounds
        for layer in grains + [dot] {
            layer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
        CATransaction.commit()
    }

    // MARK: Standing

    /// Stands for its moment, and calls completion when the dot can leave. The grains are made meanwhile.
    func play(completion: @escaping @MainActor () -> Void) {
        standing = Task { [weak self] in
            async let stood: Void? = try? Task.sleep(for: .seconds(OpeningMotion.standing))
            await self?.grind()
            await stood
            guard !Task.isCancelled else { return }
            completion()
        }
    }

    /// Takes the dot apart, off the main thread, and lays its grains beneath it.
    private func grind() async {
        guard let picture, !UIAccessibility.isReduceMotionEnabled else { return }
        let grain = max(1, Int((OpeningMotion.grain * Double(picture.width) / dot.bounds.width).rounded()))
        let groups = await Task.detached(priority: .userInitiated) {
            Dust.groups(of: picture, count: OpeningMotion.groups, grain: grain)
        }.value
        guard !isLeaving, picture === self.picture else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        grains = groups.map { group in
            let layer = CALayer()
            layer.contents = group
            layer.bounds = dot.bounds
            layer.position = dot.position
            self.layer.insertSublayer(layer, below: dot)
            return layer
        }
        CATransaction.commit()
    }

    // MARK: Leaving

    /// Leaves from above whatever is in the window beneath it by now. It is out of the window when
    /// completion is called.
    func leave(completion: (@MainActor () -> Void)? = nil) {
        guard !isLeaving else { return }
        isLeaving = true
        standing?.cancel()
        // From here on it is only in the way of what is beneath it, which is touched through it.
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        layoutIfNeeded()
        let gone: @MainActor () -> Void = { [weak self] in
            self?.removeFromSuperview()
            completion?()
        }
        guard !UIAccessibility.isReduceMotionEnabled, !grains.isEmpty else {
            UIView.animate(withDuration: OpeningMotion.fading) {
                self.alpha = 0
            } completion: { _ in
                gone()
            }
            return
        }
        // The dot giving way is felt, softly, while the app is on the screen, by whoever has not turned that off.
        if InterfaceHaptics.isEnabled(.launch), UIApplication.shared.applicationState == .active {
            UIImpactFeedbackGenerator(style: .soft, view: self).impactOccurred()
        }
        dissolve(then: gone)
    }

    private func dissolve(then gone: @escaping @MainActor () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { gone() } }
        // The grains are the dot from here on.
        dot.isHidden = true
        curtain.opacity = 0
        run([change("opacity", from: 1, to: 0, for: OpeningMotion.clearing)], on: curtain)
        for (group, layer) in grains.enumerated() {
            let end = CATransform3DMakeAffineTransform(OpeningMotion.end(group, side: dot.bounds.width))
            let after = OpeningMotion.leaves(group), seconds = OpeningMotion.travelling
            // Each layer is left as its moves end, so nothing shows again in the moment before it is taken away.
            layer.transform = end
            layer.opacity = 0
            run([
                change("transform", from: CATransform3DIdentity, to: end, after: after, for: seconds, .easeOut),
                change("opacity", from: 1, to: 0, after: after, for: seconds),
            ], on: layer)
        }
        CATransaction.commit()
    }

    /// Before its turn comes a change holds what it starts from, and afterwards what it ends at.
    private func change(
        _ key: String, from start: Any, to end: Any, after delay: Double = 0, for seconds: Double,
        _ curve: CAMediaTimingFunctionName = .easeInEaseOut
    ) -> CAAnimation {
        let change = CABasicAnimation(keyPath: key)
        change.fromValue = start
        change.toValue = end
        change.beginTime = delay
        change.duration = seconds
        change.timingFunction = CAMediaTimingFunction(name: curve)
        change.fillMode = .both
        return change
    }

    /// Runs changes of a layer on one clock, which starts when the system has them.
    private func run(_ changes: [CAAnimation], on layer: CALayer) {
        let all = CAAnimationGroup()
        all.animations = changes
        all.duration = OpeningMotion.dissolving
        all.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        layer.add(all, forKey: "dissolve")
    }
}

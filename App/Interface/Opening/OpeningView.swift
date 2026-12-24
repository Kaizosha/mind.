import InterfaceKit
import UIKit

/// The mark of mind. as it opens the app, on a screen of the screen's own color: a bubble that swells and
/// settles, sends out its rings and beats twice. It plays where it is first put. Once the app's first screen
/// is in the window beneath it, it leaves from above that: it is zoomed into, until the screen is inside
/// the dot.
///
/// Where each part is at each moment is OpeningMotion's to say. The moves are handed to the system whole, so
/// they run on smoothly while the app is busy making its first screen.
final class OpeningView: UIView {
    /// The widest the mark is drawn, and the share of the window's shorter side it takes.
    static let widest: CGFloat = 188
    static let share: CGFloat = 0.46

    /// The screen's color, with a hole in it where the dot is once the mark is leaving.
    private let curtain = CAShapeLayer()
    /// The whole mark, which is zoomed into as one.
    private let mark = CALayer()
    private let dot = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let beads = CAShapeLayer()
    private var parts: [CAShapeLayer] { [dot, ring, beads] }
    /// What is still to be felt, or waited for.
    private var pending: [Task<Void, Never>] = []
    private var isLeaving = false

    /// - Parameter label: What VoiceOver says while the mark plays.
    init(label: String) {
        super.init(frame: .zero)
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = label
        accessibilityIdentifier = "launch.bubble"
        curtain.fillRule = .evenOdd
        ring.fillRule = .evenOdd
        // Nothing of the mark is drawn until it plays.
        mark.opacity = 0
        layer.addSublayer(curtain)
        layer.addSublayer(mark)
        for part in parts {
            mark.addSublayer(part)
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: OpeningView, _) in view.color() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var side: CGFloat { min(Self.widest, min(bounds.width, bounds.height) * Self.share) }
    private var middle: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = side
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        curtain.frame = bounds
        if !isLeaving {
            curtain.path = Self.cover(bounds, openTo: 0, about: middle)
        }
        mark.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        mark.position = middle
        for part in parts {
            part.bounds = mark.bounds
            part.position = CGPoint(x: side / 2, y: side / 2)
        }
        dot.path = Emblem.dotPath(side: side)
        ring.path = Emblem.ringPath(side: side)
        beads.path = Emblem.beadsPath(side: side)
        CATransaction.commit()
        color()
    }

    /// One color for the mark and the screen's own behind it, like everything in the kit.
    private func color() {
        let ink = UIColor.label.resolvedColor(with: traitCollection).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for part in parts {
            part.fillColor = ink
        }
        curtain.fillColor = UIColor.systemBackground.resolvedColor(with: traitCollection).cgColor
        CATransaction.commit()
    }

    /// The screen's color over all of bounds but a round hole.
    private static func cover(_ bounds: CGRect, openTo radius: CGFloat, about middle: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.addRect(bounds.insetBy(dx: -1, dy: -1))
        path.addEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
        return path
    }

    // MARK: Playing

    /// Plays once, and calls completion when the mark has come to rest.
    func play(completion: @escaping @MainActor () -> Void) {
        layoutIfNeeded()
        let still = UIAccessibility.isReduceMotionEnabled
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if !still {
            CATransaction.setCompletionBlock { MainActor.assumeIsolated { completion() } }
            let moments = OpeningMotion.moments(over: OpeningMotion.duration)
            move(dot, through: moments.map { OpeningMotion.dot(at: $0) })
            move(ring, through: moments.map { OpeningMotion.ring(at: $0) })
            move(beads, through: moments.map { OpeningMotion.beads(at: $0) })
        }
        mark.opacity = 1
        CATransaction.commit()
        if still {
            // Nothing moves. The mark stands long enough to be seen.
            wait(OpeningMotion.standing) { completion() }
        } else {
            feel(.medium, after: OpeningMotion.contact)
            feel(.light, after: OpeningMotion.echo)
        }
    }

    private func move(_ part: CALayer, through poses: [OpeningMotion.Pose]) {
        // With transparency reduced a part is there or it is not.
        let solid = UIAccessibility.isReduceTransparencyEnabled
        // Never nothing: a layer drawn at no size at all has no way back from it.
        run("transform.scale", poses.map { max($0.scale, 0.001) }, on: part, for: OpeningMotion.duration)
        run("opacity", poses.map { solid && $0.opacity > 0 ? 1 : $0.opacity }, on: part, for: OpeningMotion.duration)
        if poses.contains(where: { $0.turn != 0 }) {
            run("transform.rotation.z", poses.map(\.turn), on: part, for: OpeningMotion.duration)
        }
    }

    private func run(_ keyPath: String, _ values: [Any], on layer: CALayer, for seconds: Double) {
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = values
        animation.duration = seconds
        animation.calculationMode = .linear
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        layer.add(animation, forKey: keyPath)
    }

    /// A beat is felt only while the app is on the screen, and not by someone who has turned it off.
    private func feel(_ style: UIImpactFeedbackGenerator.FeedbackStyle, after seconds: Double) {
        guard InterfaceHaptics.isEnabled(.launch) else { return }
        let generator = UIImpactFeedbackGenerator(style: style, view: self)
        generator.prepare()
        wait(seconds) {
            guard UIApplication.shared.applicationState == .active else { return }
            generator.impactOccurred()
        }
    }

    private func wait(_ seconds: Double, then work: @escaping @MainActor () -> Void) {
        pending.append(Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            work()
        })
    }

    // MARK: Leaving

    /// Leaves from above whatever is in the window beneath it by now. It is out of the window when
    /// completion is called.
    func leave(completion: (@MainActor () -> Void)? = nil) {
        guard !isLeaving else { return }
        isLeaving = true
        // From here on it is only in the way of what is beneath it, which is touched through it.
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        for task in pending {
            task.cancel()
        }
        pending = []
        layoutIfNeeded()
        let gone: @MainActor () -> Void = { [weak self] in
            self?.removeFromSuperview()
            completion?()
        }
        let side = side
        guard !UIAccessibility.isReduceMotionEnabled, side > 0 else {
            UIView.animate(withDuration: OpeningMotion.fading) {
                self.alpha = 0
            } completion: { _ in
                gone()
            }
            return
        }
        let radius = Emblem.dotRadius(side: side)
        let cover = hypot(bounds.width, bounds.height) / 2 + 1
        let fractions = OpeningMotion.moments(over: OpeningMotion.leaving).map { $0 / OpeningMotion.leaving }
        let zooms = fractions.map { OpeningMotion.zoom(at: $0, dot: radius, cover: cover) }
        let last = zooms.last ?? 1
        let bounds = bounds, middle = middle
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { gone() } }
        // Each part is left as it ends, so nothing shows again in the moment before it is taken away.
        for part in parts {
            part.opacity = 0
        }
        mark.setAffineTransform(CGAffineTransform(scaleX: last, y: last))
        curtain.path = Self.cover(bounds, openTo: radius * last, about: middle)
        run("transform.scale", zooms, on: mark, for: OpeningMotion.leaving)
        run("opacity", fractions.map { OpeningMotion.dotOpacity(leaving: $0) }, on: dot, for: OpeningMotion.leaving)
        let fading = fractions.map { OpeningMotion.ringsOpacity(leaving: $0) }
        run("opacity", fading, on: ring, for: OpeningMotion.leaving)
        run("opacity", fading, on: beads, for: OpeningMotion.leaving)
        run("path", zooms.map { Self.cover(bounds, openTo: radius * $0, about: middle) }, on: curtain, for: OpeningMotion.leaving)
        CATransaction.commit()
    }
}

import AVFoundation

/// Makes the volume buttons a brake. mind works other apps from behind them, where it cannot see a
/// finger on the screen. The volume buttons are the one thing it can notice from there, so pressing either
/// one, while there is work under way, can be made to stop it.
@MainActor
final class VolumeBrake {
    /// Called when the volume was changed by something that was not expected to change it.
    var pressed: () -> Void = {}

    private var watching: NSKeyValueObservation?
    private var route: NSObjectProtocol?
    private var deafUntil = Date.distantPast

    /// Starts watching. The volume also moves when sound starts coming out somewhere else, so nothing is
    /// made of a change just after this, or just after the sound has changed its way out.
    func arm() {
        ignore(for: 1.5)
        guard watching == nil else { return }
        watching = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.old, .new]) { [weak self] _, change in
            guard let old = change.oldValue, let new = change.newValue, abs(old - new) > 0.0001 else { return }
            Task { @MainActor [weak self] in
                self?.changed()
            }
        }
        route = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.ignore(for: 1.5)
            }
        }
    }

    func disarm() {
        watching?.invalidate()
        watching = nil
        if let route {
            NotificationCenter.default.removeObserver(route)
        }
        route = nil
    }

    /// Makes nothing of changes for a while, when they are known not to be the person's.
    func ignore(for seconds: Double) {
        deafUntil = max(deafUntil, Date().addingTimeInterval(seconds))
    }

    private func changed() {
        guard Date() >= deafUntil else { return }
        pressed()
    }
}

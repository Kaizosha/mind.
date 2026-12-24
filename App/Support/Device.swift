import Foundation

/// What this device is called in the words on the screen: mind. is made for the iPhone and runs on an iPad
/// too, and says which it is on.
enum Device {
    /// "iPhone" or "iPad". Read from the hardware's own name, so that it can be asked from any thread.
    static let name: String = {
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        // A simulator's hardware is the Mac's, and it says in its environment which device it stands for.
        let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine
        return model.hasPrefix("iPad") ? "iPad" : "iPhone"
    }()
}

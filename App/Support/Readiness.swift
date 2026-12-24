import AVFAudio
import Speech

/// What mind. takes before it can be asked anything, and how much of that it has. Setup shows it, and it
/// is what stops a tap on Speak or Send while something is still missing.
struct Readiness: Equatable, Sendable {
    /// The model that does the thinking.
    enum Model: Equatable, Sendable {
        case ready
        /// Claude was chosen, and no key is kept for it.
        case needsKey
        /// A server was chosen, and what is written for its address is not a web address.
        case needsAddress
        /// A server was chosen, and no model on it is named.
        case needsName
        /// The model on the device cannot be used now. The words say why.
        case unavailable(String)
    }

    /// The microphone, and the making out of words. iOS asks about each, one after the other.
    enum Voice: Equatable, Sendable {
        case allowed
        /// iOS has not asked yet. It asks the first time the microphone is opened.
        case unasked
        /// The person said no, or the device may not. Only the Settings app changes that.
        case refused
        /// This run opens no microphone at all, which a check asks for.
        case off
    }

    /// What the person set out to do when Setup stopped them.
    enum Purpose: Sendable {
        case speak
        case type
    }

    var model: Model
    var voice: Voice

    /// Whether Setup comes before this. Nothing can be asked without a model, and a microphone that was
    /// refused is not opened by another tap on Speak. One that iOS has not asked about stops nothing:
    /// opening it is what asks.
    func stops(_ purpose: Purpose) -> Bool {
        if model != .ready {
            return true
        }
        return purpose == .speak && voice == .refused
    }

    /// Whether Setup comes before what the person set out to do.
    /// - Parameters:
    ///   - first: The first time, from Start, it comes whatever is ready: it is where a person learns
    ///     what there is to set up.
    ///   - told: What the run was told about Setup, which settles it. Nil when it was told nothing.
    func setsUpFirst(for purpose: Purpose, first: Bool = false, told: Bool? = nil) -> Bool {
        if let told {
            return told
        }
        return first || stops(purpose)
    }

    /// How it stands, in a few words: beneath Setup's title, and beside Setup in Preferences.
    var summary: String {
        if let lack = model.lack {
            return lack
        }
        return voice == .refused ? "Ready to Type" : "Ready"
    }
}

extension Readiness.Model {
    /// What is missing, in a few words. Nil when nothing is.
    var lack: String? {
        switch self {
        case .ready: nil
        case .needsKey: "Needs an API Key"
        case .needsAddress: "Needs a Server Address"
        case .needsName: "Needs a Model Name"
        case .unavailable: "Apple Intelligence Is Not Ready"
        }
    }

    /// Why nothing can be asked, as the conversation says it when it is asked all the same, with the
    /// place to put it right. Nil when something can.
    var trouble: String? {
        switch self {
        case .ready:
            nil
        case .needsKey:
            "mind. needs a Claude API key. Add one in Preferences, under Model, or choose a model that runs on this \(Device.name) there."
        case .needsAddress:
            "The server address in Preferences, under Model, is not a web address."
        case .needsName:
            "Choose a model for the server in Preferences, under Model."
        case .unavailable(let why):
            why
        }
    }
}

extension Readiness.Voice {
    /// - Parameters:
    ///   - speech: What iOS says of speech recognition.
    ///   - microphone: What iOS says of the microphone.
    ///   - opens: Whether this run opens a microphone at all.
    ///   - pretends: Whether listening is only acted out, which takes no one's leave.
    init(
        speech: SFSpeechRecognizerAuthorizationStatus,
        microphone: AVAudioApplication.recordPermission,
        opens: Bool = true,
        pretends: Bool = false
    ) {
        if !opens {
            self = .off
        } else if pretends {
            self = .allowed
        } else if speech == .denied || speech == .restricted || microphone == .denied {
            self = .refused
        } else if speech == .authorized, microphone == .granted {
            self = .allowed
        } else {
            self = .unasked
        }
    }

    /// How it stands, as a row says it.
    var title: String {
        switch self {
        case .allowed: "Allowed"
        case .unasked: "Not Asked Yet"
        case .refused: "Not Allowed"
        case .off: "Off for This Run"
        }
    }
}

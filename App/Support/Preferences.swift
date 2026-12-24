import Foundation
import Observation

/// Where the model comes from.
enum Provider: String, CaseIterable, Identifiable, Sendable {
    /// Anthropic's Messages API.
    case claude
    /// Any server that speaks OpenAI's chat completions: OpenAI, OpenRouter, Gemini's compatible endpoint, Ollama and others.
    case compatible
    /// The model Apple Intelligence keeps on the iPhone itself. No key, no network.
    case apple

    var id: String { rawValue }

    var title: String {
        switch self {
        case .claude: "Claude"
        case .compatible: "Server"
        case .apple: "Apple"
        }
    }

    /// The name its key is kept under in the keychain.
    var keyName: String { "key." + rawValue }
}

/// How hard the model thinks before each step. Less is quicker.
enum Speed: String, CaseIterable, Identifiable, Sendable {
    case fastest
    case balanced
    case careful

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fastest: "Fastest"
        case .balanced: "Balanced"
        case .careful: "Careful"
        }
    }

    var effort: String {
        switch self {
        case .fastest: "low"
        case .balanced: "medium"
        case .careful: "high"
        }
    }
}

/// The person's choices, kept between launches. Keys are not here: they live in the keychain.
@MainActor
@Observable
final class Preferences {
    static let claudeModels = ["claude-opus-5-6", "claude-sonnet-5-6", "claude-haiku-5-5", "claude-fable-5-2"]

    var provider: Provider { didSet { save(provider.rawValue, "provider") } }
    var claudeModel: String { didSet { save(claudeModel, "claudeModel") } }
    var speed: Speed { didSet { save(speed.rawValue, "speed") } }
    /// The address of an OpenAI-compatible server, up to and including its /v1.
    var compatibleBase: String { didSet { save(compatibleBase, "compatibleBase") } }
    var compatibleModel: String { didSet { save(compatibleModel, "compatibleModel") } }
    /// Whether the compatible server is told how hard to think. Not every server takes the field.
    var compatibleTakesEffort: Bool { didSet { save(compatibleTakesEffort, "compatibleTakesEffort") } }
    /// Whether screenshots go to the model along with the list of what is on screen.
    var pictures: Bool { didSet { save(pictures, "pictures") } }
    /// Twice the pixels each way: sharper for small print, and four times the cost of a picture.
    var sharpPictures: Bool { didSet { save(sharpPictures, "sharpPictures") } }
    /// Ask before a step that sends, spends or destroys.
    var confirms: Bool { didSet { save(confirms, "confirms") } }
    var speaksAnswers: Bool { didSet { save(speaksAnswers, "speaksAnswers") } }
    /// Post a notification with the answer when mind is not on screen.
    var notifies: Bool { didSet { save(notifies, "notifies") } }
    var maxSteps: Int { didSet { save(maxSteps, "maxSteps") } }
    /// Whether one tap on the microphone opens a session that goes on listening, in place of one request.
    var keepsListening: Bool { didSet { save(keepsListening, "keepsListening") } }
    /// Whether pressing a volume button while mind works another app stops the work.
    var volumeStops: Bool { didSet { save(volumeStops, "volumeStops") } }
    /// What a microphone that is kept open does once nothing has been said for a while.
    var afterQuiet: Attention.AfterQuiet { didSet { save(afterQuiet.rawValue, "afterQuiet") } }
    /// Whether mind makes a small sound when it is called by name and when it goes to rest.
    var voiceSounds: Bool { didSet { save(voiceSounds, "voiceSounds") } }
    /// Whether what it is doing is shown on the Lock Screen and in the Dynamic Island.
    var liveActivity: Bool { didSet { save(liveActivity, "liveActivity") } }
    /// Whether what is asked and answered is kept on this device, to read again and to go on with.
    var keepsConversations: Bool { didSet { save(keepsConversations, "keepsConversations") } }

    private let store: UserDefaults

    /// - Parameter keeping: The overrides are saved, as if they had been chosen in Preferences. Without it
    ///   they last for this run only.
    init(store: UserDefaults = .standard, overrides: [String: String] = [:], keeping: Bool = false) {
        self.store = store
        if keeping {
            for (key, value) in overrides {
                store.set(value, forKey: key)
            }
        }
        func text(_ key: String, _ fallback: String) -> String {
            overrides[key] ?? store.string(forKey: key) ?? fallback
        }
        func flag(_ key: String, _ fallback: Bool) -> Bool {
            if let forced = overrides[key] {
                return forced == "1" || forced.lowercased() == "true"
            }
            return store.object(forKey: key) == nil ? fallback : store.bool(forKey: key)
        }
        provider = Provider(rawValue: text("provider", "")) ?? .claude
        claudeModel = text("claudeModel", "claude-opus-5-6")
        speed = Speed(rawValue: text("speed", "")) ?? .fastest
        compatibleBase = text("compatibleBase", "https://api.openai.com/v1")
        compatibleModel = text("compatibleModel", "")
        compatibleTakesEffort = flag("compatibleTakesEffort", false)
        pictures = flag("pictures", true)
        sharpPictures = flag("sharpPictures", false)
        confirms = flag("confirms", true)
        speaksAnswers = flag("speaksAnswers", true)
        notifies = flag("notifies", false)
        maxSteps = Int(text("maxSteps", "")) ?? 40
        keepsListening = flag("keepsListening", true)
        volumeStops = flag("volumeStops", false)
        afterQuiet = Attention.AfterQuiet(rawValue: text("afterQuiet", "")) ?? .name
        voiceSounds = flag("voiceSounds", true)
        liveActivity = flag("liveActivity", true)
        keepsConversations = flag("keepsConversations", true)
    }

    /// Puts every choice back to what it is on a new install. Keys in the keychain are left where they are.
    func restoreDefaults() {
        let fresh = Preferences(store: UserDefaults(suiteName: "mind.choices.fresh") ?? store)
        provider = fresh.provider
        claudeModel = fresh.claudeModel
        speed = fresh.speed
        compatibleBase = fresh.compatibleBase
        compatibleModel = fresh.compatibleModel
        compatibleTakesEffort = fresh.compatibleTakesEffort
        pictures = fresh.pictures
        sharpPictures = fresh.sharpPictures
        confirms = fresh.confirms
        speaksAnswers = fresh.speaksAnswers
        notifies = fresh.notifies
        maxSteps = fresh.maxSteps
        keepsListening = fresh.keepsListening
        volumeStops = fresh.volumeStops
        afterQuiet = fresh.afterQuiet
        voiceSounds = fresh.voiceSounds
        liveActivity = fresh.liveActivity
        keepsConversations = fresh.keepsConversations
    }

    /// A Claude model's name as people write it: "claude-opus-5-6" is Claude Opus 5.6. A name that is not
    /// made that way is left as it is.
    static func title(ofClaude id: String) -> String {
        let parts = id.split(separator: "-")
        guard parts.count >= 3, parts[0] == "claude" else { return id }
        let numbers = parts.dropFirst(2)
        guard numbers.allSatisfy({ $0.count <= 2 && $0.allSatisfy(\.isNumber) }) else { return id }
        return "Claude \(parts[1].capitalized) " + numbers.joined(separator: ".")
    }

    /// The model in use, as a row shows it.
    var modelTitle: String {
        switch provider {
        case .claude: Self.title(ofClaude: claudeModel)
        case .compatible: compatibleModel.trimmed.isEmpty ? "A Server" : compatibleModel.trimmed
        case .apple: "Apple Intelligence"
        }
    }

    /// How many times the model may be asked in one piece of work. The model on the phone is kept on a
    /// shorter lead: when it has not got there in twenty steps, more of them do not help.
    var stepLimit: Int {
        provider == .apple ? min(maxSteps, 20) : maxSteps
    }

    private func save(_ value: Any, _ key: String) {
        store.set(value, forKey: key)
    }

    /// Everything that shapes a conversation. When it changes, the next thing asked starts a new one.
    var conversationShape: String {
        [provider.rawValue, claudeModel, speed.rawValue, compatibleBase, compatibleModel, "\(compatibleTakesEffort)", "\(pictures)", "\(sharpPictures)"].joined(separator: "|")
    }

    struct NotReady: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    /// Whether the model that was chosen has what it takes to be asked, and what it lacks when it has not.
    /// - Parameters:
    ///   - hasKey: Whether a key is kept for a provider.
    ///   - apple: Why the model on the device cannot be used. Asked only when that is the model chosen.
    func modelReadiness(
        hasKey: (Provider) -> Bool = { !Keychain.read($0.keyName).isEmpty },
        apple: () -> String? = { AppleEngine.trouble }
    ) -> Readiness.Model {
        switch provider {
        case .claude:
            return hasKey(.claude) ? .ready : .needsKey
        case .compatible:
            guard serverAddress != nil else { return .needsAddress }
            return compatibleModel.trimmed.isEmpty ? .needsName : .ready
        case .apple:
            return apple().map(Readiness.Model.unavailable) ?? .ready
        }
    }

    /// The server's address, when what is written for it is a web address.
    private var serverAddress: URL? {
        guard let base = URL(string: compatibleBase.trimmed), base.scheme != nil, base.host != nil else { return nil }
        return base
    }

    /// The model to talk to, as the choices and the stored key make it.
    func engine(key: (Provider) -> String = { Keychain.read($0.keyName) }) throws -> any Engine {
        if let trouble = modelReadiness(hasKey: { !key($0).isEmpty }).trouble {
            throw NotReady(message: trouble)
        }
        switch provider {
        case .claude:
            return AnthropicEngine(key: key(.claude), model: claudeModel, effort: speed.effort, sees: pictures)
        case .compatible:
            guard let base = serverAddress else {
                // Not reached: without an address the model is not ready.
                throw NotReady(message: Readiness.Model.needsAddress.trouble ?? "")
            }
            return ChatEngine(
                base: base,
                key: key(.compatible),
                model: compatibleModel.trimmed,
                sees: pictures,
                effort: compatibleTakesEffort ? speed.effort : nil
            )
        case .apple:
            return AppleEngine()
        }
    }

    /// Where the choices of a run that is to leave nothing behind are kept: emptied when first asked for,
    /// so such a run begins as a new install does.
    static let scratch: UserDefaults = {
        let name = "org.kaizosha.mind.choices.trial"
        guard let store = UserDefaults(suiteName: name) else { return .standard }
        store.removePersistentDomain(forName: name)
        return store
    }()
}

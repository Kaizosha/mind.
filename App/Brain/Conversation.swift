import Foundation

/// Something a model can ask the app to do.
struct ToolSpec: Sendable, Equatable {
    var name: String
    var description: String
    /// A JSON Schema object for the input.
    var parameters: JSON
}

/// A tool the model asked for.
struct ToolCall: Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    /// An object. It is empty when the model gave none, or gave something that could not be read.
    var input: JSON
    /// Why the input could not be read, when it could not.
    var problem: String?
}

/// What a tool call came to.
struct ToolOutcome: Sendable, Equatable, Identifiable {
    /// The id of the call this answers.
    var id: String
    var name: String
    var text: String
    var failed: Bool
}

/// The screen as it is handed to a model.
struct ScreenView: Sendable, Equatable {
    /// Which app is in front and what is on it, as a numbered list.
    var text: String
    /// A JPEG in base64, when a screenshot goes along.
    var image: String?
}

/// One step of a conversation with a model, in the app's own terms. Each engine writes these out in its
/// provider's shape.
enum Turn: Sendable, Equatable {
    /// Something the person asked, with the screen when it was worth showing.
    case person(String, screen: ScreenView?)
    /// What the model answered. provider is the reply as its API gave it, for the engines that must send it
    /// back word for word.
    case model(text: String, calls: [ToolCall], provider: JSON?)
    /// The results of the calls in the turn before, the screen after them, and anything the person said
    /// while they ran.
    case outcomes([ToolOutcome], screen: ScreenView?, said: String?)
}

struct EngineRequest: Sendable {
    var system: String
    var tools: [ToolSpec]
    var turns: [Turn]
    /// Whether the job and the tools are worth keeping for an hour at the provider, where that costs more
    /// to begin with, because the person comes back after minutes and not seconds.
    var lasting = false
}

enum EngineEvent: Sendable, Equatable {
    /// The model has been reached and is working on its reply.
    case thinking
    /// A piece of the reply's text, as it is written.
    case text(String)
    /// The asking failed and is made again, so what has come of the reply is void. With no network it is
    /// offline, and the network is waited for first.
    case again(offline: Bool)
}

struct EngineUsage: Sendable, Equatable {
    var input = 0
    var output = 0
    /// Input tokens that were read from the provider's cache.
    var cached = 0
}

struct EngineReply: Sendable, Equatable {
    enum Ending: Sendable, Equatable {
        /// The model is done with its turn and wants nothing run.
        case finished
        /// The model wants its calls run and their results back.
        case wantsTools
        /// The reply hit a length limit. Its calls may be incomplete and must not be run.
        case cutShort
        /// The model, or a filter in front of it, declined. The word is the provider's reason when it gave one.
        case declined(String?)
    }

    var text: String
    var calls: [ToolCall]
    var provider: JSON?
    var ending: Ending
    var usage = EngineUsage()
    /// The model that answered, when it is not the one asked for.
    var servedBy: String?
}

/// A model that can be asked for the next step.
protocol Engine: Sendable {
    /// What to call it in the interface, such as the model's name.
    var name: String { get }
    /// Whether the model is sent screenshots.
    var sees: Bool { get }

    func reply(to request: EngineRequest, events: @escaping @Sendable (EngineEvent) -> Void) async throws -> EngineReply

    /// Gets ready to be asked, so that the first asking is not the one that waits for it. Nothing is asked.
    func warm() async
}

extension Engine {
    func warm() async {}
}

struct EngineError: LocalizedError, Equatable {
    var message: String
    /// The HTTP status, when the failure was an answer from the server.
    var status: Int?
    /// Whether asking again could work.
    var retryable = false
    /// Whether it failed because there was no network. Asking again then works once there is one.
    var offline = false
    /// Seconds the server asked to wait.
    var retryAfter: Double?

    var errorDescription: String? { message }
}

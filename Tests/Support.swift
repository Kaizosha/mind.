import Foundation
@testable import mind

/// Answers requests from a script, and keeps what was asked.
final class ScriptedTransport: HTTPTransport, @unchecked Sendable {
    struct Answer {
        var status = 200
        var headers: [String: String] = [:]
        /// How the connection fails, when it does: after the body, or before anything with no body.
        var lost: URLError.Code?
        /// Whether the reply comes to an end. One that does not is waited on until it is called off.
        var ends = true
        var body: String
    }

    private let lock = NSLock()
    private var answers: [Answer]
    private var asked: [URLRequest] = []

    init(_ answers: [Answer]) {
        self.answers = answers
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    /// The body of a request, read back as JSON.
    func body(_ index: Int) throws -> JSON {
        try JSON(parsing: requests[index].httpBody ?? Data())
    }

    func open(_ request: URLRequest) async throws -> HTTPReply {
        let answer: Answer = lock.withLock {
            asked.append(request)
            return answers.isEmpty ? Answer(status: 500, body: "no more answers") : answers.removeFirst()
        }
        if let lost = answer.lost, answer.body.isEmpty {
            throw URLError(lost)
        }
        let lines = AsyncThrowingStream<String, Error> { continuation in
            for line in answer.body.components(separatedBy: "\n") {
                continuation.yield(line)
            }
            if answer.ends {
                continuation.finish(throwing: answer.lost.map { URLError($0) })
            }
        }
        return HTTPReply(status: answer.status, headers: answer.headers, lines: lines)
    }
}

/// A phone that does what a closure says, and keeps what it was asked to do.
final class FakePilot: PilotControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [PilotRequest] = []
    private let answer: @Sendable (PilotRequest, Int) throws -> PilotResponse

    init(_ answer: @escaping @Sendable (PilotRequest, Int) throws -> PilotResponse) {
        self.answer = answer
    }

    var requests: [PilotRequest] {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    func status() async throws -> PilotStatus {
        PilotStatus(version: 1, session: "test", deviceName: "Test iPhone", system: "iOS 27.0", simulator: true, screenWidth: 400, screenHeight: 800, screenScale: 3, uptime: 1)
    }

    func run(_ request: PilotRequest) async throws -> PilotResponse {
        let index: Int = lock.withLock {
            asked.append(request)
            return asked.count - 1
        }
        return try answer(request, index)
    }
}

enum Fixture {
    static func element(_ type: String, _ label: String, x: Double, y: Double, width: Double = 100, height: Double = 44, value: String? = nil, enabled: Bool = true, focused: Bool = false) -> PilotElement {
        PilotElement(type: type, label: label, value: value, x: x, y: y, width: width, height: height, enabled: enabled, selected: false, focused: focused)
    }

    static func screen(app: String = "com.apple.MobileSMS", keyboard: Bool = false, returnKey: String? = nil, changed: Bool? = nil, image: String? = "aW1hZ2U=", _ elements: [PilotElement]) -> PilotObservation {
        PilotObservation(
            app: app, screenWidth: 400, screenHeight: 800, landscape: false, keyboard: keyboard, returnKey: returnKey,
            changed: changed, elements: elements, image: image, imageWidth: 400, imageHeight: 800, timings: [:]
        )
    }

    /// An answer that says every action ran.
    static func done(_ request: PilotRequest, screen: PilotObservation?) -> PilotResponse {
        PilotResponse(ok: true, error: nil, notes: request.actions.map { "Did \($0.kind.rawValue)." }, held: nil, observation: request.observe == nil ? nil : screen, ms: 1)
    }

    static func call(_ name: String, _ input: JSON = [:], id: String = UUID().uuidString) -> ToolCall {
        ToolCall(id: id, name: name, input: input)
    }
}

extension PilotAction {
    /// The same action, marked as aimed at the screen the model saw.
    var aiming: PilotAction {
        var copy = self
        copy.aimed = true
        return copy
    }

    /// The same action, to be looked at by the Pilot before it lands.
    var carefully: PilotAction {
        var copy = self
        copy.careful = true
        return copy
    }
}

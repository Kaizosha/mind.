import Foundation

/// Any server that speaks OpenAI's chat completions protocol: OpenAI itself, Ollama, OpenRouter, Gemini's
/// compatible endpoint, a model served on the Mac next to the phone.
struct ChatEngine: Engine {
    /// The address up to and including the version, such as https://api.openai.com/v1.
    var base: URL
    var key: String
    var model: String
    var sees = true
    /// Sent as reasoning_effort when set. Servers and models that do not know it may refuse it.
    var effort: String?
    /// The newest screens go in full and the older ones are left out, which keeps the request short for the
    /// small context of a local model.
    var screensKept = 2
    var transport: any HTTPTransport = LiveTransport()

    var name: String { model }

    func reply(to request: EngineRequest, events: @escaping @Sendable (EngineEvent) -> Void) async throws -> EngineReply {
        let call = urlRequest(for: request)
        let transport = transport
        return try await Attempts.run { _, shown in
            do {
                let answer = try await transport.open(call)
                guard (200..<300).contains(answer.status) else {
                    throw Self.failure(status: answer.status, headers: answer.headers, body: await answer.text())
                }
                var parser = ServerEventParser()
                var assembler = ChatAssembler()
                for try await line in answer.lines {
                    if let event = parser.take(line) {
                        try Self.feed(event, to: &assembler, shown: shown, events: events)
                    }
                }
                if let event = parser.finish() {
                    try Self.feed(event, to: &assembler, shown: shown, events: events)
                }
                return try assembler.reply()
            } catch {
                throw Attempts.failure(from: error)
            }
        }
    }

    private static func feed(
        _ event: ServerEvent,
        to assembler: inout ChatAssembler,
        shown: @Sendable () -> Void,
        events: @Sendable (EngineEvent) -> Void
    ) throws {
        guard event.data != "[DONE]", let data = try? JSON(parsing: event.data) else { return }
        for piece in try assembler.take(data) {
            if case .text = piece {
                shown()
            }
            events(piece)
        }
    }

    func urlRequest(for request: EngineRequest) -> URLRequest {
        var call = URLRequest(url: base.appendingPathComponent("chat/completions"))
        call.httpMethod = "POST"
        call.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !key.isEmpty {
            call.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        call.httpBody = body(for: request).data
        return call
    }

    func body(for request: EngineRequest) -> JSON {
        var members: [JSON.Member] = [
            .init("model", .string(model)),
            .init("messages", .array(Self.messages(system: request.system, turns: request.turns, images: sees, screensKept: screensKept))),
        ]
        if !request.tools.isEmpty {
            members.append(.init("tools", .array(request.tools.map { tool in
                [
                    "type": "function",
                    "function": ["name": .string(tool.name), "description": .string(tool.description), "parameters": tool.parameters],
                ]
            })))
        }
        members.append(.init("stream", true))
        if base.host == "api.openai.com" {
            members.append(.init("stream_options", ["include_usage": true]))
        }
        if let effort, !effort.isEmpty {
            members.append(.init("reasoning_effort", .string(effort)))
        }
        return .object(members)
    }

    // MARK: - Turns to messages

    static func messages(system: String, turns: [Turn], images: Bool, screensKept: Int) -> [JSON] {
        let screened = turns.indices.filter { index in
            switch turns[index] {
            case .person(_, let screen), .outcomes(_, let screen, _): screen != nil
            case .model: false
            }
        }
        let full = Set(screened.suffix(max(screensKept, 1)))
        let pictured = screened.last
        var messages: [JSON] = [["role": "system", "content": .string(system)]]
        for (index, turn) in turns.enumerated() {
            switch turn {
            case .person(let text, let screen):
                var body = text
                if let screen, full.contains(index) {
                    body += "\n\n" + screen.text
                }
                messages.append(person(body, image: images && index == pictured ? screen?.image : nil))
            case .model(let text, let calls, _):
                var members: [JSON.Member] = [.init("role", "assistant"), .init("content", .string(text))]
                if !calls.isEmpty {
                    members.append(.init("tool_calls", .array(calls.map { call in
                        [
                            "id": .string(call.id),
                            "type": "function",
                            "function": ["name": .string(call.name), "arguments": .string(call.input.text)],
                        ]
                    })))
                }
                messages.append(.object(members))
            case .outcomes(let outcomes, let screen, let said):
                for (position, outcome) in outcomes.enumerated() {
                    var body = outcome.text
                    if position == outcomes.count - 1, let screen {
                        body += "\n\n" + (full.contains(index) ? screen.text : "(The screen at this point is left out. A newer one follows.)")
                    }
                    messages.append(["role": "tool", "tool_call_id": .string(outcome.id), "content": .string(body)])
                }
                // A tool message cannot carry a picture here, so the screenshot follows as the person's.
                let image = images && index == pictured ? screen?.image : nil
                let words = said?.trimmed ?? ""
                if image != nil || !words.isEmpty {
                    let caption = image == nil ? "" : "This is the screen now."
                    messages.append(person([words, caption].filter { !$0.isEmpty }.joined(separator: "\n\n"), image: image))
                }
            }
        }
        return messages
    }

    private static func person(_ text: String, image: String?) -> JSON {
        guard let image else {
            return ["role": "user", "content": .string(text)]
        }
        return [
            "role": "user",
            "content": [
                ["type": "text", "text": .string(text)],
                ["type": "image_url", "image_url": ["url": .string("data:image/jpeg;base64," + image)]],
            ],
        ]
    }

    // MARK: - Failures

    static func failure(status: Int, headers: [String: String], body: String) -> EngineError {
        let parsed = try? JSON(parsing: body)
        let said = parsed?["error"]?["message"]?.string ?? parsed?["error"]?.string ?? String(body.trimmed.prefix(300))
        var message: String
        switch status {
        case 401: message = "The server did not accept the API key."
        case 404: message = "The server does not know that model or address."
        case 429: message = "The server is rate limiting this key."
        default: message = status >= 500 ? "The server failed (\(status))." : "The server refused the request (\(status))."
        }
        if !said.isEmpty {
            message += " " + said
        }
        return EngineError(
            message: message,
            status: status,
            retryable: status == 429 || status == 408 || status >= 500,
            retryAfter: headers["retry-after"].flatMap(Double.init)
        )
    }

    /// The models the server lists.
    static func models(base: URL, key: String) async throws -> [String] {
        var call = URLRequest(url: base.appendingPathComponent("models"))
        if !key.isEmpty {
            call.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        call.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: call)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw failure(status: status, headers: [:], body: String(decoding: data, as: UTF8.self))
        }
        return ((try JSON(parsing: data))["data"]?.array?.compactMap { $0["id"]?.string } ?? []).sorted()
    }
}

/// Puts a streamed chat completion back together.
struct ChatAssembler {
    private struct Slot {
        var id = ""
        var name = ""
        var arguments = ""
    }

    private var text = ""
    private var slots: [Slot] = []
    /// Which slot the server's index for a call stands for.
    private var positions: [Int: Int] = [:]
    private var finish: String?
    private var usage = EngineUsage()

    mutating func take(_ data: JSON) throws -> [EngineEvent] {
        if let error = data["error"], !error.isNull {
            throw EngineError(message: error["message"]?.string ?? error.string ?? "The server reported an error.")
        }
        if let counts = data["usage"], !counts.isNull {
            usage.input = counts["prompt_tokens"]?.int ?? usage.input
            usage.output = counts["completion_tokens"]?.int ?? usage.output
            usage.cached = counts["prompt_tokens_details"]?["cached_tokens"]?.int ?? usage.cached
        }
        guard let choice = data["choices"]?[0] else { return [] }
        if let reason = choice["finish_reason"]?.string {
            finish = reason
        }
        guard let delta = choice["delta"] else { return [] }
        var events: [EngineEvent] = []
        if let piece = delta["content"]?.string, !piece.isEmpty {
            text += piece
            events.append(.text(piece))
        } else if let thought = delta["reasoning"]?.string ?? delta["reasoning_content"]?.string, !thought.isEmpty {
            events.append(.thinking)
        }
        for call in delta["tool_calls"]?.array ?? [] {
            let index = call["index"]?.int ?? 0
            let id = call["id"]?.string ?? ""
            var position = positions[index]
            // Some servers give every call the same index. A new id there is a new call.
            if let known = position, !id.isEmpty, !slots[known].id.isEmpty, slots[known].id != id {
                position = nil
            }
            if position == nil {
                slots.append(Slot())
                position = slots.count - 1
                positions[index] = position
            }
            guard let position else { continue }
            if !id.isEmpty {
                slots[position].id = id
            }
            if let name = call["function"]?["name"]?.string, !name.isEmpty {
                slots[position].name = name
            }
            if let arguments = call["function"]?["arguments"] {
                // The protocol sends the arguments as text; a few servers send the object itself.
                slots[position].arguments += arguments.string ?? arguments.text
            }
        }
        return events
    }

    func reply() throws -> EngineReply {
        let calls = slots.filter { !$0.name.isEmpty }.map { slot -> ToolCall in
            let written = slot.arguments.trimmed
            var input: JSON = .object([])
            var problem: String?
            if !written.isEmpty {
                if let parsed = try? JSON(parsing: written), parsed.members != nil {
                    input = parsed
                } else {
                    problem = written
                }
            }
            let id = slot.id.isEmpty ? "call_" + UUID().uuidString.prefix(12).lowercased() : slot.id
            return ToolCall(id: id, name: slot.name, input: input, problem: problem)
        }
        let said = Self.withoutThinking(text).trimmed
        let ending: EngineReply.Ending
        if finish == "length" {
            ending = .cutShort
        } else if finish == "content_filter" {
            ending = .declined(nil)
        } else if !calls.isEmpty {
            ending = .wantsTools
        } else if finish == nil, said.isEmpty {
            throw EngineError(message: "The reply stopped before it was finished.", retryable: true)
        } else {
            ending = .finished
        }
        return EngineReply(text: said, calls: ending == .wantsTools ? calls : [], provider: nil, ending: ending, usage: usage)
    }

    /// Some local servers leave a model's thinking in its answer, between tags.
    static func withoutThinking(_ text: String) -> String {
        var rest = text[...]
        var kept = ""
        while let open = rest.range(of: "<think>") {
            kept += rest[..<open.lowerBound]
            guard let close = rest.range(of: "</think>", range: open.upperBound..<rest.endIndex) else {
                return kept
            }
            rest = rest[close.upperBound...]
        }
        return kept + rest
    }
}

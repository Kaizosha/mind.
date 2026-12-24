import Foundation

/// Claude, through the Messages API.
///
/// The history is only ever added to, and every reply goes back as the API gave it: the current models
/// sign their thinking against what came before it, and refuse a history that was edited.
struct AnthropicEngine: Engine {
    var key: String
    var model: String
    /// How hard the model thinks before each step: "low", "medium" or "high". Nil leaves it to the model's default.
    var effort: String?
    var base = URL(string: "https://api.anthropic.com")!
    var sees = true
    var transport: any HTTPTransport = LiveTransport()

    var name: String { model }

    static let version = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    /// The models whose declined requests the API can pass to another model within the same call.
    static let fallbackModels: Set<String> = [
        "claude-fable-5-2", "claude-fable-5-1", "claude-fable-5", "claude-mythos-5-2", "claude-mythos-5-1",
        "claude-opus-5-6", "claude-opus-5-5", "claude-opus-5", "claude-sonnet-5-6", "claude-sonnet-5-5",
    ]

    /// Anything else, such as a local server that speaks the same protocol, is sent only the plain fields.
    private var official: Bool { base.host == "api.anthropic.com" }

    private var fallsBack: Bool { official && Self.fallbackModels.contains(model) }

    /// The older models answer an effort with an error.
    static func takesEffort(_ model: String) -> Bool {
        !["claude-3", "haiku-4", "sonnet-4-5", "opus-4-1", "opus-4-0", "sonnet-4-0"].contains { model.contains($0) }
    }

    func reply(to request: EngineRequest, events: @escaping @Sendable (EngineEvent) -> Void) async throws -> EngineReply {
        let call = urlRequest(for: request)
        let model = model
        let transport = transport
        return try await Attempts.run { _, shown in
            do {
                let answer = try await transport.open(call)
                guard (200..<300).contains(answer.status) else {
                    throw Self.failure(status: answer.status, headers: answer.headers, body: await answer.text())
                }
                var parser = ServerEventParser()
                var assembler = AnthropicAssembler()
                for try await line in answer.lines {
                    if let event = parser.take(line) {
                        try Self.feed(event, to: &assembler, shown: shown, events: events)
                    }
                }
                if let event = parser.finish() {
                    try Self.feed(event, to: &assembler, shown: shown, events: events)
                }
                return try assembler.reply(askedFor: model)
            } catch {
                throw Attempts.failure(from: error)
            }
        }
    }

    /// Opens the connection the first request will go over. It asks only what the model is, which costs nothing.
    func warm() async {
        guard !key.isEmpty else { return }
        var call = URLRequest(url: base.appendingPathComponent("v1/models").appendingPathComponent(model))
        call.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
        call.setValue(key, forHTTPHeaderField: "x-api-key")
        call.timeoutInterval = 8
        if let answer = try? await transport.open(call) {
            _ = await answer.text(limit: 20_000)
        }
    }

    private static func feed(
        _ event: ServerEvent,
        to assembler: inout AnthropicAssembler,
        shown: @Sendable () -> Void,
        events: @Sendable (EngineEvent) -> Void
    ) throws {
        guard let data = try? JSON(parsing: event.data) else { return }
        for piece in try assembler.take(data) {
            if case .text = piece {
                shown()
            }
            events(piece)
        }
    }

    func urlRequest(for request: EngineRequest) -> URLRequest {
        var call = URLRequest(url: base.appendingPathComponent("v1/messages"))
        call.httpMethod = "POST"
        call.setValue("application/json", forHTTPHeaderField: "content-type")
        call.setValue(Self.version, forHTTPHeaderField: "anthropic-version")
        if !key.isEmpty {
            call.setValue(key, forHTTPHeaderField: "x-api-key")
        }
        if fallsBack {
            call.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        call.httpBody = body(for: request).data
        return call
    }

    func body(for request: EngineRequest) -> JSON {
        var members: [JSON.Member] = [
            .init("model", .string(model)),
            .init("max_tokens", official ? 64000 : 8192),
            .init("stream", true),
        ]
        if official {
            // A marker of its own on the system prompt: the part every step shares is read from the cache
            // whatever the conversation after it does.
            members.append(.init("system", [
                ["type": "text", "text": .string(request.system), "cache_control": ["type": "ephemeral"]],
            ]))
        } else {
            members.append(.init("system", .string(request.system)))
        }
        members.append(.init("tools", .array(request.tools.map { tool in
            ["name": .string(tool.name), "description": .string(tool.description), "input_schema": tool.parameters]
        })))
        members.append(.init("messages", .array(Self.messages(for: request.turns, images: sees))))
        if official {
            if let effort, Self.takesEffort(model) {
                members.append(.init("output_config", ["effort": .string(effort)]))
            }
            // The growing conversation is cached up to its newest block.
            members.append(.init("cache_control", ["type": "ephemeral"]))
            if fallsBack {
                members.append(.init("fallbacks", "default"))
            }
        }
        return .object(members)
    }

    // MARK: - Turns to messages

    static func messages(for turns: [Turn], images: Bool) -> [JSON] {
        var messages: [(role: String, content: [JSON])] = []
        func add(_ role: String, _ blocks: [JSON]) {
            // Two turns of the person's in a row, after a run that was stopped, go as one message.
            if role == "user", messages.last?.role == "user" {
                messages[messages.count - 1].content += blocks
            } else {
                messages.append((role, blocks))
            }
        }
        for turn in turns {
            switch turn {
            case .person(let text, let screen):
                add("user", [textBlock(text)] + screenBlocks(screen, images: images))
            case .model(let text, let calls, let provider):
                if let given = provider?.array, !given.isEmpty {
                    add("assistant", echo(given))
                } else {
                    var blocks: [JSON] = text.isEmpty ? [] : [textBlock(text)]
                    blocks += calls.map { call in
                        ["type": "tool_use", "id": .string(call.id), "name": .string(call.name), "input": call.input]
                    }
                    add("assistant", blocks.isEmpty ? [textBlock("(nothing)")] : blocks)
                }
            case .outcomes(let outcomes, let screen, let said):
                var blocks: [JSON] = []
                let shown = screenBlocks(screen, images: images)
                // The screen rides in the last result. A result that reports a failure may hold nothing but
                // text, so after one of those the screen follows the results instead.
                let rides = outcomes.last.map { !$0.failed } ?? false
                for (index, outcome) in outcomes.enumerated() {
                    var content = [textBlock(outcome.text)]
                    if rides, index == outcomes.count - 1 {
                        content += shown
                    }
                    blocks.append(.record(
                        ("type", "tool_result"),
                        ("tool_use_id", .string(outcome.id)),
                        ("content", .array(content)),
                        ("is_error", outcome.failed ? true : nil)
                    ))
                }
                if !rides {
                    blocks += shown
                }
                // What the person said meanwhile goes after the results as their own words, never inside one.
                if let said, !said.trimmed.isEmpty {
                    blocks.append(textBlock(said))
                }
                add("user", blocks)
            }
        }
        return messages.map { ["role": .string($0.role), "content": .array($0.content)] }
    }

    /// A reply's blocks, as they go back. When the server passed the turn to a fallback model, what the
    /// declined model thought and called before that point is left out, and the marker stays where it was.
    static func echo(_ blocks: [JSON]) -> [JSON] {
        let boundary = blocks.lastIndex { $0["type"]?.string == "fallback" }
        return blocks.enumerated().compactMap { index, block in
            let type = block["type"]?.string
            if let boundary, index < boundary, type != "text", type != "fallback" {
                return nil
            }
            if type == "text", block["text"]?.string?.isEmpty != false {
                return nil
            }
            return block.withoutNulls
        }
    }

    private static func textBlock(_ text: String) -> JSON {
        ["type": "text", "text": .string(text.isEmpty ? "Done." : text)]
    }

    private static func screenBlocks(_ screen: ScreenView?, images: Bool) -> [JSON] {
        guard let screen else { return [] }
        var blocks = [textBlock(screen.text)]
        if images, let image = screen.image {
            blocks.append([
                "type": "image",
                "source": ["type": "base64", "media_type": "image/jpeg", "data": .string(image)],
            ])
        }
        return blocks
    }

    // MARK: - Failures

    static func failure(status: Int, headers: [String: String], body: String) -> EngineError {
        let parsed = try? JSON(parsing: body)
        let said = parsed?["error"]?["message"]?.string ?? String(body.trimmed.prefix(300))
        let code = parsed?["error"]?["details"]?["error_code"]?.string
        var message: String
        switch status {
        case 401: message = "Claude did not accept the API key."
        case 403: message = "This API key may not use that."
        case 404: message = "Claude does not know that model or address."
        case 413: message = "The request was too large."
        case 429: message = code == "enforced_spend_limit_reached" ? "The account's spending limit is reached." : "Claude is rate limiting this key."
        case 529: message = "Claude is overloaded right now."
        default: message = status >= 500 ? "Claude's server failed (\(status))." : "Claude refused the request (\(status))."
        }
        if !said.isEmpty {
            message += " " + said
        }
        let retryable = (status == 429 && code != "enforced_spend_limit_reached") || status == 408 || status >= 500
        return EngineError(message: message, status: status, retryable: retryable, retryAfter: headers["retry-after"].flatMap(Double.init))
    }

    /// The models an account can use, newest first as the API lists them.
    static func models(key: String, base: URL = URL(string: "https://api.anthropic.com")!) async throws -> [String] {
        var call = URLRequest(url: base.appendingPathComponent("v1/models"))
        call.setValue(version, forHTTPHeaderField: "anthropic-version")
        call.setValue(key, forHTTPHeaderField: "x-api-key")
        call.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: call)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw failure(status: status, headers: [:], body: String(decoding: data, as: UTF8.self))
        }
        return (try JSON(parsing: data))["data"]?.array?.compactMap { $0["id"]?.string } ?? []
    }
}

/// Puts a streamed reply back together, block by block, exactly as it was sent.
struct AnthropicAssembler {
    private var blocks: [Int: JSON] = [:]
    /// What a tool call's input has come to so far, as text.
    private var inputs: [Int: String] = [:]
    private var unreadable: [Int: String] = [:]
    private var stop: String?
    private var category: String?
    private var usage = EngineUsage()
    private var servedBy: String?

    /// Takes one event of the stream and gives what there is to show for it.
    mutating func take(_ data: JSON) throws -> [EngineEvent] {
        switch data["type"]?.string {
        case "message_start":
            servedBy = data["message"]?["model"]?.string
            read(data["message"]?["usage"])
        case "content_block_start":
            guard let index = data["index"]?.int, let block = data["content_block"] else { break }
            blocks[index] = block
            let type = block["type"]?.string
            if type == "thinking" || type == "redacted_thinking" {
                return [.thinking]
            }
        case "content_block_delta":
            guard let index = data["index"]?.int, let delta = data["delta"], var block = blocks[index] else { break }
            switch delta["type"]?.string {
            case "text_delta":
                let piece = delta["text"]?.string ?? ""
                block.set("text", to: .string((block["text"]?.string ?? "") + piece))
                blocks[index] = block
                return piece.isEmpty ? [] : [.text(piece)]
            case "thinking_delta":
                block.set("thinking", to: .string((block["thinking"]?.string ?? "") + (delta["thinking"]?.string ?? "")))
                blocks[index] = block
            case "signature_delta":
                block.set("signature", to: .string((block["signature"]?.string ?? "") + (delta["signature"]?.string ?? "")))
                blocks[index] = block
            case "input_json_delta":
                inputs[index, default: ""] += delta["partial_json"]?.string ?? ""
            default:
                break
            }
        case "content_block_stop":
            guard let index = data["index"]?.int, var block = blocks[index], block["type"]?.string == "tool_use" else { break }
            let written = (inputs[index] ?? "").trimmed
            if !written.isEmpty {
                if let input = try? JSON(parsing: written), input.members != nil {
                    block.set("input", to: input)
                    blocks[index] = block
                } else {
                    unreadable[index] = written
                }
            }
        case "message_delta":
            if let reason = data["delta"]?["stop_reason"]?.string {
                stop = reason
            }
            if let named = data["delta"]?["stop_details"]?["category"]?.string {
                category = named
            }
            read(data["usage"])
        case "error":
            let kind = data["error"]?["type"]?.string ?? ""
            throw EngineError(
                message: data["error"]?["message"]?.string ?? "Claude reported an error.",
                retryable: ["overloaded_error", "api_error", "rate_limit_error", "timeout_error"].contains(kind)
            )
        default:
            break
        }
        return []
    }

    private mutating func read(_ counts: JSON?) {
        guard let counts else { return }
        if let fresh = counts["input_tokens"]?.int {
            usage.input = fresh + (counts["cache_creation_input_tokens"]?.int ?? 0) + (counts["cache_read_input_tokens"]?.int ?? 0)
        }
        if let cached = counts["cache_read_input_tokens"]?.int {
            usage.cached = cached
        }
        if let output = counts["output_tokens"]?.int {
            usage.output = output
        }
    }

    func reply(askedFor model: String) throws -> EngineReply {
        guard let stop else {
            throw EngineError(message: "Claude's reply stopped before it was finished.", retryable: true)
        }
        let order = blocks.keys.sorted()
        let content = order.compactMap { blocks[$0] }
        // Calls from before a fallback belong to the model that declined, and never ran.
        let boundary = content.lastIndex { $0["type"]?.string == "fallback" } ?? -1
        var text = ""
        var calls: [ToolCall] = []
        for (position, index) in order.enumerated() {
            guard let block = blocks[index] else { continue }
            switch block["type"]?.string {
            case "text":
                text += block["text"]?.string ?? ""
            case "tool_use" where position > boundary:
                calls.append(ToolCall(
                    id: block["id"]?.string ?? "",
                    name: block["name"]?.string ?? "",
                    input: block["input"]?.members == nil ? .object([]) : block["input"]!,
                    problem: unreadable[index]
                ))
            default:
                break
            }
        }
        let ending: EngineReply.Ending
        switch stop {
        case "tool_use": ending = calls.isEmpty ? .finished : .wantsTools
        case "end_turn", "stop_sequence", "pause_turn": ending = .finished
        case "refusal": ending = .declined(category)
        default: ending = .cutShort
        }
        // When a model declines partway through, the stream opened in its name. The marker says who went on.
        let answeredBy = boundary >= 0 ? content[boundary]["to"]?["model"]?.string ?? servedBy : servedBy
        return EngineReply(
            text: text.trimmed,
            calls: ending == .wantsTools ? calls : [],
            provider: .array(content),
            ending: ending,
            usage: usage,
            servedBy: answeredBy == model ? nil : answeredBy
        )
    }
}

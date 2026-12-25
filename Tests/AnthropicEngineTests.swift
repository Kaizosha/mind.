import Foundation
import Testing
@testable import mind

struct AnthropicEngineTests {
    static let toolReply = #"""
    event: message_start
    data: {"type":"message_start","message":{"id":"msg_1","type":"message","role":"assistant","model":"claude-opus-5-6","content":[],"stop_reason":null,"usage":{"input_tokens":12,"cache_read_input_tokens":900,"cache_creation_input_tokens":30,"output_tokens":1}}}

    event: content_block_start
    data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}

    event: ping
    data: {"type":"ping"}

    event: content_block_delta
    data: {"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"sig-abc"}}

    event: content_block_stop
    data: {"type":"content_block_stop","index":0}

    event: content_block_start
    data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"toolu_1","name":"tap","input":{}}}

    event: content_block_delta
    data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":""}}

    event: content_block_delta
    data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"y\": 300"}}

    event: content_block_delta
    data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":", \"x\": 201.0}"}}

    event: content_block_stop
    data: {"type":"content_block_stop","index":1}

    event: content_block_start
    data: {"type":"content_block_start","index":2,"content_block":{"type":"tool_use","id":"toolu_2","name":"wait","input":{}}}

    event: content_block_stop
    data: {"type":"content_block_stop","index":2}

    event: message_delta
    data: {"type":"message_delta","delta":{"stop_reason":"tool_use","stop_sequence":null},"usage":{"output_tokens":41}}

    event: message_stop
    data: {"type":"message_stop"}

    """#

    static func textReply(_ text: String, stop: String = "end_turn", details: String = "") -> String {
        let pieces = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var lines = [
            "event: message_start",
            #"data: {"type":"message_start","message":{"id":"msg_2","model":"claude-opus-5-6","usage":{"input_tokens":5,"output_tokens":1}}}"#,
            "",
            "event: content_block_start",
            #"data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}"#,
            "",
        ]
        for (index, piece) in pieces.enumerated() {
            let delta: JSON = ["type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": .string(index == 0 ? piece : " " + piece)]]
            lines += ["event: content_block_delta", "data: " + delta.text, ""]
        }
        lines += [
            "event: content_block_stop",
            #"data: {"type":"content_block_stop","index":0}"#,
            "",
            "event: message_delta",
            #"data: {"type":"message_delta","delta":{"stop_reason":"\#(stop)"\#(details)},"usage":{"output_tokens":9}}"#,
            "",
            "event: message_stop",
            #"data: {"type":"message_stop"}"#,
            "",
        ]
        return lines.joined(separator: "\n")
    }

    static func assemble(_ stream: String) throws -> EngineReply {
        var parser = ServerEventParser()
        var assembler = AnthropicAssembler()
        for line in stream.components(separatedBy: "\n") {
            if let event = parser.take(line.trimmingCharacters(in: .whitespaces)) {
                _ = try assembler.take(try JSON(parsing: event.data))
            }
        }
        return try assembler.reply(askedFor: "claude-opus-5-6")
    }

    static let request = EngineRequest(
        system: "You work a phone.",
        tools: Toolbox.specs(siri: false),
        turns: [.person("Open Settings", screen: nil)]
    )

    @Test func putsAToolReplyBackTogetherAsItWasSent() throws {
        let reply = try Self.assemble(Self.toolReply)
        #expect(reply.ending == .wantsTools)
        #expect(reply.text.isEmpty)
        #expect(reply.calls.map(\.name) == ["tap", "wait"])
        #expect(reply.calls[0].id == "toolu_1")
        #expect(reply.calls[0].input["x"]?.double == 201)
        #expect(reply.calls[1].input == .object([]))
        // The order of the members and the digits of the numbers are the model's own.
        #expect(reply.provider?[1]?.text == #"{"type":"tool_use","id":"toolu_1","name":"tap","input":{"y":300,"x":201.0}}"#)
        #expect(reply.provider?[0]?.text == #"{"type":"thinking","thinking":"","signature":"sig-abc"}"#)
        #expect(reply.usage == EngineUsage(input: 942, output: 41, cached: 900))
        #expect(reply.servedBy == nil)
    }

    @Test func readsATextReply() throws {
        let reply = try Self.assemble(Self.textReply("Wi-Fi is now off."))
        #expect(reply.ending == .finished)
        #expect(reply.text == "Wi-Fi is now off.")
        #expect(reply.calls.isEmpty)
    }

    @Test func aReplyCutShortRunsNothing() throws {
        let cut = Self.toolReply.replacingOccurrences(of: #""stop_reason":"tool_use""#, with: #""stop_reason":"max_tokens""#)
        let reply = try Self.assemble(cut)
        #expect(reply.ending == .cutShort)
        #expect(reply.calls.isEmpty)
    }

    @Test func aDeclineNamesItsReason() throws {
        let reply = try Self.assemble(Self.textReply("I can", stop: "refusal", details: #","stop_details":{"type":"refusal","category":"cyber"}"#))
        #expect(reply.ending == .declined("cyber"))
    }

    @Test func aStreamThatJustEndsIsAnError() {
        let unfinished = Self.toolReply.components(separatedBy: "event: message_delta")[0]
        #expect(throws: EngineError.self) { try Self.assemble(unfinished) }
    }

    @Test func anErrorEventIsThrown() {
        let stream = """
        event: error
        data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}

        """
        #expect(throws: EngineError(message: "Overloaded", retryable: true)) { try Self.assemble(stream) }
    }

    @Test func callsFromBeforeAFallbackAreNotRun() throws {
        let blocks: [JSON] = [
            ["type": "thinking", "thinking": "", "signature": "old"],
            ["type": "text", "text": "Let me"],
            ["type": "tool_use", "id": "toolu_old", "name": "tap", "input": ["element": 1]],
            ["type": "fallback", "from": ["model": "claude-opus-5-6"], "to": ["model": "claude-opus-5-5"]],
            ["type": "thinking", "thinking": "", "signature": "new"],
            ["type": "tool_use", "id": "toolu_new", "name": "tap", "input": ["element": 2]],
        ]
        var assembler = AnthropicAssembler()
        _ = try assembler.take(["type": "message_start", "message": ["model": "claude-opus-5-5"]])
        for (index, block) in blocks.enumerated() {
            _ = try assembler.take(["type": "content_block_start", "index": JSON(index), "content_block": block])
            _ = try assembler.take(["type": "content_block_stop", "index": JSON(index)])
        }
        _ = try assembler.take(["type": "message_delta", "delta": ["stop_reason": "tool_use"]])
        let reply = try assembler.reply(askedFor: "claude-opus-5-6")
        #expect(reply.calls.map(\.id) == ["toolu_new"])
        #expect(reply.servedBy == "claude-opus-5-5")

        // Going back, the declined model's thinking and calls are left out and the marker stays in place.
        let echoed = AnthropicEngine.echo(reply.provider?.array ?? [])
        #expect(echoed.map { $0["type"]?.string } == ["text", "fallback", "thinking", "tool_use"])
        #expect(echoed[3]["id"]?.string == "toolu_new")
    }

    @Test func aModelThatDeclinesPartwayIsNotNamedAsTheOneThatAnswered() throws {
        var assembler = AnthropicAssembler()
        // The stream opens in the name of the model that was asked.
        _ = try assembler.take(["type": "message_start", "message": ["model": "claude-opus-5-6"]])
        let blocks: [JSON] = [
            ["type": "text", "text": "Let me"],
            ["type": "fallback", "from": ["model": "claude-opus-5-6"], "to": ["model": "claude-opus-5-5"]],
            ["type": "text", "text": " look."],
        ]
        for (index, block) in blocks.enumerated() {
            _ = try assembler.take(["type": "content_block_start", "index": JSON(index), "content_block": block])
            _ = try assembler.take(["type": "content_block_stop", "index": JSON(index)])
        }
        _ = try assembler.take(["type": "message_delta", "delta": ["stop_reason": "end_turn"]])
        let reply = try assembler.reply(askedFor: "claude-opus-5-6")
        #expect(reply.servedBy == "claude-opus-5-5")
        #expect(reply.text == "Let me look.")
    }

    @Test func asksTheRealAPIWithCachingEffortAndFallback() throws {
        let engine = AnthropicEngine(key: "sk-test", model: "claude-opus-5-6", effort: "low")
        let call = engine.urlRequest(for: Self.request)
        #expect(call.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(call.value(forHTTPHeaderField: "x-api-key") == "sk-test")
        #expect(call.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(call.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")
        let body = try JSON(parsing: call.httpBody ?? Data())
        #expect(body["model"]?.string == "claude-opus-5-6")
        #expect(body["stream"] == true)
        #expect(body["max_tokens"]?.int == 64000)
        #expect(body["system"]?[0]?["cache_control"]?.text == #"{"type":"ephemeral"}"#)
        #expect(body["cache_control"]?.text == #"{"type":"ephemeral"}"#)
        #expect(body["output_config"]?.text == #"{"effort":"low"}"#)
        #expect(body["fallbacks"] == "default")
        #expect(body["tools"]?[0]?["input_schema"]?["type"] == "object")
        #expect(body["tools"]?[0]?["eager_input_streaming"] == nil)
        // Nothing these models refuse.
        #expect(body["temperature"] == nil)
        #expect(body["thinking"] == nil)
        #expect(body["tool_choice"] == nil)
    }

    @Test func theJobIsKeptForAnHourWhenItIsWorthIt() throws {
        var request = Self.request
        request.lasting = true
        let body = AnthropicEngine(key: "k", model: "claude-opus-5-6").body(for: request)
        // What is kept longer has to stand before what is not, and the job does.
        #expect(body["system"]?[0]?["cache_control"]?.text == #"{"type":"ephemeral","ttl":"1h"}"#)
        #expect(body["cache_control"]?.text == #"{"type":"ephemeral"}"#)
        let elsewhere = AnthropicEngine(key: "", model: "qwen3", base: URL(string: "http://127.0.0.1:11434")!)
        #expect(elsewhere.body(for: request)["system"] == "You work a phone.")
    }

    @Test func haikuGetsNoFallback() throws {
        let engine = AnthropicEngine(key: "k", model: "claude-haiku-5-5", effort: "low")
        let call = engine.urlRequest(for: Self.request)
        #expect(call.value(forHTTPHeaderField: "anthropic-beta") == nil)
        let body = try JSON(parsing: call.httpBody ?? Data())
        #expect(body["fallbacks"] == nil)
        #expect(body["output_config"]?["effort"] == "low")
    }

    @Test func anotherServerGetsOnlyThePlainFields() throws {
        let engine = AnthropicEngine(key: "", model: "qwen3", effort: "low", base: URL(string: "http://127.0.0.1:11434")!)
        let call = engine.urlRequest(for: Self.request)
        #expect(call.value(forHTTPHeaderField: "x-api-key") == nil)
        let body = try JSON(parsing: call.httpBody ?? Data())
        #expect(body["system"] == "You work a phone.")
        #expect(body["cache_control"] == nil)
        #expect(body["fallbacks"] == nil)
        #expect(body["output_config"] == nil)
    }

    @Test func writesTurnsAsMessages() {
        let screen = ScreenView(text: "Screen: Settings", image: "QUJD")
        let raw: JSON = [
            ["type": "thinking", "thinking": "", "signature": "s"],
            ["type": "tool_use", "id": "t1", "name": "tap", "input": ["y": 2, "x": 1]],
            ["type": "tool_use", "id": "t2", "name": "type", "input": ["text": "hi"]],
        ]
        let turns: [Turn] = [
            .person("Open Settings", screen: nil),
            .model(text: "", calls: [], provider: raw),
            .outcomes(
                [ToolOutcome(id: "t1", name: "tap", text: "Tapped.", failed: false), ToolOutcome(id: "t2", name: "type", text: "No field has focus.", failed: true)],
                screen: screen,
                said: "Actually, stop."
            ),
        ]
        let messages = AnthropicEngine.messages(for: turns, images: true)
        #expect(messages.count == 3)
        #expect(messages[0].text == #"{"role":"user","content":[{"type":"text","text":"Open Settings"}]}"#)
        // The reply goes back exactly as it came.
        #expect(messages[1]["content"] == raw)
        let results = messages[2]["content"]?.array ?? []
        #expect(results.count == 5)
        #expect(results[0].text == #"{"type":"tool_result","tool_use_id":"t1","content":[{"type":"text","text":"Tapped."}]}"#)
        // A result that reports a failure holds its words and nothing else. The API turns the whole request
        // away when a picture is inside one.
        #expect(results[1].text == #"{"type":"tool_result","tool_use_id":"t2","content":[{"type":"text","text":"No field has focus."}],"is_error":true}"#)
        // So the screen follows the results.
        #expect(results[2]["text"] == "Screen: Settings")
        #expect(results[3]["source"]?.text == #"{"type":"base64","media_type":"image/jpeg","data":"QUJD"}"#)
        // What the person said meanwhile is theirs, after the results and outside them.
        #expect(results[4].text == #"{"type":"text","text":"Actually, stop."}"#)
    }

    @Test func theScreenRidesInTheLastResultWhenThatDidNotFail() {
        let screen = ScreenView(text: "Screen: Settings", image: "QUJD")
        let turns: [Turn] = [
            .person("Open Settings", screen: nil),
            .model(text: "", calls: [ToolCall(id: "t1", name: "wait", input: ["seconds": 0]), ToolCall(id: "t2", name: "tap", input: ["element": 1])], provider: nil),
            .outcomes(
                [ToolOutcome(id: "t1", name: "wait", text: "No such thing.", failed: true), ToolOutcome(id: "t2", name: "tap", text: "Tapped.", failed: false)],
                screen: screen,
                said: nil
            ),
        ]
        let results = AnthropicEngine.messages(for: turns, images: true)[2]["content"]?.array ?? []
        #expect(results.count == 2)
        #expect(results[0]["content"]?.array?.count == 1)
        #expect(results[1]["is_error"] == nil)
        #expect(results[1]["content"]?[1]?["text"] == "Screen: Settings")
        #expect(results[1]["content"]?[2]?["type"] == "image")
    }

    @Test func leavesPicturesOutForAModelThatCannotSee() {
        let turns: [Turn] = [.person("Look", screen: ScreenView(text: "Screen: Home", image: "QUJD"))]
        let content = AnthropicEngine.messages(for: turns, images: false)[0]["content"]?.array ?? []
        #expect(content.map { $0["type"]?.string } == ["text", "text"])
    }

    @Test func twoTurnsOfThePersonsGoAsOneMessage() {
        let turns: [Turn] = [
            .person("Open Mail", screen: nil),
            .model(text: "", calls: [ToolCall(id: "t1", name: "open_app", input: ["name": "Mail"])], provider: nil),
            .outcomes([ToolOutcome(id: "t1", name: "open_app", text: "Stopped by the person.", failed: true)], screen: nil, said: nil),
            .person("Open Notes instead", screen: nil),
        ]
        let messages = AnthropicEngine.messages(for: turns, images: true)
        #expect(messages.map { $0["role"]?.string } == ["user", "assistant", "user"])
        #expect(messages[1]["content"]?[0]?.text == #"{"type":"tool_use","id":"t1","name":"open_app","input":{"name":"Mail"}}"#)
        #expect(messages[2]["content"]?.array?.count == 2)
    }

    @Test func repliesThroughTheTransportAndStreamsText() async throws {
        let transport = ScriptedTransport([.init(body: Self.textReply("All done here."))])
        let engine = AnthropicEngine(key: "k", model: "claude-opus-5-6", effort: "low", transport: transport)
        let heard = Heard()
        let reply = try await engine.reply(to: Self.request) { event in
            if case .text(let piece) = event {
                heard.add(piece)
            }
        }
        #expect(reply.text == "All done here.")
        #expect(heard.all == ["All", " done", " here."])
        #expect(transport.requests.count == 1)
    }

    @Test func asksAgainWhenTheServerIsOverloaded() async throws {
        let overloaded = #"{"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#
        let transport = ScriptedTransport([
            .init(status: 529, headers: ["retry-after": "0"], body: overloaded),
            .init(body: Self.textReply("Back.")),
        ])
        let engine = AnthropicEngine(key: "k", model: "claude-opus-5-6", transport: transport)
        let reply = try await engine.reply(to: Self.request) { _ in }
        #expect(reply.text == "Back.")
        #expect(transport.requests.count == 2)
    }

    @Test func aBadKeyIsNotAskedTwice() async {
        let transport = ScriptedTransport([
            .init(status: 401, body: #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#),
        ])
        let engine = AnthropicEngine(key: "bad", model: "claude-opus-5-6", transport: transport)
        await #expect(throws: EngineError.self) { try await engine.reply(to: Self.request) { _ in } }
        #expect(transport.requests.count == 1)
        let error = AnthropicEngine.failure(status: 401, headers: [:], body: #"{"error":{"message":"invalid x-api-key"}}"#)
        #expect(error.message == "Claude did not accept the API key. invalid x-api-key")
        #expect(!error.retryable)
    }
}

final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var pieces: [String] = []

    func add(_ piece: String) {
        lock.withLock { pieces.append(piece) }
    }

    var all: [String] {
        lock.withLock { pieces }
    }
}

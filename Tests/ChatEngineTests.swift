import Foundation
import Testing
@testable import mind

struct ChatEngineTests {
    static func assemble(_ chunks: [String]) throws -> EngineReply {
        var assembler = ChatAssembler()
        for chunk in chunks {
            _ = try assembler.take(try JSON(parsing: chunk))
        }
        return try assembler.reply()
    }

    @Test func joinsACallSentInPieces() throws {
        let reply = try Self.assemble([
            #"{"choices":[{"index":0,"delta":{"role":"assistant","content":null,"tool_calls":[{"index":0,"id":"call_a","type":"function","function":{"name":"tap","arguments":""}}]}}]}"#,
            #"{"choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\"elem"}}]}}]}"#,
            #"{"choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"function":{"arguments":"ent\": 4}"}}]}}]}"#,
            #"{"choices":[{"index":0,"delta":{"tool_calls":[{"index":1,"id":"call_b","type":"function","function":{"name":"wait","arguments":"{\"seconds\":1}"}}]}}]}"#,
            #"{"choices":[{"index":0,"delta":{},"finish_reason":"tool_calls"}]}"#,
            #"{"choices":[],"usage":{"prompt_tokens":100,"completion_tokens":20,"prompt_tokens_details":{"cached_tokens":64}}}"#,
        ])
        #expect(reply.ending == .wantsTools)
        #expect(reply.calls.map(\.id) == ["call_a", "call_b"])
        #expect(reply.calls[0].input["element"]?.int == 4)
        #expect(reply.calls[1].input["seconds"]?.int == 1)
        #expect(reply.usage == EngineUsage(input: 100, output: 20, cached: 64))
    }

    @Test func tellsCallsApartWhenTheServerNumbersThemAllZero() throws {
        let reply = try Self.assemble([
            #"{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_1","function":{"name":"open_app","arguments":"{\"name\":\"Settings\"}"}}]}}]}"#,
            #"{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"call_2","function":{"name":"wait","arguments":{"seconds":0}}}]}}]}"#,
            #"{"choices":[{"delta":{},"finish_reason":"stop"}]}"#,
        ])
        #expect(reply.calls.map(\.name) == ["open_app", "wait"])
        #expect(reply.calls[1].input["seconds"]?.int == 0)
        // Some servers say "stop" even when they asked for tools.
        #expect(reply.ending == .wantsTools)
    }

    @Test func readsTextAndDropsThinking() throws {
        let reply = try Self.assemble([
            #"{"choices":[{"delta":{"content":"<think>hm"}}]}"#,
            #"{"choices":[{"delta":{"content":"m</think>Done"}}]}"#,
            #"{"choices":[{"delta":{"reasoning":"quietly"}}]}"#,
            #"{"choices":[{"delta":{"content":" and dusted."},"finish_reason":"stop"}]}"#,
        ])
        #expect(reply.text == "Done and dusted.")
        #expect(reply.ending == .finished)
        #expect(ChatAssembler.withoutThinking("a<think>b") == "a")
    }

    @Test func unreadableArgumentsAreKeptAsAProblem() throws {
        let reply = try Self.assemble([
            #"{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"c","function":{"name":"tap","arguments":"{\"element\": "}}]},"finish_reason":"tool_calls"}]}"#,
        ])
        #expect(reply.calls[0].problem == #"{"element":"#)
        #expect(reply.calls[0].input == .object([]))
    }

    @Test func lengthAndFilterAndErrors() throws {
        #expect(try Self.assemble([#"{"choices":[{"delta":{"content":"par"},"finish_reason":"length"}]}"#]).ending == .cutShort)
        #expect(try Self.assemble([#"{"choices":[{"delta":{},"finish_reason":"content_filter"}]}"#]).ending == .declined(nil))
        #expect(throws: EngineError.self) { try Self.assemble([#"{"error":{"message":"model not found"}}"#]) }
        #expect(throws: EngineError.self) { try Self.assemble([]) }
    }

    @Test func writesTurnsAsMessagesAndLeavesOldScreensOut() {
        let turns: [Turn] = [
            .person("Turn on dark mode", screen: ScreenView(text: "Screen: one", image: "AAA")),
            .model(text: "", calls: [ToolCall(id: "c1", name: "open_app", input: ["name": "Settings"])], provider: nil),
            .outcomes([ToolOutcome(id: "c1", name: "open_app", text: "Opened Settings.", failed: false)], screen: ScreenView(text: "Screen: two", image: "BBB"), said: nil),
            .model(text: "Going on", calls: [ToolCall(id: "c2", name: "tap", input: ["element": 3])], provider: nil),
            .outcomes([ToolOutcome(id: "c2", name: "tap", text: "Tapped.", failed: false)], screen: ScreenView(text: "Screen: three", image: "CCC"), said: "Hurry"),
        ]
        let messages = ChatEngine.messages(system: "sys", turns: turns, images: true, screensKept: 2)
        #expect(messages.map { $0["role"]?.string } == ["system", "user", "assistant", "tool", "assistant", "tool", "user"])
        // The oldest screen is gone, the middle one is text only, and the newest has its picture.
        #expect(messages[1]["content"] == "Turn on dark mode")
        #expect(messages[3]["content"] == "Opened Settings.\n\nScreen: two")
        #expect(messages[2]["tool_calls"]?[0]?["function"]?.text == #"{"name":"open_app","arguments":"{\"name\":\"Settings\"}"}"#)
        #expect(messages[5]["content"] == "Tapped.\n\nScreen: three")
        #expect(messages[5]["tool_call_id"] == "c2")
        #expect(messages[6]["content"]?[0]?["text"] == "Hurry\n\nThis is the screen now.")
        #expect(messages[6]["content"]?[1]?["image_url"]?["url"] == "data:image/jpeg;base64,CCC")

        let blind = ChatEngine.messages(system: "sys", turns: turns, images: false, screensKept: 1)
        #expect(blind[3]["content"] == "Opened Settings.\n\n(The screen at this point is left out. A newer one follows.)")
        #expect(blind[6]["content"] == "Hurry")
    }

    @Test func asksTheServerInItsOwnShape() throws {
        let request = EngineRequest(system: "sys", tools: Toolbox.specs(siri: false), turns: [.person("Hi", screen: nil)])
        let local = ChatEngine(base: URL(string: "http://127.0.0.1:11434/v1")!, key: "", model: "qwen3:0.6b")
        let call = local.urlRequest(for: request)
        #expect(call.url?.absoluteString == "http://127.0.0.1:11434/v1/chat/completions")
        #expect(call.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try JSON(parsing: call.httpBody ?? Data())
        #expect(body["tools"]?[0]?["type"] == "function")
        #expect(body["tools"]?[0]?["function"]?["name"] == "tap")
        #expect(body["stream"] == true)
        #expect(body["stream_options"] == nil)
        #expect(body["reasoning_effort"] == nil)

        let hosted = ChatEngine(base: URL(string: "https://api.openai.com/v1")!, key: "sk", model: "m", effort: "low")
        let hostedCall = hosted.urlRequest(for: request)
        #expect(hostedCall.value(forHTTPHeaderField: "Authorization") == "Bearer sk")
        let hostedBody = try JSON(parsing: hostedCall.httpBody ?? Data())
        #expect(hostedBody["stream_options"]?["include_usage"] == true)
        #expect(hostedBody["reasoning_effort"] == "low")
    }

    @Test func repliesThroughTheTransport() async throws {
        let stream = [
            #"data: {"choices":[{"delta":{"content":"Hello"}}]}"#, "",
            #"data: {"choices":[{"delta":{"content":" there"},"finish_reason":"stop"}]}"#, "",
            "data: [DONE]", "",
        ].joined(separator: "\n")
        let transport = ScriptedTransport([.init(body: stream)])
        let engine = ChatEngine(base: URL(string: "http://localhost/v1")!, key: "", model: "m", transport: transport)
        let reply = try await engine.reply(to: EngineRequest(system: "s", tools: [], turns: [.person("Hi", screen: nil)])) { _ in }
        #expect(reply.text == "Hello there")
        #expect(try transport.body(0)["tools"] == nil)
    }

    @Test func aTaskOutlastsALostNetwork() async throws {
        let transport = ScriptedTransport([
            .init(lost: .networkConnectionLost, body: #"data: {"choices":[{"delta":{"content":"Hel"}}]}"# + "\n\n"),
            .init(lost: .notConnectedToInternet, body: ""),
            .init(body: #"data: {"choices":[{"delta":{"content":"Hello"},"finish_reason":"stop"}]}"# + "\n\n"),
        ])
        let engine = ChatEngine(base: URL(string: "https://example.com/v1")!, key: "", model: "m", transport: transport)
        let told = Heard()
        let reply = try await engine.reply(to: EngineRequest(system: "s", tools: [], turns: [.person("Hi", screen: nil)])) { told.add("\($0)") }
        #expect(reply.text == "Hello")
        #expect(told.all == ["thinking", "text(\"Hel\")", "again(offline: false)", "again(offline: true)", "thinking", "text(\"Hello\")"])
    }

    @Test func whatHadComeOfAReplyThatIsCalledOffIsNotTakenForAllOfIt() async {
        let call = #"data: {"choices":[{"delta":{"content":"On it.","tool_calls":[{"index":0,"id":"c1","function":{"name":"tap","arguments":"{}"}}]}}]}"#
        let engine = ChatEngine(base: URL(string: "https://example.com/v1")!, key: "", model: "m", transport: ScriptedTransport([.init(ends: false, body: call + "\n\n")]))
        let (shown, show) = AsyncStream<Void>.makeStream()
        let asking = Task {
            try await engine.reply(to: EngineRequest(system: "s", tools: [], turns: [.person("Hi", screen: nil)])) { event in
                if case .text = event { show.yield() }
            }
        }
        for await _ in shown { break }
        asking.cancel()
        await #expect(throws: CancellationError.self) { try await asking.value }
    }

    @Test func theNetworkIsNotWaitedForForever() async {
        let offline = EngineError(message: "Offline.", retryable: true, offline: true)
        await #expect(throws: offline) {
            try await Attempts.run(patience: .zero, events: { _ in }) { () -> Int in throw offline }
        }
    }

    @Test func aServerOnTheSameNetworkThatCannotBeReachedIsNamed() {
        let nearby = URLError(.notConnectedToInternet, userInfo: [NSURLErrorFailingURLErrorKey: URL(string: "http://10.0.0.5:11434/v1/chat/completions")!])
        let message = (Attempts.failure(from: nearby) as? EngineError)?.message ?? ""
        #expect(message.hasPrefix("mind. could not reach 10.0.0.5."))
        #expect(message.contains("Local Network"))
        #expect((Attempts.failure(from: nearby) as? EngineError)?.retryable == true)
        // It may be iOS that keeps mind. from it, so it is not waited for as the network is.
        #expect((Attempts.failure(from: nearby) as? EngineError)?.offline == false)

        let hosted = URLError(.notConnectedToInternet, userInfo: [NSURLErrorFailingURLErrorKey: URL(string: "https://api.openai.com/v1/chat/completions")!])
        #expect((Attempts.failure(from: hosted) as? EngineError)?.message == hosted.localizedDescription)
        #expect((Attempts.failure(from: hosted) as? EngineError)?.offline == true)

        let refused = URLError(.badServerResponse, userInfo: [NSURLErrorFailingURLErrorKey: URL(string: "http://10.0.0.5:11434/v1/chat/completions")!])
        #expect((Attempts.failure(from: refused) as? EngineError)?.message == refused.localizedDescription)
    }

    @Test func tellsNearbyServersFromTheRest() {
        for host in ["10.0.0.5", "192.168.1.20", "172.16.4.1", "172.31.255.1", "169.254.10.2", "studio.local", "Studio.LOCAL", "mac-mini", "fe80::1c2a", "[fd12:3456::1]"] {
            #expect(Attempts.isNearby(host), "\(host)")
        }
        for host in ["127.0.0.1", "localhost", "::1", "api.openai.com", "8.8.8.8", "172.32.0.1", "192.169.0.1", "11.0.0.1", "2606:4700::1111", ""] {
            #expect(!Attempts.isNearby(host), "\(host)")
        }
    }

    @Test func anOllamaStyleErrorIsRead() {
        let error = ChatEngine.failure(status: 404, headers: [:], body: #"{"error":"model 'x' not found"}"#)
        #expect(error.message == "The server does not know that model or address. model 'x' not found")
    }
}

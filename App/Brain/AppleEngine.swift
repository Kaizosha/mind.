import Foundation
import FoundationModels

/// The model Apple Intelligence keeps on the iPhone itself.
///
/// It needs no key and no network, costs nothing, and nothing it is shown leaves the phone. It is also far
/// smaller than the models a server runs. AppleBrief is how the work is cut to its size.
struct AppleEngine: Engine {
    init() {}

    var name: String { "Apple Intelligence, on this \(Device.name)" }
    var sees: Bool { false }

    /// Why the model cannot be used right now, in words for the person. Nil when it can.
    static var trouble: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            if reason == .deviceNotEligible {
                return "This \(Device.name) cannot run Apple Intelligence, so Apple’s model is not there to use. Choose another model in Preferences."
            }
            if reason == .appleIntelligenceNotEnabled {
                return "Apple Intelligence is switched off. Turn it on in the Settings app, under Apple Intelligence & Siri, or choose another model in Preferences."
            }
            if reason == .modelNotReady {
                return "Apple Intelligence is still getting its model ready on this \(Device.name). Try again in a little while."
            }
            return "Apple Intelligence is not available right now."
        }
    }

    func reply(to request: EngineRequest, events: @escaping @Sendable (EngineEvent) -> Void) async throws -> EngineReply {
        if let trouble = Self.trouble {
            throw EngineError(message: trouble)
        }
        let model = SystemLanguageModel.default
        var room = model.contextSize
        var lastError: Error?
        // Asked again with less of the screen when the first asking did not fit.
        for _ in 0..<2 {
            let brief = AppleBrief.make(from: request, room: room)
            do {
                return try await ask(model, brief, turn: request.turns.count)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                let said = "\(error)".lowercased()
                if said.contains("contextsize") || said.contains("contextwindow") {
                    room /= 2
                    continue
                }
                if said.contains("guardrail") || said.contains("refusal") {
                    return EngineReply(text: "", calls: [], provider: nil, ending: .declined("Apple's safety filter stopped it"))
                }
                break
            }
        }
        throw EngineError(message: "Apple Intelligence could not answer. " + (lastError?.localizedDescription ?? ""))
    }

    private func ask(_ model: SystemLanguageModel, _ brief: AppleBrief, turn: Int) async throws -> EngineReply {
        if let finished = brief.finished {
            // Plainly done: there is nothing to decide, and a small model asked anyway may find something to do.
            return EngineReply(text: finished, calls: [], provider: nil, ending: .finished)
        }
        var usage = EngineUsage()
        func spend(_ more: EngineUsage) {
            usage.input += more.input
            usage.output += more.output
            usage.cached += more.cached
        }
        var decided: JSON = [:]
        var objection = brief.circling
        if objection == nil {
            let (chosen, cost) = try await generate(model, brief)
            spend(cost)
            if let said = brief.reading(in: chosen) {
                // Asked to find something out, it reached for the line that says it. That line is the answer.
                var reply = EngineReply(text: said, calls: [], provider: nil, ending: .finished)
                reply.usage = usage
                return reply
            }
            decided = chosen
            objection = brief.objection(to: chosen)
        }
        if let objection {
            // It is going round in circles, or reached for a step that would undo the work or was never
            // asked for. It is asked instead for the words to say how things stand.
            var closing = brief
            closing.moves = [.answer]
            closing.prompt += "\nDo not take another step: \(objection). Tell the person how things stand, and give them what they asked for if the screen shows it."
            let (words, cost) = try await generate(model, closing)
            spend(cost)
            decided = words
        }
        var reply = AppleBrief.reply(from: decided, turn: turn)
        reply.usage = usage
        return reply
    }

    private func generate(_ model: SystemLanguageModel, _ brief: AppleBrief) async throws -> (JSON, EngineUsage) {
        try await generate(model, instructions: brief.instructions, prompt: brief.prompt, schema: try Self.schema(for: brief), limit: 260)
    }

    private func generate(
        _ model: SystemLanguageModel, instructions: String, prompt: String, schema: GenerationSchema, limit: Int
    ) async throws -> (JSON, EngineUsage) {
        let session = LanguageModelSession(model: model, instructions: instructions)
        let response = try await session.respond(
            to: prompt,
            schema: schema,
            options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: limit)
        )
        var usage = EngineUsage()
        if #available(iOS 27.0, macOS 27.0, *) {
            usage = EngineUsage(
                input: response.usage.input.totalTokenCount,
                output: response.usage.output.totalTokenCount,
                cached: response.usage.input.cachedTokenCount
            )
        }
        return (try JSON(parsing: response.content.jsonString), usage)
    }

    /// Gets the model into memory, so the first step does not wait for that.
    func warm() async {
        guard Self.trouble == nil else { return }
        LanguageModelSession(model: SystemLanguageModel.default, instructions: AppleBrief.instructions).prewarm()
    }

    /// The shape an answer must have: one of the moves this screen allows.
    static func schema(for brief: AppleBrief) throws -> GenerationSchema {
        func text(_ name: String, _ about: String) -> DynamicGenerationSchema.Property {
            .init(name: name, description: about, schema: DynamicGenerationSchema(type: String.self))
        }
        func one(of values: [String], called name: String) -> DynamicGenerationSchema {
            DynamicGenerationSchema(name: name, anyOf: values)
        }
        let item = DynamicGenerationSchema(type: Int.self, guides: [.range(1...max(brief.items, 1))])
        let choices = brief.moves.map { move -> DynamicGenerationSchema in
            var properties: [DynamicGenerationSchema.Property] = [
                .init(name: "tool", schema: one(of: [move.rawValue], called: move.rawValue + "_tool")),
            ]
            switch move {
            case .tap:
                properties.append(.init(name: "element", description: "The item's number in the list", schema: item))
            case .tapMany:
                properties.append(.init(
                    name: "elements", description: "The keys' numbers, in the order to press them",
                    schema: DynamicGenerationSchema(arrayOf: item, minimumElements: 2, maximumElements: 24)
                ))
            case .type:
                properties.append(text("text", "What to type"))
                properties.append(.init(
                    name: "enter", description: "true to press return afterwards, which starts a search or sends a form",
                    schema: DynamicGenerationSchema(type: Bool.self)
                ))
            case .press:
                properties.append(.init(name: "key", schema: one(of: ["return", "delete"], called: "key_name")))
            case .scroll:
                properties.append(.init(name: "direction", description: "Where to look", schema: one(of: ["down", "up"], called: "direction_name")))
            case .openApp:
                properties.append(text("name", "The app's name, as on the Home Screen"))
            case .openURL:
                properties.append(text("url", "The address, starting with https://"))
            case .wait:
                break
            case .answer:
                properties.append(text("text", "What to say to the person"))
            }
            return DynamicGenerationSchema(name: move.rawValue, description: move.purpose, properties: properties)
        }
        let next = DynamicGenerationSchema.Property(name: "next", description: "The one next step", schema: DynamicGenerationSchema(name: "Step", anyOf: choices))
        return try GenerationSchema(root: DynamicGenerationSchema(name: "Turn", properties: [next]), dependencies: [])
    }
}

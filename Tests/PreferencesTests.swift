import Testing
@testable import mind

@MainActor
struct ModelNameTests {
    @Test func aClaudeModelIsNamedAsPeopleWriteIt() {
        #expect(Preferences.title(ofClaude: "claude-opus-5-6") == "Claude Opus 5.6")
        #expect(Preferences.title(ofClaude: "claude-sonnet-5-6") == "Claude Sonnet 5.6")
        #expect(Preferences.title(ofClaude: "claude-haiku-5-5") == "Claude Haiku 5.5")
        #expect(Preferences.title(ofClaude: "claude-fable-5-2") == "Claude Fable 5.2")
        #expect(Preferences.title(ofClaude: "claude-opus-5") == "Claude Opus 5")
    }

    @Test func aNameMadeAnotherWayIsLeftAsItIs() {
        #expect(Preferences.title(ofClaude: "claude-opus-4-20250514") == "claude-opus-4-20250514")
        #expect(Preferences.title(ofClaude: "claude-3-5-sonnet-latest") == "claude-3-5-sonnet-latest")
        #expect(Preferences.title(ofClaude: "my-own-model") == "my-own-model")
        #expect(Preferences.title(ofClaude: "claude") == "claude")
        #expect(Preferences.title(ofClaude: "") == "")
    }
}

import Testing
@testable import mind

@MainActor
struct ModelNameTests {
    @Test func aClaudeModelIsNamedAsPeopleWriteIt() {
        #expect(Preferences.title(ofClaude: "claude-opus-5-6") == "Claude Opus 5.6")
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

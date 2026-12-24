import AVFAudio
import Foundation
import Speech
import Testing
@testable import mind

/// What mind. takes before it can be asked anything: what counts as ready, what Setup stops, and the hooks
/// that keep a check clear of it.
@MainActor
struct ReadinessTests {
    private func choices(_ overrides: [String: String] = [:]) -> Preferences {
        Preferences(store: PreferencesTests.fresh(), overrides: overrides)
    }

    @Test func claudeTakesAKey() {
        let preferences = choices()
        #expect(preferences.modelReadiness(hasKey: { _ in false }) == .needsKey)
        #expect(preferences.modelReadiness(hasKey: { $0 == .claude }) == .ready)
        // A key for something else is not a key for Claude.
        #expect(preferences.modelReadiness(hasKey: { $0 == .compatible }) == .needsKey)
    }

    @Test func aServerTakesAnAddressAndAName() {
        let preferences = choices(["provider": "compatible"])
        // The address it begins with is one; no model on it is named yet.
        #expect(preferences.modelReadiness(hasKey: { _ in false }) == .needsName)
        preferences.compatibleModel = "  "
        #expect(preferences.modelReadiness(hasKey: { _ in false }) == .needsName)
        preferences.compatibleModel = "qwen3"
        // A server need not take a key.
        #expect(preferences.modelReadiness(hasKey: { _ in false }) == .ready)
        preferences.compatibleBase = "nowhere"
        #expect(preferences.modelReadiness(hasKey: { _ in true }) == .needsAddress)
        preferences.compatibleBase = "  http://192.168.1.20:11434/v1 "
        #expect(preferences.modelReadiness(hasKey: { _ in false }) == .ready)
    }

    @Test func theModelOnTheDeviceIsReadyWhenAppleSaysSo() {
        let preferences = choices(["provider": "apple"])
        #expect(preferences.modelReadiness(hasKey: { _ in false }, apple: { nil }) == .ready)
        #expect(preferences.modelReadiness(hasKey: { _ in true }, apple: { "It is switched off." }) == .unavailable("It is switched off."))
    }

    /// Apple's model is asked after only when it is the one chosen: asking is not free.
    @Test func appleIsNotAskedAboutAnotherModel() {
        var asked = 0
        let apple: () -> String? = {
            asked += 1
            return "not there"
        }
        #expect(choices().modelReadiness(hasKey: { _ in true }, apple: apple) == .ready)
        #expect(choices(["provider": "compatible"]).modelReadiness(hasKey: { _ in true }, apple: apple) == .needsName)
        #expect(asked == 0)
    }

    /// Asked all the same, the conversation says what Setup reads, and where to put it right.
    @Test func theConversationSaysWhatIsMissing() throws {
        func said(_ preferences: Preferences) -> String? {
            do {
                _ = try preferences.engine { _ in "" }
                return nil
            } catch {
                return error.localizedDescription
            }
        }
        let claude = choices()
        #expect(said(claude) == Readiness.Model.needsKey.trouble)
        #expect(said(claude)?.contains("needs a Claude API key") == true)
        let server = choices(["provider": "compatible", "compatibleBase": "nowhere"])
        #expect(said(server) == Readiness.Model.needsAddress.trouble)
        #expect(said(server)?.contains("not a web address") == true)
        server.compatibleBase = "http://127.0.0.1:9/v1"
        #expect(said(server) == Readiness.Model.needsName.trouble)
        server.compatibleModel = "qwen3"
        #expect(said(server) == nil)
        #expect(Readiness.Model.ready.trouble == nil)
        #expect(Readiness.Model.unavailable("It is switched off.").trouble == "It is switched off.")
    }

    @Test func theMicrophoneIsAsIOSSaysItIs() {
        typealias Voice = Readiness.Voice
        #expect(Voice(speech: .authorized, microphone: .granted) == .allowed)
        #expect(Voice(speech: .notDetermined, microphone: .undetermined) == .unasked)
        // iOS asks about one and then the other, so one alone is not yet both.
        #expect(Voice(speech: .authorized, microphone: .undetermined) == .unasked)
        #expect(Voice(speech: .notDetermined, microphone: .granted) == .unasked)
        #expect(Voice(speech: .denied, microphone: .granted) == .refused)
        #expect(Voice(speech: .restricted, microphone: .granted) == .refused)
        #expect(Voice(speech: .authorized, microphone: .denied) == .refused)
        #expect(Voice(speech: .denied, microphone: .undetermined) == .refused)
    }

    /// A run that opens no microphone has none to ask for, and one that acts listening out needs no leave.
    @Test func aCheckHasItsOwnMicrophone() {
        typealias Voice = Readiness.Voice
        #expect(Voice(speech: .authorized, microphone: .granted, opens: false) == .off)
        #expect(Voice(speech: .denied, microphone: .denied, opens: false, pretends: true) == .off)
        #expect(Voice(speech: .denied, microphone: .denied, pretends: true) == .allowed)
        #expect(Voice(speech: .notDetermined, microphone: .undetermined, pretends: true) == .allowed)
    }

    @Test func nothingIsAskedWithoutAModel() {
        for model in [Readiness.Model.needsKey, .needsAddress, .needsName, .unavailable("no")] {
            for voice in [Readiness.Voice.allowed, .unasked, .refused, .off] {
                let state = Readiness(model: model, voice: voice)
                #expect(state.stops(.speak))
                #expect(state.stops(.type))
            }
        }
    }

    /// With a model, typing is never stopped. Speaking is stopped only by a refusal, which another tap
    /// cannot undo. A microphone that iOS has not asked about is opened, which is what asks.
    @Test func speakingIsStoppedOnlyByARefusal() {
        for voice in [Readiness.Voice.allowed, .unasked, .refused, .off] {
            let state = Readiness(model: .ready, voice: voice)
            #expect(!state.stops(.type))
            #expect(state.stops(.speak) == (voice == .refused))
        }
    }

    /// Until it has been seen, Setup comes whatever is ready. A run that was told about Setup does as it
    /// was told, the first time too.
    @Test func setupComesFirstTheFirstTimeAndWhenTold() {
        let ready = Readiness(model: .ready, voice: .allowed)
        let lacking = Readiness(model: .needsKey, voice: .allowed)
        #expect(!ready.setsUpFirst(for: .speak))
        #expect(ready.setsUpFirst(for: .speak, first: true))
        #expect(lacking.setsUpFirst(for: .type))
        #expect(ready.setsUpFirst(for: .type, told: true))
        #expect(!lacking.setsUpFirst(for: .speak, told: false))
        #expect(!ready.setsUpFirst(for: .speak, first: true, told: false))
    }

    @Test func itSaysHowItStands() {
        #expect(Readiness(model: .ready, voice: .allowed).summary == "Ready")
        #expect(Readiness(model: .ready, voice: .unasked).summary == "Ready")
        #expect(Readiness(model: .ready, voice: .off).summary == "Ready")
        #expect(Readiness(model: .ready, voice: .refused).summary == "Ready to Type")
        #expect(Readiness(model: .needsKey, voice: .allowed).summary == "Needs an API Key")
        #expect(Readiness(model: .needsAddress, voice: .refused).summary == "Needs a Server Address")
        #expect(Readiness(model: .needsName, voice: .allowed).summary == "Needs a Model Name")
        #expect(Readiness(model: .unavailable("no"), voice: .allowed).summary == "Apple Intelligence Is Not Ready")
        for voice in [Readiness.Voice.allowed, .unasked, .refused, .off] {
            #expect(!voice.title.isEmpty)
        }
    }

    @Test func aRunIsToldAboutSetupAndItsChoices() {
        #expect(Launch(environment: [:]).setup == nil)
        #expect(Launch(environment: ["MIND_SETUP": "1"]).setup == true)
        #expect(Launch(environment: ["MIND_SETUP": "0"]).setup == false)
        #expect(Launch(environment: ["MIND_SETUP": ""]).setup == nil)
        #expect(Launch(environment: ["MIND_SETUP": "yes"]).setup == nil)
        #expect(!Launch(environment: [:]).forgetsChoices)
        #expect(Launch(environment: ["MIND_CHOICES": "none"]).forgetsChoices)
        #expect(!Launch(environment: ["MIND_CHOICES": "all"]).forgetsChoices)
    }

    /// With no Pilot the model is told how it is started in the build at hand, and passes that on. A build
    /// that cannot open the Pilot's app sends nobody to a button it does not have.
    @Test func theModelIsToldHowThePilotIsStartedHere() {
        let byThePerson = Agent.handless(.person)
        #expect(byThePerson.hasPrefix("Screen: it cannot be read, because the Pilot is not running"))
        #expect(byThePerson.contains("opening mindPilot-Runner from the Home Screen"))
        #expect(byThePerson.contains("needs their Mac once"))
        #expect(!byThePerson.contains("Start the Pilot"))
        #expect(!byThePerson.contains("under The Pilot"))

        let byItself = Agent.handless(.mind)
        #expect(byItself.contains("Start the Pilot, in Preferences under The Pilot"))
        #expect(!byItself.contains("Home Screen"))

        let fromTheMac = Agent.handless(.mac)
        #expect(fromTheMac.contains("Scripts/pilot start"))
        #expect(!fromTheMac.contains("Home Screen"))
        // The tests run in a simulator, where the Mac holds the Pilot up.
        #expect(PilotStarter.way == .mac)
        #expect(Agent.handless() == fromTheMac)
    }

    /// Setup is owed until it has been on the screen: on a new install, and after an update for whoever
    /// passed Start before there was a Setup. A run that was told about Setup leaves nothing behind.
    @Test func setupIsOwedUntilItHasBeenSeen() {
        let plain = Launch(environment: [:])
        let store = PreferencesTests.fresh()
        #expect(Startup.owesSetup(plain, store: store))
        Startup.sawSetup(Launch(environment: ["MIND_SETUP": "1"]), store: store)
        Startup.sawSetup(Launch(environment: ["MIND_SETUP": "0"]), store: store)
        #expect(Startup.owesSetup(plain, store: store))
        Startup.sawSetup(plain, store: store)
        #expect(!Startup.owesSetup(plain, store: store))

        let updated = PreferencesTests.fresh()
        Startup.passStart(plain, version: "1.0", store: updated)
        #expect(!Startup.showsStart(plain, store: updated))
        #expect(Startup.owesSetup(plain, store: updated))
    }

    /// The choices of a run that forgets them are kept apart from a person's, and begin as a new install's.
    @Test func aRunThatForgetsItsChoicesKeepsThemApart() {
        #expect(Preferences.scratch !== UserDefaults.standard)
        let preferences = Preferences(store: Preferences.scratch)
        #expect(preferences.provider == .claude)
        #expect(preferences.compatibleModel.isEmpty)
    }
}

/// Setup as a sheet above Home: what waits for it is done when the person goes on, and dropped when they
/// close it.
@MainActor
struct SetupStageTests {
    @Test func goingOnDoesWhatWaited() {
        let stage = Stage()
        var done = 0
        stage.setUp { done += 1 }
        #expect(stage.sheet == .setup)
        #expect(done == 0)
        stage.confirmSetup()
        #expect(done == 1)
        // Nothing else came up, so Setup closes.
        #expect(stage.sheet == nil)
        stage.setupClosed()
        #expect(stage.sheet == nil)
        // Once only.
        stage.confirmSetup()
        #expect(done == 1)
    }

    /// What waited brings the conversation up: Setup closes first, and the conversation follows it.
    @Test func setupGivesWayToTheConversation() {
        let stage = Stage()
        stage.setUp { stage.show(.session) }
        stage.confirmSetup()
        #expect(stage.sheet == nil)
        stage.setupClosed()
        #expect(stage.sheet == .session)
    }

    @Test func closingItDropsWhatWaited() {
        let stage = Stage()
        var done = 0
        stage.setUp { done += 1 }
        // Closed by its own button or by a swipe: the sheet is cleared, and then it says it has gone.
        stage.sheet = nil
        stage.setupClosed()
        #expect(done == 0)
        stage.confirmSetup()
        #expect(done == 0)
        #expect(stage.sheet == nil)
    }

    /// Setup asked for while another sheet is up waits for that sheet to go.
    @Test func setupWaitsForTheSheetThatIsUp() {
        let stage = Stage()
        stage.show(.preferences)
        var done = 0
        stage.setUp { done += 1 }
        #expect(stage.sheet == nil)
        stage.closed()
        #expect(stage.sheet == .setup)
        stage.confirmSetup()
        #expect(done == 1)
    }
}

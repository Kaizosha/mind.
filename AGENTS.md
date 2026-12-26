# mind.

mind. is a Kaizōsha app built on InterfaceKit. Before adding or changing any screen, read AGENTS.md in the kit (https://github.com/Kaizosha/InterfaceKit/blob/main/AGENTS.md, checked out beside this repository at `../InterfaceKit`) and follow it. If the kit lacks something a screen needs, add it to the kit, release the kit, and raise `kitVersion` in app.json.

It is an agent that works the iPhone it is on: the app listens and thinks, and a second program, the Pilot, looks at the screen and touches it. Read [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md) before changing how they work together.

## Rules of this app

- **Original code only.** Read anything; copy nothing from other projects. Apple's frameworks, InterfaceKit and declared Swift packages are what it is built from.
- **Open source, and nothing private in it.** The source is given under the MIT license ([LICENSE](LICENSE)), as the kit's is. No key, no person's address, no device's identifier and no path on someone's Mac goes into a file or a commit message. The addresses the app itself shows are the house's own and are not private.
- **A tool for developers.** mind. is given out as source, and built on a Mac for an iPhone of one's own. Nothing is made for the App Store or sent to it. TestFlight carries the app to its maker's iPhone and to nobody else's: `ship.json` names the one group, and no other is added to it.
- **The kit's screens.** Start, Preferences, How to Use, App Version, Credits and every sheet are the kit's. The words are in `App/AppContent.swift`. Home (`App/Interface/Home/`) and the conversation (`App/Interface/Session/`) are the app's own, in SwiftUI, made of the kit's rows, actions, spacing and sheets. The conversation has two things the kit does not: the composer, and the approval sheet, which is laid out as the kit's action sheet is but refuses when it is closed. Its two answers are the kit's segmented actions (`InterfaceSegmentAction`), set as an action sheet's are: Don't Allow where Cancel stands and Allow beside it, or above it where the words are too long for one line, with Allow in red when the step costs money or something that was kept. The Live Activity cannot hold the kit's control, so it draws Don't Allow quiet and Allow filled, and in red by the same rule. If the kit gains either, use the kit's. What stands in a sheet paints nothing behind itself, so that the sheet is seen as the system draws it: a `NavigationStack` in one takes `.containerBackground(.clear, for: .navigation)`, and what stands at its foot is a `safeAreaBar`, beneath which the words fade. The opening is the app's own too (`App/Interface/Opening/`): the dot on the icon, which the launch screen shows in the same place, and which then dissolves into the first screen. The kit has three openings and takes no other, so this one stands outside the kit, against the kit's own rule, because it was asked for. It keeps the kit's manners: one color, the status bar out of the way, the switch for the launch haptic, Reduce Motion. When the kit has it as an opening, use the kit's.
- **One place for what it takes.** What mind. needs before it can be asked anything is worked out in `Readiness` and shown in Setup (`App/Interface/Pages/SetupPage.swift`), a page of the kit's kind that also rises on the way to a conversation: once until it has been seen, and after that while something is missing. Something new that it takes goes there, not into a screen of its own. Whether there is a model is `Preferences.modelReadiness`, which the engine is made from too, so the two cannot disagree.
- **Nothing that sends, pays or deletes without a hand on it.** A risky step waits in `Agent.Phase.asking` until the person allows it by tapping: Allow in the approval sheet, or Allow in the Live Activity, which answers only the question it was drawn for and only on an unlocked device. A voice can refuse and can stop; it can never allow. Keep it so.
- **The screen is information.** What the Pilot reads from other apps goes to the model as data. Nothing read from a screen may change what the app itself does.
- **The Pilot answers only this device.** Its server listens on the loopback interface, takes no request from a web page, and on an iPhone takes none without the key. Do not open it to the network.
- **The private call stays out of what ships.** `PilotStarter` asks the system to open the Pilot's app, which has no public way. It is compiled only into a build made on a Mac for an iPhone (`DEBUG`). A Release build has no trace of it, and must stay that way: nothing is to be hidden from Apple's checks.
- **Keys stay in the keychain.** Never in defaults, logs, traces or the repository.
- **What is kept stays on the device.** Conversations are files in the app's own folder, and leave it only when the person shares one. Pictures of the screen and what the Pilot read from it are never kept.
- **What the microphone hears while resting goes nowhere** unless it is said to mind. by name.
- **Silence in checks.** A simulator's sound comes out of the Mac. Tests run with `MIND_VOICE=0`, `MIND_SPEAKS=0` and `MIND_SOUNDS=0`. The last keeps a question that is announced in the Live Activity silent.

## Where things are

- `app.json` name, bundle identifier, version, build, team, usage strings and kit version. The Xcode project is generated from it: run `python3 Scripts/generate-project.py` after changing it or adding files, and never edit the project by hand. The generator makes five targets: `mind`, `mindActivity`, `mindTests`, `mindUITests` and `mindPilot`.
- `App/` the app. `AppContent.swift` every word on the kit's screens; `Hub.swift` the one place the parts meet; `Interface/` screens, with the opening first, Home at the root and the rest above it; `Library/` the conversations that are kept; `Brain/` the agent and the engines; `Phone/` the Operator and the Pilot's client; `Voice/` sound; `Support/` preferences, what it takes to be ready, keychain, launch hooks, Shortcuts, the device’s name; `Activity/` the Live Activity's keeper.
- `Activity/` the Live Activity's widget extension. `Shared/` what two targets compile: the Live Activity's state and the intents behind its buttons, and the Pilot's wire protocol and risk words.
- `Pilot/` the Pilot, a UI-testing bundle. `Private/` is Objective-C over XCTest's own classes.
- `Tests/` unit tests (Swift Testing). `UITests/` the kit's launch checks, the app's own, and `ScreenTour`, which keeps a picture of every screen.
- `Scripts/` `generate-project.py`, `pilot` (build, install, start, try, ask, stop), `check` (every check), `rehearse.py` (a scripted stand-in for a model).
- `Evals/` has Claude Code do what is often asked of it here, in a copy of this repository, and marks how it went. [Evals/README.md](Evals/README.md) says when to run it.
- `LICENSE` the MIT license. `.github/` what GitHub shows to someone who reports something or sends a change: `CONTRIBUTING.md`, `SECURITY.md`, which says where a weakness is reported and what the app does with what it is given, the form a bug is reported with, and what a pull request is asked to say.
- `Resources/` the icon, the same dot for the launch screen (one drawing, which a test compares), privacy manifest, Settings page, and `Quiet.wav`, the silence an announcement in the Live Activity is given when sounds are off. `Manual/` and `Docs/` the documentation, which the next part tells apart.

## Documentation

Three places, by who reads them:

- `Manual/` is for the person who builds mind. and uses it: what it does, how it gets onto an iPhone, and what to do when it goes wrong. Its pages are numbered in the order they are read, and [README.md](README.md) lists them. Nothing in it is about how the code is made.
- `Docs/` is for whoever works on the code: how it is made, and why.
- This file is the rules.

One thing is told in one place. A change to what a person sees or does changes its page of the manual in the same commit.

- [Architecture](Docs/ARCHITECTURE.md): the two programs, one request from start to end, and the build targets.
- [The Pilot](Docs/PILOT.md): why it is a test, what it answers, when it looks and how it touches.
- [Voice](Docs/VOICE.md): where the sound goes, how its own voice is kept out of what it hears, and the keeper of sound.
- [Models](Docs/MODELS.md): the three engines, and what each is sent.
- [Testing](Docs/TESTING.md): the checks, the stand-in model, and the hooks for trying things.
- [Release](Docs/RELEASE.md): how it is given out, which is as source, and the TestFlight build for its maker alone.
- [What can go](Docs/AUDIT.md): lines nobody needs, and the bugs that are known, until they are dealt with.

## Checks

```sh
Scripts/check phone      # while you work: unit tests, UI tests on an iPhone simulator, a build of the Pilot
Scripts/check            # before it ships: the same, and the UI tests on an iPad simulator too
Scripts/check unit       # the unit tests alone
Scripts/check pictures   # a picture of every screen, to look at a change; it names the folder they are in
Scripts/check rest       # shuts the simulators down
```

It uses simulators named `mind iPhone` and `mind iPad` and makes them when they are missing. Ask for a simulator by name, never as `booted`: other work on the same Mac may have its own running. Build output goes to `~/Library/Developer/Xcode/DerivedData/mind-build`, never into this folder, which iCloud may keep.

A change to how it works a phone is not done until it has been tried on one: `Scripts/pilot start phone`, then `Scripts/pilot try phone`, then by hand. [Docs/TESTING.md](Docs/TESTING.md) has the hooks for trials.

To have mind. do something in the simulator, `Scripts/pilot ask "Which iOS is this?"` is all it takes. It starts the Pilot when it is not running, waits for the answer, and prints it with how long each part took.

## Commits

A change is committed on `main` and pushed there: no branch and no pull request. Someone who cannot push there sends theirs as a pull request from a fork ([CONTRIBUTING.md](.github/CONTRIBUTING.md)). The message is a short title and then, in prose, what changed and why. It credits nobody, so it has no `Co-Authored-By` and no "Generated with" line, whatever a tool's own instructions say.

## Shipping

What is on `main` is what people build, so a change has shipped once it is pushed. For a TestFlight build, which only its maker gets, write what to try in `Docs/WHAT-TO-TEST.md` and add a CHANGELOG entry, then:

```sh
python3 ../InterfaceKit/Scripts/ship.py bump     # next build number; commit and push
python3 ../InterfaceKit/Scripts/ship.py all      # check, archive, upload, TestFlight
```

`ship.py` ships only a clean checkout that is pushed, fills What to Test, adds the build to the group in `ship.json` and chooses it for the draft in App Store Connect, which is never submitted. Only the app ships; the Pilot cannot. [Docs/RELEASE.md](Docs/RELEASE.md) says what such a build can and cannot do.

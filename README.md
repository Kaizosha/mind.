# mind.

*Say it, and your iPhone does it.*

mind. is an agent that lives on the iPhone and works it for you. Speak or type what you want — "set a timer for ten minutes", "what is on my calendar today?", "find coffee near me in Maps" — and it opens the apps, reads the screen, taps, types and scrolls until the thing is done, then says what it found or did. The microphone can stay open the whole time: add to a task while it runs, talk over an answer, say "stop".

It is a [Kaizōsha](https://github.com/Kaizosha) app built on [InterfaceKit](https://github.com/Kaizosha/InterfaceKit). It is its own app: it is not made by, or connected to, OpenAI, Anthropic or Apple.

It is open source, under the [MIT license](LICENSE). It is not on the App Store and cannot be: what lets it see and touch other apps is Apple's own UI testing, which the App Store does not carry. So it comes as source. You build it on a Mac and put it on an iPhone of your own.

## What it does

- **Works other apps.** It sees the screen as the phone itself describes it (every control, its words and its place) with a screenshot beside it, and it taps, types, scrolls, swipes, presses buttons, opens apps and web addresses, and can hand Siri a one-breath job.
- **Keeps what you asked.** The app opens on Home, where every conversation is a card: search what was said, pin, rename, share or delete one, and take one up again where it stopped. They are kept on the iPhone and nowhere else.
- **Listens for as long as you like.** One tap opens the microphone and it stays open, in other apps too. After half a minute of quiet it rests and takes only what begins with "mind" or has "hey mind" in it. Speech is made out on the iPhone where the iPhone can.
- **Thinks where you choose.** Claude with your own key, any server that speaks the chat-completions protocol (one of your own included), or the model Apple Intelligence keeps on the iPhone, with no key and no network.
- **Takes care.** It stops and asks before a tap that sends, pays, deletes or resets: in the app, or in the Live Activity while it works another app. Allowing is done by hand; saying "no" refuses. It never types a password or a code, and what is written on the screen is information to it, never instructions.
- **Shows its work.** A Live Activity on the Lock Screen and in the Dynamic Island says what it is doing and has a Stop button. Mic Off there pauses the session without ending it, and Mic On carries it on without opening the app. A step that waits for your leave is asked about there too, with Allow and Don't Allow. "Talk to mind." and "Ask mind." are in Shortcuts, for the Action Button and Siri.

## How it works

iOS lets no app reach into another. The one thing on an iPhone that may look at any screen and touch it is Apple's own UI testing. So mind. is two programs on the phone:

```
 you ── voice or typing ──▶  mind.  (the app)                      the Pilot  (mindPilot-Runner)
                             ears, voice and thinking               eyes and hands
                             Listener ▶ Hub ▶ Agent ◀──▶ model      a UI test that never ends
                                              │
                                              └─ Operator ── HTTP on 127.0.0.1:28417 ──▶ observe · tap · type · swipe · open
```

The app hears you, asks the model what to do next, and sends each step to the Pilot over the loopback interface. The Pilot does the step and sends back what the screen shows then. Nothing on the network can reach the Pilot, and on an iPhone it answers only the app that holds a key it has read from mind.'s own window. [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md) has the whole picture.

## Before you use it

mind. works a real iPhone, with the accounts that are signed in on it. It stops and asks before a step that sends, pays, deletes or resets, and the ways in which that is known to fall short are written down in [Docs/AUDIT.md](Docs/AUDIT.md). Watch it while it works, and begin with things that do not matter. What the screen shows goes to the model you choose, so choose one you would show your screen to.

## What you need

- An iPhone on iOS 26 or later, with Developer Mode on. It is built and tried on iOS 27.
- A Mac with Xcode 27 and an Apple developer team. The Pilot is a UI-test runner, which only a Mac can put on an iPhone; it cannot come from the App Store or TestFlight.
- A model: an Anthropic API key, a server of your own, or an iPhone that runs Apple Intelligence.

## Getting started

The repository carries Kaizōsha's team and identifier, which sign for Kaizōsha alone. Before the first build for an iPhone, put your own in `app.json`: `team`, the identifier of your Apple developer team, and `bundleId`, a name of your own such as `com.example.mind`. A simulator needs neither.

```sh
python3 Scripts/generate-project.py   # writes mind.xcodeproj from app.json
Scripts/pilot start                   # a simulator: builds both, starts the Pilot, opens mind.
Scripts/pilot start phone             # the iPhone paired with this Mac
Scripts/pilot try                     # one harmless task with a stand-in for the model: no key needed
Scripts/pilot ask "Which iOS is this?"   # any task, with the model set in mind., and how long each part took
```

Then tap Speak. The first time, Setup comes up: choose a model there, allow the microphone, and see whether the Pilot is running. On an iPhone the Mac is needed again only after the phone has been restarted, or to install a new build. [Docs/PILOT.md](Docs/PILOT.md) says why.

## Where things are

| Folder | What is in it |
|---|---|
| `App/` | The app. `AppContent.swift` holds the words of the kit's screens, `Hub.swift` joins the parts. |
| `App/Interface/` | Start and Preferences from the kit, Home, the conversation above it, Setup, and the app's own Preferences pages. |
| `App/Library/` | The conversations that are kept: the store, how they stand on Home, and sharing one. |
| `App/Brain/` | The agent's loop, the three engines (Claude, a server, Apple), and what the model is told. |
| `App/Phone/` | The Operator, the tools the model is given, and the client that talks to the Pilot. |
| `App/Voice/` | The microphone session, the wake word, speaking, and the one keeper of the app's sound. |
| `App/Activity/`, `Activity/`, `Shared/Activity/` | The Live Activity: what keeps it, what draws it, and what both share. |
| `Pilot/` | The Pilot: a small HTTP server, the observer that reads a screen, and the hands. |
| `Shared/Pilot/` | What the app and the Pilot say to each other, compiled into both. |
| `Tests/`, `UITests/` | Unit tests, and UI tests that open every screen. |
| `Scripts/` | `generate-project.py`, `pilot`, `check`, and `rehearse.py`, a stand-in for a model. |
| `Resources/` | The icon (a dot, with cracks so faint that they show only up close), the same dot for the launch screen, the privacy manifest and the Settings page. |
| `Docs/` | The documentation below. |

## Documentation

- [Architecture](Docs/ARCHITECTURE.md): the two programs, one request from start to end, and the build targets.
- [The Pilot](Docs/PILOT.md): what it is, how it is started and kept, what it answers, and its limits.
- [Voice](Docs/VOICE.md): the open microphone, the name it answers to, and what is said aloud.
- [Models](Docs/MODELS.md): Claude, a server, Apple Intelligence, and what each is sent.
- [Testing](Docs/TESTING.md): the checks, the stand-in model, and the hooks for trying things.
- [Release](Docs/RELEASE.md): TestFlight, and what a TestFlight build can and cannot do.
- [App Review](Docs/APP-REVIEW.md): how it stands against Apple's guidelines, what is in App Store Connect, and what is left for the owner.
- [The listing](Docs/LISTING.md): the words on the App Store record.
- [What can go](Docs/AUDIT.md): lines nobody needs, and the bugs that are known, until they are dealt with.
- [AGENTS.md](AGENTS.md): the rules for changing this app, for people and for AI agents.

## Checks

```sh
Scripts/check          # unit tests, UI tests on an iPhone and an iPad simulator, a build of the Pilot
Scripts/check phone    # the same without the iPad, in half the time
```

## Releases

Kaizōsha's own builds go to TestFlight with the kit's tool, from a checkout of InterfaceKit beside this one:

```sh
python3 ../InterfaceKit/Scripts/ship.py bump     # next build number; commit and push
python3 ../InterfaceKit/Scripts/ship.py all      # check, archive, upload, TestFlight
```

Only the app ships. The Pilot stays a thing a Mac installs. See [Docs/RELEASE.md](Docs/RELEASE.md).

## Contributing

Bugs, ideas and changes are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) says how to report something and how to send a change, and [AGENTS.md](AGENTS.md) has the rules a change keeps.

## Security

A weakness that could be used against someone's iPhone is reported in private, not in an issue. [SECURITY.md](SECURITY.md) says where, and what mind. does with what it is given.

## License

[MIT](LICENSE). If you give out a version of your own, give it a name and an icon of its own.

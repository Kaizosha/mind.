# Testing

## The checks

```sh
Scripts/check            # everything below
Scripts/check unit       # the unit tests alone, which take seconds
Scripts/check pictures   # a picture of every screen
```

| What | Where | What it covers |
|---|---|---|
| Unit tests | `Tests/` | The agent's loop against scripted engines and a scripted Pilot; both wire formats, from recorded streams; the Operator's care; the screen as text; the name, attention, echo and pauses of the voice; JSON that keeps its order and digits. |
| UI tests | `UITests/LaunchTests.swift` | The kit's rules (the opening, Start, Preferences, turning), then the app's own: the conversation above Start, what is typed is asked, Preferences above the conversation, every page of Preferences, that the Pilot's mark stays readable under every sheet, and the question before a risky step: refused by its button, refused by closing the sheet, allowed only by its own button. |
| Screen tour | `UITests/ScreenTour.swift` | Walks every screen and keeps a picture of each. Skipped unless a folder is named for the pictures. |
| The Pilot | `mindPilot` scheme | Built, so that it compiles. It is tried for real with `Scripts/pilot`. |

The UI tests launch the app with `MIND_VOICE=0` and `MIND_SPEAKS=0` and a server with no address: nothing asks for the microphone, nothing is said out of the Mac, and nothing is sent anywhere.

The simulators are named `mind iPhone` and `mind iPad`. Ask for them by name, never as `booted`.

## Trying it for real

```sh
Scripts/pilot start          # a simulator
Scripts/pilot try            # one small task, with a stand-in for the model
Scripts/pilot start phone    # an iPhone
Scripts/pilot try phone
```

With more than one iPhone paired, name the one you mean: part of its name, or its identifier from `Scripts/pilot devices`. A name that fits an iPhone and a simulator alike is refused, never guessed at.

`try` needs no key. `Scripts/rehearse.py` stands in for a model: it speaks enough of the chat-completions protocol for mind. to work against it, and "decides" by fixed rules about what is on the screen. On an iPhone its task is to open Calculator and add 2 and 3, which reads and changes nothing of yours.

Its scenes, named as the model in Preferences, under Model, Server:

| Scene | What it does |
|---|---|
| `sum` | Opens Calculator and adds 2 and 3. |
| `about` | Opens Settings, General, About, and reads out the iOS version. |
| `browse` | Opens a page in Safari and types an address. |
| `contact` | Goes to delete the simulator's sample contact, which mind. has to ask about first. Say no and nothing is deleted. For a simulator. |

## Hooks

Set in the environment when the app is launched, by Xcode, `simctl` or `devicectl`. They last for that one run and are never saved. `App/Support/Launch.swift` is the full list.

| Hook | What it does |
|---|---|
| `MIND_PROVIDER`, `MIND_BASE`, `MIND_MODEL` | Which model, for this run. |
| `MIND_AUTORUN="Open Settings"` | Asks this as soon as the app is up. |
| `MIND_LISTEN=1` | Starts listening as soon as the app is up. |
| `MIND_VOICE=0` | The microphone is never opened. |
| `MIND_SPEAKS=0` | Nothing is said aloud. |
| `MIND_DEAF=1` | The room is not heard at all, only words put in with `MIND_HEARS`. |
| `MIND_HEARS="2:mind, open the Clock"` | Takes these words as if said that many seconds in, through the same road as the microphone's. |
| `MIND_PLAYS="5:what time is it"` | Says these words out of the iPhone's own speaker, to try the whole chain of sound. |
| `MIND_AFTER`, `MIND_LINGER`, `MIND_GATE`, `MIND_ECHO` | The quiet spell, its length, the voice gate, and how the echo is kept out. |
| `MIND_TRACE=1` | Writes `Documents/trace.json` after each request. |
| `MIND_ASKS="Tap “Send”\|Messages"` | Shows the question asked before a risky step, with nothing behind it, to check that screen. Debug builds only. |
| `MIND_KEEP_CHOICES=1` | Saves the choices given for this run, as if made in Preferences: for carrying choices over to a new install. |
| `MIND_QUITS=300` | The app leaves after that many seconds, so a trial cannot be left running. |

For a trial that does not need the real room, use `MIND_DEAF=1`: an open microphone in a room with people in it hears them.

## On an iPhone, with care

- Look at the screen before taking the phone for a trial, and do not start one while iOS is asking something.
- Use tasks that read or change nothing of anyone's: Calculator, Clock, Settings read-only.
- A trial that locks the phone has to be the last one.
- Leave the microphone closed when you are done.

## Not yet tried

Honest gaps, as of the first build: an iPad as the phone being worked; Bluetooth headsets and calls arriving mid-task; the Action Button; how much battery an open microphone costs over a day.

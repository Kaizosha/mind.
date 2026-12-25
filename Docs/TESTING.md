# Testing

## The checks

```sh
Scripts/check            # everything below, on an iPad and then an iPhone: before it ships
Scripts/check phone      # the same without the iPad: while you work
Scripts/check unit       # the unit tests alone, which take seconds
Scripts/check pictures   # a picture of every screen
Scripts/check rest       # shuts the simulators down
```

Everything, the Pilot too, is built once, while the first simulator starts, and the runs that follow only run it. One check runs at a time: a second one waits, and so does `Scripts/pilot start`, which builds into the same folder. A run that ends with exit code 3 was stopped for the Mac's sake, because the disk was nearly full, and says nothing about the change. It shuts both simulators down as it goes, which gives back what they held. A simulator that a run was starting is shut down again, too, when the build fails before it was used: starting one takes gigabytes, and with the run over nothing would be watching the disk.

| What | Where | What it covers |
|---|---|---|
| Unit tests | `Tests/` | The agent's loop against scripted engines and a scripted Pilot; both wire formats, from recorded streams; the Operator's care, where it puts a question and when a tap waits for the Live Activity to close; what the Live Activity shows, and that an answer given in it reaches only the question it was shown for; the screen as text; the name, attention, echo and pauses of the voice; JSON that keeps its order and digits; conversations as they are kept, ordered, searched and taken up again, and what a model is told of one it is new to; Home's columns and what a card says; when a screen has come to rest, played as pictures; the way a finger takes to put down what it drags; the dot that opens the app: that it is the one on the icon, that its grains together are the whole of it, and that it comes apart from its cracks and its rim; that nothing Shortcuts shows names a device, which Apple refuses in an upload; what mind. takes before it can be asked anything, what of that stops Speak and what stops Send, and that Setup is owed until it has been seen. |
| UI tests | `UITests/LaunchTests.swift` | The kit's rules (the opening, Start, How to Use, turning), then the app's own: Start leads on to Setup and Setup to the conversation, Setup comes once by itself whatever is ready, Speak and what is typed wait behind it for a model, Start leads on to Home, the opening gives way to Home from then on, Home is where it was once a conversation has closed, what is typed is asked, kept and taken up again, search, arranging Home, renaming, pinning and deleting, every page of Preferences, what is new after an update, the quick action under the icon, that the Pilot's mark stays readable under every sheet, and the question before a risky step: refused by its button, refused by closing the sheet, allowed only by its own button. |
| UI tests | `UITests/LiveActivityTests.swift` | The Live Activity's buttons, pressed in the list pulled down over the Home Screen: Mic Off pauses the session and keeps the activity, Mic On carries it on, the cross ends it, a paused session outlives the app, which the system starts again for the button, and a question put while the app is behind is allowed there and refused there. The microphone is acted out (`MIND_VOICE=pretend`). |
| Screen tour | `UITests/ScreenTour.swift` | Walks every screen and keeps a picture of each. Skipped unless a folder is named for the pictures. |
| The Pilot | `mindPilot` target | Built with the rest, so that it compiles. It is tried for real with `Scripts/pilot`. |

The UI tests launch the app with `MIND_VOICE=0`, `MIND_SPEAKS=0` and `MIND_SOUNDS=0` and a server with no address: nothing asks for the microphone, nothing is said or sounded out of the Mac, and nothing is sent anywhere. They also set `MIND_LIBRARY`, so that no conversation is read from the simulator or left on it, and Home is arranged as on a new install whatever an earlier run chose; `MIND_CHOICES=none`, so that the choices of a run are its own; and `MIND_SETUP=0`, so that Setup is passed over, as it is for whoever has a model. The checks of Setup itself let it come up, and type a server's address and a model's name into it. The opening is passed over too (`MIND_OPENING=0`), but for the two checks of what it leads to. No check types a key, and none writes the simulator's keychain. One check is the exception: the quick action under the icon is chosen on the Home Screen, where the system starts the app with nothing given to it. It asks nothing. The Live Activity's tests use `MIND_VOICE=pretend`, and `Scripts/check` first refuses the app the simulator's microphone, which is the Mac's: when the system starts the app again for a button it has no command line, and must find no leave to listen.

The simulators are named `mind iPhone` and `mind iPad`. Ask for them by name, never as `booted`.

What makes a UI test slow is each start of the app, about five seconds, most of it XCTest's own, and waiting. So a test goes on through several screens where one leads to the next, and waits with `comes`, `goes` and `holds` from `UITests/Waiting.swift`: XCTest's `waitForExistence` sleeps a second before it first looks.

## Trying it for real

```sh
Scripts/pilot start          # a simulator
Scripts/pilot try            # one small task, with a stand-in for the model
Scripts/pilot ask "Which iOS is this?"   # any task, with the model that is set in mind.
Scripts/pilot start phone    # an iPhone
Scripts/pilot try phone
```

With more than one iPhone paired, name the one you mean: part of its name, or its identifier from `Scripts/pilot devices`. A name that fits an iPhone and a simulator alike is refused, never guessed at.

`ask` has mind. do a task and waits for it to end. It says each line of what happened, how long the model, the phone and the looking took, and what was sent and cached, all from `trace.json`, which is there only once the work is over. It uses the model that is set in mind., and with a key that costs money. What mind. asks before a risky step is asked on the device and answered there. In a simulator, `ask` and `try` start the Pilot when it is not running.

`try` needs no key. `Scripts/rehearse.py` stands in for a model: it speaks enough of the chat-completions protocol for mind. to work against it, and "decides" by fixed rules about what is on the screen. On an iPhone its task is to open Calculator and add 2 and 3, which reads and changes nothing of yours. A trial is not kept as a conversation, and reads none of yours.

Its scenes, named as the model in Preferences, under Model, Server:

| Scene | What it does |
|---|---|
| `sum` | Opens Calculator and adds 2 and 3. |
| `about` | Opens Settings, General, About, and reads out the iOS version. |
| `browse` | Opens a page in Safari and types an address. |
| `contact` | Goes to delete the simulator's sample contact, which mind. has to ask about first. Say no and nothing is deleted. For a simulator. |

`contact` is also the way to see a question in the Live Activity. Its two risky steps are low on the screen, so with the Pilot started both are asked in the Dynamic Island, over Contacts. Allow the first and Contacts asks its own question. Refuse the second and nothing is deleted.

## Hooks

Set in the environment when the app is launched, by Xcode, `simctl` or `devicectl`. They last for that one run and are never saved. `App/Support/Launch.swift` is the full list.

| Hook | What it does |
|---|---|
| `MIND_PROVIDER`, `MIND_BASE`, `MIND_MODEL` | Which model, for this run. |
| `MIND_AUTORUN="Open Settings"` | Asks this as soon as the app is up. |
| `MIND_LISTEN=1` | Starts listening as soon as the app is up. |
| `MIND_VOICE=0` | The microphone is never opened. |
| `MIND_VOICE=pretend` | Listening is acted out and no microphone is opened: everything on the screen and in the Live Activity goes as if it listened. |
| `MIND_SPEAKS=0` | Nothing is said aloud. |
| `MIND_SOUNDS=0` | No sounds on waking and resting, and a question announced in the Live Activity comes silently. |
| `MIND_DEAF=1` | The room is not heard at all, only words put in with `MIND_HEARS`. |
| `MIND_HEARS="2:mind, open the Clock"` | Takes these words as if said that many seconds in, through the same road as the microphone's. |
| `MIND_PLAYS="5:what time is it"` | Says these words out of the iPhone's own speaker, to try the whole chain of sound. mind. answers this one from the phone's clock, so it asks no model. |
| `MIND_AFTER`, `MIND_LINGER`, `MIND_GATE`, `MIND_ECHO` | The quiet spell, its length, the voice gate, and how the echo is kept out. |
| `MIND_TRACE=1` | Writes `Documents/trace.json` after each request. Its journal has a line for each trip to the Pilot, and one for each question: where it was put, what was answered, and how long that took. |
| `MIND_ASKS="Tap “Send”\|Messages"` | Shows the question asked before a risky step, with nothing behind it, to check that screen. Debug builds only. |
| `MIND_ASKS_AFTER=5` | Puts that question this many seconds after the app is up, and not at once: time to leave the app, so that it is asked in the Live Activity. Debug builds only. |
| `MIND_LIBRARY=none` | Conversations last as long as the app runs: none is read from the device and none is left on it. Home's arrangement is the run's own too. |
| `MIND_LIBRARY=sample` | The same, and the run begins with conversations that were made up. Debug builds only. |
| `MIND_OPENING=0` | The opening is not played, and the first screen is there at once. |
| `MIND_START=1`, `MIND_START=0` | Start is shown, or passed over, whatever the app remembers. Nothing is remembered of it from such a run. |
| `MIND_NEWS=1` | What is new is shown above Home, whatever has been seen. |
| `MIND_SETUP=1`, `MIND_SETUP=0` | Setup comes up before a conversation whatever is ready, or never by itself whatever is missing. Nothing is remembered of it from such a run. |
| `MIND_CHOICES=none` | The choices of the run are its own: none is read from the device and none is left on it. It begins with those of a new install, with Setup unseen. |
| `MIND_KEEP_CHOICES=1` | Saves the choices given for this run, as if made in Preferences: for carrying choices over to a new install. |
| `MIND_QUITS=300` | The app leaves after that many seconds, so a trial cannot be left running. |

For a trial that does not need the real room, use `MIND_DEAF=1`: an open microphone in a room with people in it hears them.

## On an iPhone, with care

- Look at the screen before taking the phone for a trial, and do not start one while iOS is asking something.
- Use tasks that read or change nothing of anyone's: Calculator, Clock, Settings read-only.
- Ask only for apps that are on the phone. Asked for one that has been removed, iOS offers to restore it, and while that offer is up a mind. that has just been opened cannot be seen by the Pilot: only a hand on the phone closes it.
- A trial that locks the phone has to be the last one.
- Leave the microphone closed when you are done.

## Not yet tried

Honest gaps: Home with many hundreds of conversations, where every card of a heading is laid out at once; VoiceOver through Home, by hand; an iPad as the phone being worked; Bluetooth headsets and calls arriving mid-task; the Action Button; how much battery an open microphone costs over a day.

The opening, by eye and by hand. The tests prove how the dot is taken apart, not how that looks, and the soft tap as it goes is felt only on an iPhone. To look at it, record a launch in a simulator (`xcrun simctl io "mind iPhone" recordVideo`) and step through the frames.

Mic On in the Live Activity, on an iPhone with the real microphone and the app asleep or ended. The tests press the buttons in a simulator with a microphone that is acted out, which proves the buttons, the pause and the app being started for a button. Whether iOS opens the real microphone from the Lock Screen every time can only be found by pressing it on an iPhone. When it will not, the activity says to open the app, and opening it turns the microphone on.

A question in the Live Activity, on an iPhone. In a simulator, with the real Pilot and a stand-in for the model, it was asked in the Dynamic Island over another app and allowed there, refused there, and left unanswered until mind. came forward; and a step at the top of the screen was asked about in mind.'s own sheet. On an iPhone Air, with a stand-in for the model again, a tap on Reset in Clock was asked about in the island, given by its place or by its number, pressed or held, and left unanswered until mind. came forward fifteen seconds later. A link that has Shortcuts run something, and a request that Siri text somebody, were asked about in mind.'s own sheet. Nobody answered, and nothing was done. The island was seen closing between six and seven seconds after the step was decided, as in the simulator, and `Operator.showing` allows seven and a half. Not tried on an iPhone: Allow on a locked one, which should ask for Face ID or the passcode first, an iPhone with no Dynamic Island, where the question comes as a banner, and the sound of the announcement, which the checks keep silent.

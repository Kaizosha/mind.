# Architecture

## Two programs

iOS keeps every app in its own box: one app cannot see another's screen or touch its controls. The exception Apple makes is for testing. A UI test may look at whatever is on the screen and tap anywhere, in any app, because that is what testing a phone takes.

mind. is built on that exception, and so it is two programs:

| | mind. (the app) | the Pilot (`mindPilot-Runner`) |
|---|---|---|
| What it is | An ordinary app | A UI-testing bundle in the runner app Xcode wraps it in |
| Its job | Ears, voice and thinking | Eyes and hands |
| What it holds | The microphone, the conversation, the model, the keys, every decision | Nothing: it does what it is asked and says what it sees |
| Bundle identifier | `org.kaizosha.mind` | `org.kaizosha.mind.Pilot.xctrunner` |
| How it gets on a phone | A Mac, or TestFlight | A Mac only |

They talk over HTTP on the loopback interface, port 28417. The Pilot is a test that never ends: it starts a small server and then serves until it is stopped.

```
 you ── voice or typing ──▶  mind.  (the app)                      the Pilot  (mindPilot-Runner)
                             ears, voice and thinking               eyes and hands
                             Listener ▶ Hub ▶ Agent ◀──▶ model      a UI test that never ends
                                              │
                                              └─ Operator ── HTTP on 127.0.0.1:28417 ──▶ observe · tap · type · swipe · open
```

Keeping the thinking in the app and only the hands in the Pilot is deliberate. The Pilot can do a great deal, so it is kept simple enough to read in one sitting, it decides nothing, and it answers nobody but mind.

## One request, start to end

1. **Hearing.** `Air` owns the audio session and the engine. `Listener` feeds the microphone's sound to the speech recognizer and, when the person pauses, hands the words to `Hub`. Typed words arrive at the same place.
2. **Meaning.** `Spoken` takes a few words for itself, with no model asked: "stop", "that's all", "stop listening", and "no" to a waiting step. Everything else is a request, or an addition to the one under way. One kind of request is carried out by `Agent` with no model asked: to open an app and no more, "open Maps". It has to be the app's own name (`AppDirectory.opened`), and nothing in the app in front may have that name too, or the model decides what was meant. Longer words that begin with an app's own name, "Open Settings and turn on Wi-Fi", go to the model, but the app is opened first (`AppDirectory.begun`), so the model starts from its screen and is asked once less. That holds with mind. or the Home Screen in front, and not for a browser or a map, which the model may reach by an address. "What time is it?" and "What day is it?" are answered from the phone's own clock (`AppleBrief.clock`), whichever model is chosen, with no screen read.
3. **Thinking.** `Agent` adds the words to the `Conversation` and asks the `Engine`: `AnthropicEngine`, `ChatEngine` or `AppleEngine`. The model answers with tool calls, or with words when it is done. An asking that fails in a way asking again can cure is made again (`Attempts`), and what had been shown of it is taken back. With no network it is the network that is waited for, up to a minute.
4. **Doing.** `Toolbox` turns each tool call into `PilotAction`s. `Operator` checks them, sends them through `PilotClient`, and gets back a `PilotObservation`: the app in front, every element with its label, value and place, and a screenshot when pictures are on.
5. **Seeing.** `ScreenText` writes the observation as the numbered list the model reads. The list comes from the phone's own accessibility data, so words and positions in it are exact. The screenshot is for what the list leaves out.
6. **Asking.** Before a step that sends, pays, deletes or resets, the work stops in `Agent.Phase.asking` and the person is shown the step where they are: in mind.'s approval sheet, or in the Live Activity while another app is in front. An answer is for that one step: the next Send is asked about like the first. Only a step that was allowed and could not be done then, because it had gone from the screen, keeps its answer until it is tried again in the same app. Both sides check: `Operator` before it sends the tap, and the Pilot at the moment of pressing, against what is under the finger then, where words or a picture drawn over a button do not hide it. The Pilot looks whenever the list the model saw does not vouch for the step: after another step, at a place the model gave where the list has no item, before a long press as before a tap, and before every press of return after the first. A line break in what is typed is such a press. What has no button to look at is settled by its words. A link that has Shortcuts run something waits. A request to Siri goes ahead only when it begins as the things Siri is offered for begin, and has none of the words Siri sends, calls, spends or destroys by (`Risk.siriWaits`). Whether to ask at all is read at every step (`Operator.asksFirst`), so Ask Before Risky Taps turned on in the middle of work holds from the next one. The words are in `Shared/Pilot/Risk.swift`, compiled into both.
7. **Again.** Steps 3 to 6 repeat until the model answers in words, the person stops it, or the step limit is reached.
8. **Answering.** The answer is shown in the conversation, said aloud by `Speaker` when answers are read aloud, and posted as a notification when the app is off the screen and that is switched on.

All the while, `Hub` keeps the Live Activity in step through `ActivityKeeper`, and `Air` holds the audio session so that iOS keeps the app running while another app is in front.

## A session that pauses

Turning the microphone off does not end a session. `Hub.isMuted` marks a session whose microphone the person turned off: with the app's own microphone button, with Mic Off in the Live Activity, or by saying "stop listening". The microphone is closed and the audio session is let go, so nothing runs and iOS may put the app to sleep. The Live Activity stays and says so, and that showing is given no end, because what it says is true whether the app is running or not. `ActivityPicture` works out what the activity shows, apart from the Hub so that it is checked on its own.

The buttons in the Live Activity are intents that the system runs in the app: `StopMind`, `SwitchMicrophone` and `EndMind`, and `AllowStep` and `RefuseStep` for a step that waits, in `Shared/Activity/MindActivity.swift`. `SwitchMicrophone` is an audio recording intent, which is the way iOS lets an app begin to listen while it is not in front, and only while its Live Activity is up.

The system can start the app for a button with no window at all. So the Hub is one shared object, made by a window or by a button (`ActivityCommands.prepare`), and at its start `ActivityKeeper.adopt()` takes up the activity an earlier run left on the screen: a paused session is still paused after the app has been ended and started again, and anything else left behind is ended. If iOS will not open the microphone from the Lock Screen, the activity says to open mind., and coming to the app turns it on.

Only End ends a session: the cross beside Mic On, or End the Session under a touch and hold of the app's microphone button.

## A question where the person is

A risky step is asked about where the person is. In mind. that is the approval sheet. While mind. works another app it is the Live Activity: `Operator` leaves that app in front, `ActivityKeeper` announces the question, so that the Dynamic Island opens with it and the Lock Screen lights, and the state the activity shows carries the question's name and whether the step costs something. Allow and Don't Allow there are the intents `AllowStep` and `RefuseStep`. Each carries the name of the question it was drawn for, and `Hub.answeredFromActivity` answers only while that same question waits: a button pressed late answers nothing. `AllowStep` asks for an unlocked device; refusing does not. Nothing said aloud comes that way, so a voice still cannot allow.

Three things send the question to mind.'s own sheet instead, with mind. brought to the front for it:

- No Live Activity is on the screen (`Operator.asksInPlace`): the person turned it off, or iOS would not start it.
- The step lands where the question would open: the top 220 points of the screen (`Operator.reach`), or anywhere while the screen is on its side. The question would cover what is about to be pressed, and a tap meant for the app could press the Live Activity. Such a question is not announced, since mind. is on its way to the front with it.
- Nobody answers for `Operator.patience`, a quarter of a minute. mind. comes forward and asks in its sheet, and the Live Activity goes on showing the question.

iOS keeps the Live Activity open over the top of the screen for a little over six seconds once a question is put in it, whatever is answered and however soon. So after a question asked there, a step that reaches into that part of the screen waits until `Operator.showing` has passed, and steps lower down do not wait. An allowed step is aimed afresh before it is pressed: the screen is read again, without a picture, and the control is found by its label, since the screen may have moved while the person decided. If they went to another app meanwhile, the one being worked is opened again first.

In the sheet the two answers are the kit's segmented actions, set as an action sheet's are: Don't Allow where Cancel stands, and Allow beside it. The Live Activity cannot hold that control, so it draws Don't Allow quiet and Allow filled. One rule colors both: `Risk.weight(of:)` reads the control's words, and when the step spends money or destroys something that was kept, Allow is red.

An announcement has to name a sound, and has no way to name none. With sounds off it names `Resources/Quiet.wav`, which holds silence. Each question leaves a line in the trace's journal: where it was put, what was answered, and how long that took.

## Conversations that are kept

A conversation is kept once something has been asked in it. `Hub` holds the one in hand as a `Talk` and follows the agent's entries: a moment after they change, and at once when the work ends or another conversation begins, it gives the `Talk` to the `Library`. The `Library` keeps each conversation as a file of its own in the app's Application Support folder, reads them once when the app starts, and writes off the main thread in the order it was asked. What is kept is what the conversation shows: what was asked, each step in a line, what was answered, and what went wrong. Pictures of the screen and what the Pilot read from it are never kept.

Home shows them through `Shelving`, which puts the pinned ones first and the rest under the day they were last used, and orders them. `Library.matching` searches what was said in them, and keeps the words it made plain for that until something changes, since a search goes through them all at every letter. A name and a pin belong to the kept copy, so they are changed on Home whether or not the conversation is the one in hand.

Taking one up again (`Hub.open`) gives its lines back to the `Agent` (`Agent.restore`). The model was not there for them, so the first request after that carries a short record of what was said (`Prompt.record`), marked as something to know and never as something to do. What was done on the phone then is left out of it: the screen as it is now says more. Work under way in another conversation is stopped first, and Home asks before it does that. A session that is on carries over.

Keep Conversations, in Preferences, turns the keeping off. What is already kept stays until it is deleted there or on Home.

## The app, by folder

- **`App/Hub.swift`** The one place the parts meet. It owns the preferences, the agent, the listener, the speaker and what is known of the Pilot, and it is what the screens observe.
- **`App/Interface/`** `MindInterface` plays the opening, shows the kit's Start once, on a new install, and then gives the window to Home. `Opening/` is the opening, which is the app's own: `OpeningView` stands the dot of the icon where the launch screen showed it and has it dissolve when it is told, `Dust` takes its picture apart into the grains for that, `OpeningMotion` says how long each part takes and which way the grains go, and `OpeningViewController` is the first thing in the window. The conversation, Setup, Preferences and what is new open above Home as sheets, one at a time, through `Stage`. `Home/` is Home: `HomeView`, the `TalkCard`, the `Columns` the cards stand in, and the controls of its bar. `Session/` is the conversation: `SessionView`, the `Dock` with its composer, the `ApprovalSheet` and the `KitAction` its two answers are drawn with, and `LiveDot`, the full stop that moves with what mind. is doing. `Pages/` are the app's own pages in Preferences. `SetupPage` is one of them, and also stands in a sheet of its own on the way to a conversation; `ModelSections` are the rows that choose a model, which the Model page and Setup share.
- **`App/Brain/`** `Agent` is the loop. `Engine`s turn a `Conversation` into the next reply: `AnthropicEngine` speaks the Messages API, `ChatEngine` the chat-completions protocol, `AppleEngine` the model on the phone, with `AppleBrief` cutting the work to that model's size. `Prompt` is what the model is told. `JSON` keeps the order and the digits of what it parses, so that what is sent back is what was received. `Transport` makes the calls and reads the streams.
- **`App/Phone/`** `Operator` is the model's hands as the app sees them: it resolves an element number to a point, refuses to touch mind.'s own window, holds risky steps and decides where each is asked about, and notices when the screen has moved under a tap. `Toolbox` is the list of tools. `PilotClient` is the HTTP client. `PilotStarter` opens the Pilot's app from a build made on a Mac. `AppDirectory` knows apps by name.
- **`App/Voice/`** `Air`, `Listener`, `Hearing` (the name, attention, echo, the voice gate), `Spoken`, `Speaker`, `VolumeBrake`, and `Rehearsal`, which says words out of the phone's speaker for a trial.
- **`App/Library/`** `Talk` is a conversation as it is kept. `Library` holds them and writes each to its file. `Shelving` orders them and puts them under headings for Home. `Sharing` turns one into text or a file. `Samples` are made-up ones for trials, in builds made on a Mac.
- **`App/Support/`** `Preferences` (saved choices), `Keychain`, `Launch` (hooks for trials), `Startup` (whether Start has been passed, whether what is new is owed, and whether Setup has been seen), `Readiness` (what it takes before it can be asked anything, and how much of that it has), `Intents` (Shortcuts), `Notifier`.
- **`App/Activity/`** `ActivityKeeper` starts, updates and ends the Live Activity, announces a question put in it, and takes up one that an earlier run left. `ActivityPicture` works out what it shows.

## The Pilot, by file

- **`Pilot.swift`** Starts the server, knows the app by its key, routes requests, keeps a diary, and watches itself: one that has been stuck on a step too long leaves, to be started afresh.
- **`HTTPServer.swift`** A small server on the loopback interface, written for this.
- **`Observer.swift`** Reads the screen: waits for it to come to rest, asks the accessibility system for a snapshot of the app in front, flattens it to the elements worth naming, marks what is covered, and takes the screenshot.
- **`Automation.swift`** Does the actions: taps, presses, swipes, typing, keys, buttons, opening apps and addresses. It also says how long the screen is to be given after each.
- **`Shared/Pilot/Settling.swift`** Decides when a screen has come to rest, from small pictures of it: still, unchanged, or moving without end. It knows nothing of the screen itself, so the unit tests play it pictures.
- **`Shared/Pilot/Stroke.swift`** The way a finger takes: straight across, to fling what it drags, or slowing to a creep, to put it down. [PILOT.md](PILOT.md#how-it-touches) says why.
- **`Private/PilotPrivate.m`** The few places where XCTest's public face is not enough, in Objective-C: synthesizing touches at a point, the snapshot, the screenshot. Classes are looked up by name; nothing private is linked.

## What they say to each other

`Shared/Pilot/PilotProtocol.swift` is compiled into both programs. Every coordinate is in screen points, in the orientation the screen is showing.

| Call | What it does | Who may ask |
|---|---|---|
| `GET /status` | Device, system, screen size, and how long the step in hand has taken. Answered off the main thread, so a busy Pilot still answers. | Anyone on the device with the header |
| `POST /run` | A list of actions, then an observation of the screen afterwards. | The app that holds the key |
| `GET /screenshot` | The screen as a JPEG. | The app that holds the key |
| `GET /diagnostics` | The diary and what went wrong last. | The app that holds the key |
| `POST /stop` | Ends the Pilot. | The app that holds the key |

In a simulator the port is the Mac's, so there the script that started the Pilot may also ask how it is and stop it.

Three things keep anyone else out. The server listens on 127.0.0.1 only. Every request must carry the `X-Mind-Pilot` header and no `Origin`, which a page in a browser cannot do. And on an iPhone every request that does anything must carry the key: 64 characters the app makes afresh each time it starts and holds up as the accessibility identifier of its own window (`mind.key.…`), where a UI test can read it and another app cannot. The Pilot reads it from the screen the first time mind. is in front, and trusts nothing else.

## Targets

`Scripts/generate-project.py` writes `mind.xcodeproj` from `app.json` and the folders. Never edit the project by hand.

| Target | Kind | Sources |
|---|---|---|
| `mind` | App, Swift 6 | `App/`, `Shared/`, `Resources/` |
| `mindActivity` | Widget extension, inside the app | `Activity/`, `Shared/Activity/` |
| `mindTests` | Unit tests | `Tests/` |
| `mindUITests` | UI tests | `UITests/` |
| `mindPilot` | UI-testing bundle, Swift 5 and Objective-C | `Pilot/`, `Shared/Pilot/` |

Schemes: `mind` (the app and its tests) and `mindPilot`.

## Choices worth knowing

- **Lists before pictures.** The model is given the screen as text first. It is exact, small and quick to read. Pictures can be switched off for speed, and the on-device model works without them.
- **Several steps in one turn.** The model may call tools that certainly follow one another together: tap a field, type, press return. They run in order and the screen is read once, after the last. This is most of what makes it quick.
- **The newest words win.** What the person says while it works reaches the model with the next screen.
- **Home at the root, everything else above it.** Start is a first meeting, shown once. After it the opening gives way to Home, and a shortcut, a quick action under the icon or a button in the Live Activity goes straight there.
- **Setup before the first words.** A model is the one thing nothing can be asked without, so Speak and Send wait for one behind Setup. A microphone that was refused waits there too, since only the Settings app can undo that. One that iOS has not asked about stops nothing: opening it is what asks. The Pilot stops nothing either, because without it mind. still answers; Setup says how it stands and how it is started. Setup comes once whatever is ready, so that whoever is new, or new to this build, is shown what there is to set up, and after that only while something is missing. Whether there is a model is worked out in one place, `Preferences.modelReadiness`, which the engine is made from too, so Setup and the conversation cannot disagree about it. A shortcut, a trial's command line and the Live Activity's buttons do not pass through Setup: asked with no model, the conversation says what is missing.
- **The opening is the system's to play.** The launch screen shows the dot, and the opening takes over with the same picture in the same place, so the dot is there from the first moment and nothing is seen to change hands. While it stands it is taken apart into grains, off the main thread, and Home is made behind it. Made after it, Home kept the opening waiting four tenths of a second in a simulator; made outside the window it was not laid out at all, and the wait was the same. The grains are shared out between 24 layers, and the way of each is handed to the system whole, so the dot dissolves evenly whatever the app is busy with.
- **Glass that stays still.** Home's cards are plain glass, set behind each card. Glass that answers a touch kept the first touch after a card's menu opened to itself, and an element that holds glass told VoiceOver the size it was made with, whatever its size became.
- **Home measures itself again.** The kit moves Home back and makes it smaller beneath a sheet at full height. SwiftUI is not told of that, so what it draws of Home meanwhile it reports to VoiceOver where it stands then, and went on doing so after the sheet had closed: the things to try were looked for thirty points too low. `HomeViewController` moves Home a point aside and back once the last sheet has gone, before that is shown, and SwiftUI measures again.
- **The newest at the bottom.** A conversation grows upward from the composer. The newest line rests just above where the person types, and a short conversation leaves its empty room above it, not below.
- **Coming back pauses.** Opening mind. while it works another app holds the work until the person says to go on. Nothing fights them for the screen.
- **One keeper of sound.** The microphone, the voice and the silence that keeps the app alive in the background all want the audio session. `Air` is the only thing that touches it; each part says what it needs and when it needs it no longer.

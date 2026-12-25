# What can go, and what is wrong

Every source and test file was read in full, against a list of what machines like to leave in code: things nobody calls, the same logic written three times, options nobody sets, support for versions that never were, guards against what cannot happen, tests that cannot fail, comments that repeat the code. Each finding then went to a second reader, whose work was to prove that the code is needed. 12 of 218 fell. The rest were checked once more against commit `fdc883b`, whose line numbers these are. By then 12 had been mended, and one had come to be needed.

No code was changed for this. When something here is done, take its line out, and when nothing is left, delete the file.

**803 lines can go**, each counted once: 768 of the 24,595 of code and scripts, and 35 of documents. 46 bugs were found on the way, and one more that is not proved. The first nine let a step that sends, pays or deletes through with nobody asked. Those are mended, so the list begins at 10. Two more of their kind came to light in the mending, 48 and 49, and a trial on an iPhone showed two lesser ones, 50 and 51. The line numbers of those four are of commit `9fd34e6`. The last section is a different list: what would make mind. quicker or cheaper and waits for a trial.

| What it is | Places | Lines | Of these at medium risk |
|---|---|---|---|
| Dead code | 33 | 242 | 25 |
| The same thing twice | 30 | 236 | 67 |
| For versions that never were | 10 | 112 | 20 |
| Options and wrappers nobody needs | 19 | 76 | – |
| Documents that tell it again, or wrongly | 5 | 35 | – |
| Needless work | 10 | 36 | – |
| Tests that repeat others | 2 | 19 | – |
| Guards that never fire | 20 | 45 | 1 |
| Comments | 5 | 2 | – |
| Together | 134 | 803 | 113 |

| Where | Places | Lines |
|---|---|---|
| `Pilot/` | 25 | 188 |
| `App/Interface/` | 19 | 118 |
| `App/Brain/` | 26 | 106 |
| `App/` itself | 14 | 76 |
| `App/Library/` | 7 | 69 |
| `UITests/` | 8 | 47 |
| `Scripts/` | 7 | 45 |
| `App/Support/` | 6 | 39 |
| Documents | 5 | 35 |
| `Shared/` | 3 | 30 |
| `App/Phone/` | 6 | 24 |
| `App/Voice/` | 6 | 18 |
| `App/Activity/` | 2 | 8 |

Low risk: nothing anyone sees changes, and the checks cover it. Medium: it touches how a phone is worked, what is asked about, or how something kept is read, so it wants a try on a phone. Nothing here is of high risk.

## Bugs

The worst come first. The word at the end is the risk of mending it.

### It does something nobody allowed

These two were seen while the first nine were mended. Their line numbers are those of commit `9fd34e6`.

48. **A long swipe across a row does the row’s last action, with no tap to ask about.** In Mail, Messages or Notes that is often Delete or Archive, the tool is offered for “swiping a row sideways for its actions”, and a swipe is never looked at first. Keep a sideways swipe that begins on a row short enough to show the row’s buttons and no more: tapping one of them is asked about already. `App/Phone/Toolbox.swift:298`, `Pilot/Automation.swift:64`. Medium.
49. **A tap at a place on Siri’s own window cannot be looked at.** The Pilot cannot read that window, so its look finds nothing under the finger and the tap lands, on a Send that Siri is showing for one. What Siri was asked has been allowed by then, which is why this is the lesser of the two. Hold a tap at a place while Siri’s window is up. `Pilot/Observer.swift:477`, `Pilot/Observer.swift:509`. Medium.

### It goes on after Stop, or tells what was not so

10. **After Stop the Pilot finishes the trip it is on: up to 40 taps, or a long text.** Keep listening on the connection while a request runs, and stop between two actions once the asker has gone. `Pilot/HTTPServer.swift:197`. Medium.
11. **After Stop while the Pilot is starting, the waiting loops spin without a pause for up to half a minute, and can open it twice.** Leave each loop when the task was cancelled. `App/Hub.swift:907`. Low.
12. **When the person comes back while the model is thinking, the next step still runs, and can throw them out again.** Read `wantsPause` before a reply is carried out as well. `App/Brain/Agent.swift:455`. Low.
13. **A last touch that was not delivered is told as done.** Take its note back and name it, in words that do not lead to a second Send. `Pilot/Pilot.swift:501`, `App/Phone/Operator.swift:281`. Medium.
14. **Saying “no” to a question ends the whole work, where Don’t Allow refuses the one step.** Answer it with `decide(false)`, or have the documents say that it ends the work. `App/Hub.swift:533`. Medium.
50. **Text typed with no keyboard up is told as typed.** The Pilot makes the keys and never looks whether a keyboard is there to take them. Seen on an iPhone: “wi”, return and “fi” into the search of Settings, where return closed the keyboard, came back as `Typed "wi" and pressed return. Typed "fi".`, and the field held “wi”. The list of the screen that follows shows the field, so a model can see it, but the outcome should say it. Have the Pilot tell when no keyboard was up as it began to type, and not refuse: with a keyboard of real keys joined, the screen shows none. `Pilot/Automation.swift:85`, `App/Phone/Toolbox.swift:210`. Medium.

### Requests fail, or words are lost

15. **A new conversation begun while a step winds up starts with that step’s result, and every request in it is refused.** Empty `turns` where the new engine is made. `App/Brain/Agent.swift:304`. Low.
16. **A conversation that was taken up again forgets what was said, if its first request is stopped.** Make the record whenever `turns` is empty. `App/Brain/Agent.swift:304`. Low.
17. **What is said during a step is lost when that step fails.** Pass on the waiting words then too. `App/Brain/Agent.swift:445`. Low.
18. **An answer that holds only an empty text makes every later request fail.** Test for emptiness after `echo()`, not before. `App/Brain/AnthropicEngine.swift:147`. Low.
19. **A corrected API key is not used before a new conversation.** The shape of a conversation leaves the key out. Make the engine again when the key changes. `App/Support/Preferences.swift:182`. Low.
20. **Typing more than about 4,400 characters ends with “The Pilot is not running”, while it types on.** Set the time limit of a trip by what it asks for. `App/Phone/PilotClient.swift:57`. Low.
21. **A number the model makes up, `1e19` say, ends the app.** Refuse what is not finite and sensible, as `int()` does. `App/Phone/Toolbox.swift:503`. Low.

### The model on the iPhone

22. **“Go on” after a pause loses the task.** Take the turn before it as the task. `App/Brain/AppleBrief.swift:72`. Low.
23. **In a conversation that was taken up again every request looks like a question.** Have `plain()` drop the record too. `App/Brain/AppleBrief.swift:339`. Low.
24. **A question word anywhere makes a request a question.** Count one only where it opens the request or follows “tell me” and the like. `App/Brain/AppleBrief.swift:201`. Medium.
25. **It is told that a switch shows `=1` or `=0`. It shows `=on` or `=off`.** Say so. `App/Brain/AppleBrief.swift:61`. Low.
26. **When a request is too long for a model with much room, the second, shorter one is the first again.** Halve the number of items and not the room. `App/Brain/AppleEngine.swift:50`. Low.

### Keys and choices

27. **One letter typed into the key field and cleared again takes the place of the saved key.** Write the old key back when the field is emptied. `App/Interface/Pages/ModelSections.swift:99`. Low.
28. **The Reset switches in the Settings app do half their work when mind. is not running.** Set the hook in `AppDelegate`, before the settings are read. `App/Interface/MindInterface.swift:68`. Low.
29. **Home says “What you ask is kept here” with Keep Conversations off.** Choose the line by that choice. `App/Interface/Home/HomeView.swift:104`. Low.

### Voice

30. **When iOS refuses the microphone during work, the silence that keeps mind. running stops too, and half a minute later iOS suspends it.** Take up again what was wanted, or try again a little later. `App/Voice/Air.swift:109`. Low.
31. **A microphone opened during an interruption stays on after Mic Off, until the app is next in front.** A session that was just taken is not interrupted: say so there. `App/Voice/Air.swift:232`. Low.
32. **Started by a button of the Live Activity, the app takes itself to be in front, and posts no notice.** Tell the Hub in `AppDelegate` that it starts behind. `App/Hub.swift:66`. Low.
33. **Rest Until Called ends the session with two of the three choices for a quiet spell.** That choice is about a quiet spell, and not about being asked to rest. `App/Voice/Listener.swift:241`. Low.
34. **A long answer in Chinese, say, is taken to be over while it is still spoken.** Allow about 0.3 s a character in place of 0.12. `App/Voice/Speaker.swift:41`. Low.
35. **A later notice takes the place of an answer nobody has read, and “not hearing you” stays once it hears again.** Give each kind an identifier of its own, and take the microphone’s back. `App/Support/Notifier.swift:16`. Low.

### On the screen

36. **A question can wait unseen behind the Rename or Delete sheet.** Close those two as well before asking. `App/Interface/Session/SessionView.swift:84`. Low.
37. **Look Up Models puts its answer over whatever page is open by then.** Show it only if its own page is still on top. `App/Interface/Pages/ModelSections.swift:187`. Low.
38. **Started by a shortcut, the whole opening plays while the microphone is open already.** Hand the window over at once in that case. `App/Interface/MindInterface.swift:47`. Low.
39. **A local server’s thinking shows in the conversation and then vanishes.** Hold the text back while a `<think>` is open. `App/Brain/ChatEngine.swift:220`. Low.
40. **Look Up Models at an address that answers with a web page says “The operation couldn’t be completed. (mind.JSON.ParseError error 1.)”.** Say that the address gave no list of models. `App/Brain/JSON.swift:29`. Low.
51. **A finger held on a button is asked about as a tap.** The question before a long press on Reset reads “Tap “Reset” in Clock”, whether the app or the Pilot noticed the button. A long press often opens a menu and presses nothing, so the question names what will not be done. Say Hold. Seen on an iPhone. `App/Phone/Toolbox.swift:196`, `App/Phone/Operator.swift:357`. Low.

### What the model is told

41. **The keys 1, 0, 0, 0 are told back as 1, 0.** Leave out a repeat only when it failed. `App/Phone/Operator.swift:476`. Low.
42. **A run of more than 40 labels is cut at 40, and nobody says so.** Say it in the tool’s description and in the outcome. `App/Phone/Toolbox.swift:405`. Low.
43. **Booking.com is taken for a bundle identifier, and said not to be installed.** Look the name up first. `App/Phone/AppDirectory.swift:103`. Low.
44. **On a page with a video it never hears that a tap changed nothing.** Say it only when the watch ended with nothing changed. Leaving the moving part out would make it lie. `Pilot/Observer.swift:242`. Medium.

### On the Mac

45. **`Scripts/check` takes no notice of a Pilot that is up on the simulator it tests on.** Refuse, or stop that Pilot first. `Scripts/check:95`, `Scripts/pilot:304`. Medium.
46. **`PILOT.md` says that a progress bar is waited for. Only a spinner is, and that is right.** Mend the sentence. `Docs/PILOT.md:67`. Low.

### Not proved

47. **A double tap may arrive as two single ones.** About 0.3 s pass between the two, close to what iOS allows. Try it on a phone before changing anything. `Pilot/Automation.swift:50`. Low.

## What can go

A line that two findings share is counted at the first. A dash means that something gets simpler and no shorter.

### Dead code

Nothing calls it, reads it or sets it.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/Brain/Agent.swift:67-68` | `heard`, called with each piece of an answer. Nothing sets it. | 3 | low |
| `App/Brain/AnthropicEngine.swift:242-254` | `models(key:base:)`, the list of Anthropic’s models. No caller. | 14 | low |
| `App/Brain/AnthropicEngine.swift:373-374` | Working out which model answered (`servedBy`, `askedFor`). Only tests read it. | 8 | low |
| `App/Brain/AppleBrief.swift:53-55` | A `==` written by hand that nothing uses, and with it the `@unchecked`. | 4 | low |
| `App/Brain/Conversation.swift:117-118` | `EngineError.status`, filled in and never read. | 3 | low |
| `App/Brain/JSON.swift:40-41` | Two initialisers, from a String and from a Bool. No caller. | 2 | low |
| `App/Brain/Transport.swift:5-6` | The name of a server-sent event, parsed and handed on. No engine reads it. | 5 | low |
| `App/Hub.swift:352-357`, `App/Interface/MindInterface.swift:79` | `followActivity()` is called a second time, where its own flag turns it away. The call, the flag and the wrapper can go. | 8 | low |
| `App/Interface/Home/TalkCard.swift:87` | `spoken(_:now:calendar:)` takes `now` and `calendar` and uses neither. | – | low |
| `App/Interface/Stage.swift:7-16` | `Stage.Sheet` is a String and `Identifiable` for nobody. | 2 | low |
| `App/Library/Library.swift:23-25` | `Library.changed`, a hook for a search in iOS that was never built. | 7 | low |
| `App/Library/Sharing.swift:14-27` | `TalkFile`, a conversation as a text file. Used nowhere. | 16 | low |
| `App/Library/Talk.swift:130-135` | `fileName`, there only for `TalkFile`. | 7 | low |
| `App/Support/Launch.swift:123-124` | `MIND_CONFIRMS` and `MIND_SPEED`, set by nobody. The first turns off asking before a step that sends, pays or deletes. | 2 | low |
| `App/Support/Notifier.swift:6-9` | `Notifier.isAllowed()`, never called. | 5 | low |
| `App/Support/Preferences.swift:13-14` | `Identifiable` on `Provider`, `Speed` and `Shelving.Order`, with an `id` nobody asks for. | 6 | low |
| `App/Voice/Air.swift:48` | `Chime.close`, never sounded. | 3 | low |
| `App/Voice/Hearing.swift:140-142` | `Echo.own` for a String. Only tests call it. | 4 | low |
| `Pilot/Automation.swift:25-26` | `MIND_PILOT_TYPING_SPEED`, set by nobody. | – | low |
| `Pilot/Automation.swift:186-187` | Other spellings of keys, which the app has already turned into one name. | – | low |
| `Pilot/Observer.swift:142-150`, `Shared/Pilot/PilotProtocol.swift:116-125` | The way for a request that wants no settling, or no list. The app always asks for both. | 11 | medium |
| `Pilot/Observer.swift:429-431` | A private function left behind when its arithmetic moved into `Settling`. | 4 | low |
| `Pilot/Pilot.swift:60` | `MIND_PILOT_PORT`. On another port nothing would find the Pilot. | 1 | low |
| `Pilot/Pilot.swift:365-379` | `GET /screenshot` and what only it needs. No caller. | 33 | low |
| `Pilot/Pilot.swift:524-528`, `Shared/Pilot/PilotProtocol.swift:16-27` | `version`, `simulator` and `screenScale` in the answer to `/status`. Nobody reads them. | 14 | medium |
| `Pilot/PilotTests.swift:22-30` | A hook for a trial: a file named `stall-once` makes the next start hang for a minute. | 11 | low |
| `Pilot/Private/PilotPrivate.m:550-563` | Writes what a snapshot is asked for into the diagnostics, the same text every time. | 19 | low |
| `Scripts/generate-project.py:154-162` | Reads further Swift packages and a deployment target, which `app.json` does not have. | 9 | low |
| `Scripts/rehearse.py:47-53` | Two things read off the screen that no scene uses. | 4 | low |
| `Scripts/rehearse.py:268-279` | An answer in one piece. mind. always asks for a stream. | 13 | low |
| `Shared/Pilot/PilotProtocol.swift:66-67` | `imageWidth` and `imageHeight`, filled in by the Pilot and never read. | 4 | low |
| `UITests/LiveActivityTests.swift:77-82` | Keeps pictures in tests that are never given a folder for them. | 15 | low |
| `UITests/ScreenTour.swift:49-53` | `leaveMenu`, never called. | 5 | low |

### The same thing twice

Written out in two to four places, which can then disagree.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/Activity/ActivityKeeper.swift:215-226` | `end(_:)` and `end(allBut:)`, the same but for `==` and `!=`. | 6 | low |
| `App/AppContent.swift:14-17` | `installedVersion`, which the kit offers. | 5 | low |
| `App/AppContent.swift:149-158` | `pilotHint`, a third telling of how the Pilot is started. | 11 | low |
| `App/Brain/Agent.swift:196-198` | The end of `stop()` is `resume()` written out again. | 2 | low |
| `App/Brain/Agent.swift:255-258` | Putting down the model’s side of a conversation, written three times. | 2 | low |
| `App/Brain/Agent.swift:498-502` | The marker `(It is ` typed by hand in three files. Changing `Prompt.moment` breaks the other two. | – | low |
| `App/Brain/ChatEngine.swift:20-50` | `reply()` and `feed()` are those of `AnthropicEngine` over again. Only the assembler and `failure()` differ. | 18 | medium |
| `App/Brain/ChatEngine.swift:153-172` | `failure(status:headers:body:)`, a near copy of the one in `AnthropicEngine`. | 4 | low |
| `App/Hub.swift:129` | iPhone or iPad, decided again. `Device.name` says it. | – | low |
| `App/Hub.swift:659-663` | Waking a resting microphone, here and in `openMicrophone()`. | 5 | low |
| `App/Hub.swift:711-714` | `mayListen` works out what `readiness.voice` says. | 5 | low |
| `App/Hub.swift:931-935`, `App/Phone/PilotClient.swift:15-20` | How the Pilot is started, worked out again with `#if`. `PilotStarter.way` says it. | 4 | low |
| `App/Hub.swift:941-944` | Waiting until the app is in front, written four times. | 4 | low |
| `App/Interface/Pages/ModelSections.swift:179-183` | Whether an address is one, checked a second time and more weakly than in `Preferences.serverAddress`. | – | low |
| `App/Interface/Pages/PilotPage.swift:54-67` | Following the Pilot’s four properties, written here, in `SetupPage` and in `AppContent`. | 35 | low |
| `App/Interface/Pages/PilotPage.swift:69-92` | How the Pilot stands, in words that `SetupPage` has too. | 3 | low |
| `App/Interface/Pages/VoicePage.swift:66-76` | A menu that ticks the choice and makes itself again, written three times. | 17 | low |
| `App/Interface/Session/KitAction.swift:33-46` | One sizing function and one coordinator, written in `KitAction`, `KitRow` and `BarAction`. | 9 | low |
| `App/Library/Sharing.swift:29-54` | Two switches between two enums that have the same five cases. | 21 | low |
| `App/Phone/Operator.swift:315-342` | Asking the person, refusing, remembering and aiming again, written twice in `flush()`. | 10 | medium |
| `App/Phone/Operator.swift:368-381` | Finding the nearest thing of a name on a fresh screen, here and in `Planner.retarget`, by different rules. | 3 | medium |
| `App/Support/Preferences.swift:241-248` | A trial’s own defaults, made in `scratch` and in `Shelving.trial`. | 8 | low |
| `App/Voice/Hearing.swift:235-239` | `Echo.without` does again what its one caller has just done. | 6 | low |
| `App/Voice/Listener.swift:160` | Taking the name off what was said, the same expression twice. | – | low |
| `Pilot/Observer.swift:33-39` | `floor`, `patience` and `quiet`, copied from one type into another and into a tuple. | 5 | low |
| `Pilot/Pilot.swift:28-29` | One key in two properties. | 3 | low |
| `Pilot/Private/PilotPrivate.m:401-461` | `launchApplication`, `openURL` and `askSiri` each write out the same asking and waiting. | 30 | medium |
| `Scripts/pilot:144-170` | A temporary folder, `devicectl` with JSON, the parsing and giving up quietly, written three times. | 8 | low |
| `Shared/Pilot/Risk.swift:62-72` | Thirty risk words that also stand in `words` and `phrases`, and a test to keep them in step. | 6 | medium |
| `UITests/LiveActivityTests.swift:60-63` | `said`, `choose` and the settings for a quiet run, copied between three test files. | 6 | low |

### For versions that never were

Reads files, keys and tools of versions nobody has.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/Brain/AnthropicEngine.swift:32-35` | Effort for older Claude models that mind. never offered, and seven of the ten fallback names. | 8 | low |
| `App/Library/Talk.swift:19-29` | A decoder for kinds of line that a later build might write. | 7 | low |
| `App/Library/Talk.swift:53-63` | A decoder that forgives fields missing in files of an earlier build. There was no such build. | 11 | medium |
| `App/mind.entitlements:1-11` | The entitlements list the keychain group of the app’s former name. | 11 | low |
| `App/Support/Keychain.swift:7-27` | Carries over keys saved under the name Freefall. No build of mind. saved one there. | 16 | low |
| `Pilot/Private/PilotPrivate.m:144-168` | Two ways to send a gesture, for two Xcodes. The README asks for Xcode 27, which has one of them. | 24 | low |
| `Pilot/Private/PilotPrivate.m:477-495` | Two shapes of the daemon’s answer about Siri, for two Xcodes. | 9 | medium |
| `Scripts/pilot:257-263` | Falls back on Simulator.app, for an older Xcode. | 3 | low |
| `Scripts/pilot:272-274` | Reads a `pilot.json` that no version ever wrote. | 3 | low |
| `Shared/Activity/MindActivity.swift:49-69` | A decoder for Live Activities left up by builds 1 and 2. It can go once nobody is on them. | 20 | low |

### Options and wrappers nobody needs

A setting nobody sets, or a function that only calls another.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/Brain/AnthropicEngine.swift:27-30` | `base` and `official`, for a server of one’s own that speaks Anthropic’s protocol. It can be chosen nowhere. | 11 | low |
| `App/Brain/AppleBrief.swift:37` | Every `AppleBrief` carries a copy of one constant. | 1 | low |
| `App/Brain/AppleEngine.swift:9` | An empty initialiser. | 2 | low |
| `App/Brain/AppleEngine.swift:103-109` | Two functions named `generate`. The first only unpacks for the second. | 5 | low |
| `App/Brain/ChatEngine.swift:13-15` | `screensKept`, an option nobody sets. | 1 | low |
| `App/Hub.swift:382-385`, `App/AppContent.swift:103-106` | `liveActivityChoiceChanged()` tells the Hub of a change it follows by itself. | 8 | low |
| `App/Hub.swift:744-750` | `allowListening()` returns something nobody uses. | 2 | low |
| `App/Hub.swift:783-786` | `restMicrophone()` only passes the call on. | 5 | low |
| `App/Interface/Home/BarControls.swift:44-93` | `BarRoundButton` can do one thing or open a menu. It always opens a menu. | 9 | low |
| `App/Interface/Home/HomeView.swift:286-291` | `speak()`, one caller and one line. | 7 | low |
| `App/Interface/Home/TalkCard.swift:11-12` | `calendar` on the card, passed by nobody. | 1 | low |
| `App/Interface/Session/Dock.swift:146-148` | `resting`, used once, where `isListening` says the same. | 4 | low |
| `App/Interface/Session/KitRow.swift:7-27` | `KitRow.value`. Every caller passes nil. | 5 | low |
| `App/Library/Talk.swift:106` | `dated`, a parameter passed by nobody. | – | low |
| `App/Phone/Operator.swift:34-37` | `quality`, `maxElements` and `settleMaxMs`, options nobody sets. | 3 | low |
| `App/Phone/PilotClient.swift:52-53` | `host` and `port`, options nobody sets. | 2 | low |
| `Pilot/Observer.swift:59-62` | `lastSeen` only hands out `lastMark`. | 2 | low |
| `Pilot/Observer.swift:290-292` | Three constants that give `Settling`’s a second name. | 4 | low |
| `Pilot/Observer.swift:425-427` | A private function that only calls `Settling.same`. | 4 | low |

### Documents that tell it again, or wrongly

| Where | What | Lines | Risk |
|---|---|---|---|
| `Docs/APP-REVIEW.md:48` | Tells App Review of two ways in which the microphone opens. There are four more, one of them from the Lock Screen. | – | low |
| `Docs/RELEASE.md:13-24` | “Before the first build”, which is long done. Move what the next app needs into the kit first. | 12 | low |
| `Docs/TESTING.md:23` | Says that every UI test sets `MIND_CHOICES=none`. The Live Activity’s do not. One line there makes it true. | – | low |
| `Docs/TESTING.md:58-84` | The launch hooks, explained here and in `Launch.swift`. The two have drifted apart. | 23 | low |
| `Resources/Settings.bundle/Reset.plist:15` | The page in the Settings app says a reset restores “the default appearance and haptics”. It puts every choice back. | – | low |

### Needless work

Done twice, or kept for nobody.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/AppContent.swift:64` | The content of Preferences is built three times before it is drawn, with a look in the keychain each time. | 1 | low |
| `App/Brain/Agent.swift:113-115` | Three properties that only carry a local’s fields to later lines of the same function. | 5 | low |
| `App/Hub.swift:290-292` | `Talk.model`, saved with every conversation and shown nowhere. | 7 | low |
| `App/Interface/Home/HomeView.swift:49` | The conversation is handed the `Stage` and does not read it. | – | low |
| `App/Interface/Home/HomeView.swift:267-276`, `App/Hub.swift:681` | `adoptChoices()` at nine places. The two before a request are enough. | 17 | low |
| `App/Interface/Pages/ConversationsPage.swift:49` | The page counts and measures the conversations twice each time it opens. | 1 | low |
| `Pilot/Automation.swift:104-110` | Opening a second page while Safari is in front waits the whole 4 s for Safari to come to the front. The page loads in that time, so the wait can end early only when the page is there: something great has changed, the middle is not one flat shade, and nothing has moved for half a second. | – | medium |
| `Pilot/Observer.swift:210-211` | The small picture of one screenshot is made up to three times. | – | low |
| `Pilot/Observer.swift:294-295` | `shotLength`, worked out and never read. | 4 | low |
| `UITests/ScreenTour.swift:133` | Sleeps 0.6 s right before a function that sleeps 1.2 s. | 1 | low |

### Tests that repeat others

What was worthless in the unit tests has gone already. These two are UI tests.

| Where | What | Lines | Risk |
|---|---|---|---|
| `UITests/LaunchTests.swift:200-216` | `testSpeakWaitsForAModel`. Three other tests show all but one thing, which fits into `testWhatIsTypedWaitsForAModel`. | 14 | low |
| `UITests/LaunchTests.swift:270-279` | The opening’s test starts the app for itself. The one for Preferences can go on from where it ends. | 5 | low |

### Guards that never fire

Care taken over what cannot happen.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/Activity/ActivityKeeper.swift:51-53` | `adopt()` guards against a second call. There is one call. | 2 | low |
| `App/Brain/Agent.swift:224` | A second check for a waiting question. | 1 | low |
| `App/Brain/Agent.swift:320` | A guard for a missing engine, with words for the person. | – | low |
| `App/Brain/AnthropicEngine.swift:150-153` | Rebuilding the calls of a turn that has no reply of the provider’s. Only the text of such a turn is needed. | 4 | low |
| `App/Brain/AnthropicEngine.swift:351` | A guard on an entry that is there by construction. | 1 | low |
| `App/Brain/AppleBrief.swift:387` | Looks for a word after “focused”, where none ever is. | – | low |
| `App/Brain/ChatEngine.swift:225-235` | `position`, made optional and unwrapped by a guard that cannot fail. | 2 | low |
| `App/Interface/Home/HomeView.swift:254-256` | Opens a sheet when `true` is written into the binding, which nothing does. | 2 | low |
| `App/Interface/Pages/ConversationsPage.swift:69-70` | Counts the conversations again and guards against none, behind a row that is off at none. | 1 | low |
| `App/Interface/Pages/SetupPage.swift:79-92` | Finds a place for a section that has none yet. There always is one. | 5 | low |
| `App/Interface/Session/LiveDot.swift:39` | Holds a level between 0 and 1, where it already is. | – | low |
| `App/Phone/Operator.swift:233` | The plan in the queue is optional and unwrapped seven times. Every entry has one. | 1 | medium |
| `App/Phone/PilotClient.swift:38-43` | A second way to make the key, should the first fail. It is as secure, and can be the only one. | 5 | low |
| `App/Support/Keychain.swift:52-53` | Whether the keychain took the key is returned and dropped. The page that takes the key should say so instead. | 2 | low |
| `App/Voice/Listener.swift:100-103` | `start()` while it is already listening. Its one caller has returned by then. | 4 | low |
| `Pilot/Pilot.swift:353-354` | `GET /status` in `route`, which is answered before it gets there. | 2 | low |
| `Pilot/Private/PilotPrivate.m:179-182` | Waits for a gesture that its caller has waited for. | 7 | low |
| `Scripts/generate-project.py:166-168` | Goes on without the Live Activity, resources, icon or entitlements, and says nothing. | 5 | low |
| `UITests/LaunchTests.swift:33-35` | Turns the device upright a third time. | 1 | low |
| `UITests/ScreenTour.swift:25-26` | Passes over a picture that cannot be written, and the tour passes too. | – | low |

### Comments

Wrong, or telling history.

| Where | What | Lines | Risk |
|---|---|---|---|
| `App/Brain/Conversation.swift:100` | Says that `name` is shown. It is not. | – | low |
| `App/Voice/Air.swift:6-10` | Tells how it used to be. | 1 | low |
| `Pilot/Automation.swift:4-9` | The comment for `Automation` stands on `Held`. | – | low |
| `Pilot/Automation.swift:143-145` | Records a change, and disagrees with the header about the same delay. | 1 | low |
| `Pilot/Observer.swift:297-299` | Says a video is given up on at the deadline. It is after 0.8 s. | – | low |

## What can be quicker or cheaper

Found in five rounds of looking for what makes mind. slow or dear. Each idea of the first three rounds went to a second reader whose work was to prove it wrong, and what is here stood, whole or cut down. The two that say so have not been to one yet. None of these is built, because each waits for something a Mac cannot give: a trial on an iPhone, a request that is paid for, a server of one’s own, or a choice that is the owner’s. Times are from recorded runs unless a line says they are worked out or estimated. Money is counted from Anthropic’s price list for Opus 5.6 and not read from a bill. Two more of this kind stand under Needless work above: the four seconds in `Automation.swift`, and the small picture.

| Where | What, and what it saves | Waits for | Risk |
|---|---|---|---|
| `Pause.wait`, `App/Voice/Hearing.swift:256` | A spoken request that ends on “on”, “is” or “please” waits for 1.6 s of quiet and not 0.6 s. With the microphone kept open, let through what is plainly finished: “turn it on”, “go on”, “tell me what time it is”, a whole request and then “please”. 1.0 s each time. Not yet to a second reader. | an iPhone | low to medium |
| `Listener.wait`, `App/Voice/Listener.swift`; `Operator.look` | The screen is read after the pause that ends a spoken request. Begin the reading `max(0.2, needed - 0.5)` s into the quiet, once in each silence, with the 0.35 s guard left whole. About 0.4 s of each request spoken over another app, worked out. | an iPhone, and measured there before it is kept | medium |
| `Hub.startPilot`, `App/Hub.swift` | While the Pilot cannot start, every question first waits about 26 s for two openings that have just failed. Remember a double failure for 1, 2, 5 and then 10 minutes, let a button always try, and let the second attempt end early. | an iPhone | low |
| `AppDirectory.table`; `open_app` in `Toolbox` | An app that is not among the 75 costs one to three askings each time it is opened: 1.6 s when the model knows its identifier, about 7 s and 1 to 2 cents when it has to search. Not hundreds of rows from the charts. Say more when a listed app will not open, look a name up before a dotted word is taken for an identifier (bug 43), and add only rows that were seen on a phone. | an iPhone | low, cut down so |
| the wait in `Pilot/Automation.swift`, `Pilot/Pilot.swift` | A wait of 2 s is slept to its end although what it waits for has come. End it by the rule of the four seconds, never later than asked: about 1.5 s of each. One sentence in the wait tool’s description may do more than the rule. | an iPhone | medium |
| `Pilot/Pilot.swift:435-477`, `Pilot/Automation.swift:43-49` | A run of presses on an app’s own keys is one gesture a key, about 0.31 s each. As one gesture, five keys take 0.76 s less. It gives up the look between keys, and every recorded run of keys is a sum in Calculator. Not yet to a second reader. | an iPhone | medium |
| `Pilot/Observer.swift`, `Shared/Pilot/Settling.swift` | With another app in front, a screen that stands still is read twice at the first look. Once would take 0.15 to 0.35 s and not 0.5 to 0.9, estimated. On an iPhone Air the first look at an app just opened took two readings and 0.95 to 1.09 s to settle, three times of three, and a look after a tap 0.72 and 0.81 s. | an iPhone | low |
| `App/Voice/Speaker.swift` | The first spoken answer after a start may wait for the voice to load: between 0 and 2 s, once. Time it first. If it is more than 0.3 s, have a synthesizer of its own write one short word, off the main thread. | an iPhone | medium |
| `App/Hub.swift`, `App/Voice/Air.swift` | With Keep Listening off, the sound is let go and taken again around each request: about 0.3 s. Stop the engine at once, and let the session go a second later unless something needs it by then. | an iPhone | medium |
| `Agent.run`; `AnthropicEngine.body` | With no Pilot the whole job and all the tools are sent though nothing can be worked: 1.7 cents for a question that finds nothing cached, 2.9 when a conversation is taken up after a pause. A model that calls a tool then ends in an error where an answer was due. Send a short job and no tools, and begin anew when the Pilot is back, with a record that does not forbid acting on what was asked. | requests that are paid for | medium |
| `Agent.run`, the 3600 s | For Claude, put a conversation of more than nine pictures down after five minutes, when its cache is gone, and name the app last worked in the record: 5 to 26 cents for 10 to 30 pictures. | the owner’s choice: old screens are forgotten sooner | low to medium |
| `Hub` and `Listener`, where what is heard becomes a request | An awake microphone sends what it hears in the room to the model, 0.2 to 1.6 cents a pause, with no limit. Rest after two requests that were not meant for mind. | requests that are paid for | medium |
| `Operator.perform`, `Toolbox`, `Prompt` | One reply cannot open an app and tap in it by name. Allowing it saves an asking for each such screen: 0.8 s and half a cent. Never for switches or keys. | requests that are paid for | medium |
| `ChatEngine.screensKept` | A server of one’s own reads the last screen but one again at every step: 20 to 45 % of a step’s tokens, which is seconds on a small Mac. Try both ways of keeping screens with a real small model first. | a server of one’s own | medium |
| `ChatEngine`, `Hub.warm` | A server of one’s own is not made ready while the person speaks or types: up to the 3 to 10 s that takes. | a server of one’s own | low to medium |

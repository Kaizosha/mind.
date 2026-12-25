# The Pilot

The Pilot is the part of mind. that looks at the screen and touches it. It is a UI test that never ends, inside the runner app Xcode wraps every UI test in. On the Home Screen it is called `mindPilot-Runner`.

How it is installed, started and kept, and when it needs the Mac again, is in the manual: [The Pilot](../Manual/04-the-pilot.md). What it cannot do is there too: [What It Cannot Do](../Manual/16-what-it-cannot-do.md). This page is how it is made.

## Why it is a test

An app on iOS cannot see or touch another app. Apple's UI testing can, on a phone that has Developer Mode on and trusts the developer. Nothing else on an iPhone may, short of breaking the phone open. So the Pilot uses XCTest, and uses it plainly: it asks for a snapshot of what is on the screen, and it synthesizes touches.

## What it answers

The Pilot serves HTTP on 127.0.0.1:28417, to the device it is on and nothing else. The calls are listed in [ARCHITECTURE.md](ARCHITECTURE.md#what-they-say-to-each-other); the types are in `Shared/Pilot/PilotProtocol.swift`.

One call does nearly all the work. `POST /run` takes a list of actions and what to observe afterwards, and answers with the screen as it is then:

- **Actions**: `tap`, `doubleTap`, `longPress`, `swipe`, `type`, `key`, `button`, `openApp`, `openURL`, `siri`, `wait`.
- **Observation**: the bundle identifier of the app in front; whether the keyboard is up and what its return key says; every element worth naming, with its kind, label, value, middle point, size, and whether it is enabled, selected, focused or covered; and a JPEG of the screen when asked for one.

Three flags on an action carry most of the care:

- `careful` A careful tap looks at what is under the finger at the moment of pressing. If it says Send, Pay, Delete or the like, it is not pressed, and the answer names it. This is the second of two checks; the app makes the first.
- `aimed` An aimed tap is meant for something on the screen as the asker last saw it. If the screen has changed a great deal since, it is not carried out.
- `brisk` A press on one of an app's own keys, as on a calculator, with another to follow: the screen is not waited on to settle between them.

## When it looks

After an action the screen is watched before it is read, in pictures made small enough to compare quickly.

- **Still means still.** The screen is read when no part of it has changed for an eighth of a second after a large change, and for a third of a second after a small one, which may be the start of a larger. Nothing less will do: a page that has all but arrived is still changing its bars.
- **A page that slid in is given time.** Its list is not read before three quarters of a second after it began to change. The accessibility system keeps the buttons of the page before for that long, after the picture has stopped moving: read sooner, one step back in three still listed a button that was gone.
- **After a large change the list is read until two readings agree**, with a look at the screen after each. An app that is slow with its list is given the time for that.
- **A screen that never stops is not waited for.** After 0.8 s of motion that is not dying away, the part that moves is learned and left out from then on, and the observation says `moving`. A video, an animation, a banner that turns. A tap on such a page took five seconds before this and takes two thirds of one.
- **What says it is at work is waited for**, a little: a spinner or a progress bar in the list.
- **What a swipe flung is waited for**, for as long as a look may take, and is not taken for a screen that never stops.

`GET /diagnostics` has the last thirty waits, picture by picture, and how long each window took to read, for finding out why a step was slow. `Shared/Pilot/Settling.swift` decides all of this from the pictures alone, so it is tested without a screen.

## How it touches

- **One gesture at a time.** The test daemon performs one, and says it was delivered about a quarter of a second after the finger lifts. The Pilot does not wait for that: a touch comes back as the finger lifts, and what it still owes is heard out before the next touch, before typing, and before the request is answered. Typing is waited for to the end.
- **A swipe lets go at speed**, and what it dragged is flung on, as a list is by a flick.
- **A swipe with a `hold` puts down what it drags.** The finger starts gently, goes fast, slower and slow, and is still creeping over the last point of the way as it lifts, so what it moved stays there. Stopping and waiting does not do it: a finger that stops dead is heard from no more, the system goes by the speed it last had, and the page is flung all the same.
- **A scroll is such a drag.** The page moves as far as was asked, less the fifteen points or so it takes to begin to follow, and nothing on it is passed over: on an iPhone Air a list moved 566 points for a drag of 584, and in a simulator 541 for 559. Flung, a page went on for more than as far again, and what it passed was never read. The finger goes down clear of a bar at the top or the bottom, and of the keyboard when that is up.
- **The daemon plays a way a stretch at a time, in sixtieths of a second**, so a way has few stretches, each a whole number of sixtieths long (`Shared/Pilot/Stroke.swift`). Given many short ones it plays them at a speed of its own.

## Who it answers

On an iPhone, only mind. Each time mind. starts it makes a key of 64 characters and holds it up as the accessibility identifier of its own window. A UI test can read that; another app cannot. The Pilot reads it the first time mind. is on the screen and from then on refuses anything that does not carry it. The server is on the loopback interface, so nothing on the network reaches it, and it refuses any request with an `Origin`, so a web page in a browser on the phone cannot drive it either.

Do not change the server to listen on the network. A Pilot that anyone on the Wi-Fi could reach would be a remote control for the phone.

## Looking after itself

- `GET /status` is answered off the main thread, so mind. can tell a busy Pilot from one that has gone.
- A Pilot stuck on one step for too long leaves, so that it can be started afresh. mind. says so and asks you to try again in a minute.
- If Apple's test tools never come to a Pilot that was opened by hand, it puts mind. back in front and leaves after ten seconds. A fresh one nearly always starts.
- It keeps a short diary (`GET /diagnostics`, and `Documents/diary.txt` in its container) for when something goes wrong.

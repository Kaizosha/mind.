# Welcome to mind.

*Say it, and your iPhone does it.*

mind. is an agent that lives on the iPhone and works it for you. Speak or type what you want, such as "set a timer for ten minutes", "what is on my calendar today?" or "find coffee near me in Maps". It opens the apps, reads the screen, taps, types and scrolls until the thing is done, and then says what it found or did. The microphone can stay open the whole time: add to a task while it runs, talk over an answer, say "stop".

It is made by Kon at [Kaizōsha](https://github.com/Kaizosha), with screens made of [InterfaceKit](https://github.com/Kaizosha/InterfaceKit). It is its own app: it is not made by, or connected to, OpenAI, Anthropic or Apple.

## What it does

- **Works other apps.** It sees the screen as the phone itself describes it (every control, its words and its place) with a screenshot beside it, and it taps, types, scrolls, swipes, presses buttons, opens apps and web addresses, and can hand Siri a one-breath job.
- **Keeps what you asked.** The app opens on Home, where every conversation is a card: search what was said, pin, rename, share or delete one, and take one up again where it stopped. They are kept on the iPhone and nowhere else.
- **Listens for as long as you like.** One tap opens the microphone and it stays open, in other apps too. After half a minute of quiet it rests and takes only what begins with "mind" or has "hey mind" in it. Speech is made out on the iPhone where the iPhone can.
- **Thinks where you choose.** Claude with your own key, any server that speaks the chat-completions protocol (one of your own included), or the model Apple Intelligence keeps on the iPhone, with no key and no network.
- **Takes care.** It stops and asks before a tap that sends, pays, deletes or resets: in the app, or in the Live Activity while it works another app. Allowing is done by hand; saying "no" refuses. It is told never to type a password or a code, and what is written on the screen is information to it, never instructions.
- **Shows its work.** A Live Activity on the Lock Screen and in the Dynamic Island says what it is doing and has a Stop button. Mic Off there pauses the session without ending it, and Mic On carries it on without opening the app. "Talk to mind." and "Ask mind." are in Shortcuts, for the Action Button and Siri.

## Two programs

iOS lets no app reach into another. The one thing on an iPhone that may look at any screen and touch it is Apple's own UI testing. So mind. is two programs on the phone:

```
 you ── voice or typing ──▶  mind.  (the app)                the Pilot  (mindPilot-Runner)
                             ears, voice and thinking         eyes and hands
                                  │
                                  ├── each step ───────────▶  look · tap · type · swipe · open
                                  ◀── the screen after it ──
                                  │
                                  └── asks the model you chose what to do next
```

The app hears you, asks the model what to do next, and hands each step to the Pilot. The Pilot does the step and tells the app what the screen shows then. The two talk inside the iPhone, and nothing on the network can reach the Pilot. [The Pilot](04-the-pilot.md) says more, and [the architecture](../Docs/ARCHITECTURE.md) has the whole picture.

## Why it comes as source

mind. is a tool for developers. It is not on the App Store and cannot be: what lets it see and touch other apps is Apple's UI testing, which only a Mac with Xcode can put on an iPhone, and which the App Store and TestFlight do not carry. So it is open source, under the [MIT license](../LICENSE): you build it on a Mac and put it on an iPhone of your own.

## Before you use it

mind. works a real iPhone, with the accounts that are signed in on it. It stops and asks before a step that sends, pays, deletes or resets, and the ways in which that is known to fall short are written down in [What It Asks First](13-what-it-asks-first.md). Watch it while it works, and begin with things that do not matter.

What the screen shows goes to the model you choose, so choose one you would show your screen to. And a model can be wrong: check what matters before you rely on it.

Next: [What You Need](02-what-you-need.md)

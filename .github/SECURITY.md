# Security

mind. works a real iPhone for the person holding it. A weakness in it is whatever lets something else do that instead, or take what is theirs.

## Reporting one

Do not open an issue for it. Write to contact@kaizosha.org with the steps that show it, the commit it was seen on, and what it lets someone do. Please leave time for it to be mended before you tell others.

Fixes are made on `main`. No older version is kept up.

## What counts

- A step that sends, pays, deletes or resets, taken with no question first, or a way to answer that question without a hand on the iPhone. The ones already known are listed in [Docs/AUDIT.md](https://github.com/Kaizosha/mind./blob/main/Docs/AUDIT.md). A new one is worth a report.
- Words on a screen, a web page or a message that make mind. do something its person did not ask for. What is read from a screen is meant to be information and nothing more.
- The Pilot answering anything but the mind. beside it on the same iPhone: another app, a web page, another device on the network.
- A key leaving the keychain: into a file, a log, a trace, or a request to somewhere it was not meant for.
- A conversation leaving the iPhone without its person sharing it.

## What it does with what it is given

- **Keys** for a model are kept in the iPhone's keychain and sent only to the service they are for.
- **The screen.** What the Pilot reads from other apps, and a screenshot beside it, goes to the model that was chosen, as part of the task. With Apple Intelligence chosen it stays on the iPhone. Neither is kept afterwards.
- **Conversations** are files in the app's own folder. One leaves only when its person shares it.
- **The microphone.** Speech is made out on the iPhone where the iPhone can do that; where it cannot, Apple's speech service does. What is heard while mind. rests goes nowhere unless it is said to mind. by name.
- **The Pilot** listens on the iPhone's loopback interface, takes no request from a web page, and on an iPhone takes none without a key it has read from mind.'s own window.
- mind. itself collects nothing. There is no account, no analytics, and no server of its own.

[What Leaves Your iPhone](https://github.com/Kaizosha/mind./blob/main/Manual/15-what-leaves-your-iphone.md) says this for the person using it. [Docs/ARCHITECTURE.md](https://github.com/Kaizosha/mind./blob/main/Docs/ARCHITECTURE.md), [Docs/MODELS.md](https://github.com/Kaizosha/mind./blob/main/Docs/MODELS.md) and [Docs/VOICE.md](https://github.com/Kaizosha/mind./blob/main/Docs/VOICE.md) have how it is made.

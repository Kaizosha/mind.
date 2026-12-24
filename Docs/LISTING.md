# The App Store listing

The words on the App Store record of mind. 1.0, as filed on December 24, 2026 with the kit's client, `asc.py`. Nothing has been submitted for review. [APP-REVIEW.md](APP-REVIEW.md) says what else is on the record and what is left to do.

Change the words here first, then file them: a field is one `PATCH`, as under Filing a change.

## Name and subtitle

Kaizōsha mind.

Speak your mind.

## Promotional text

An assistant you talk to. Say it or type it, and mind. answers aloud and in writing, with the model you choose. Free, with no account. Your conversations stay with you.

## Keywords

assistant,voice,ai,agent,talk,ask,chat,hands free,private,local,llm,model,api key,shortcuts,dictate

## Description

```text
Speak your mind.

mind. is an assistant you talk to. Say what you want, or type it, and it answers aloud and in writing, with the model you choose. The microphone can stay open, so you go on talking without tapping again, and every conversation is kept on your device.

mind. is free, with nothing to buy in the app. It needs a model to think with, and you bring your own.

THE MODEL IS YOURS
• Claude, with an API key of your own from Anthropic.
• A server of your own: anything that speaks OpenAI’s chat completions with tools, such as Ollama on a computer on your network.
• Apple Intelligence on your device, with no key, no network and no cost.

TALKING
• Tap Speak and say it. Add to what you asked, or talk over an answer to cut it short.
• After a quiet spell it rests, and wakes when you say “mind”.
• Say “stop” to stop it, and “stop listening” to turn the microphone off.
• Start it from the Action Button, from Siri or from the Shortcuts app.

HOME
• Every conversation is a card, under the day it was last used.
• Open one and go on from where it stopped.
• Search what was said. Pin, rename, share and delete.

ON THE LOCK SCREEN
• A Live Activity on the Lock Screen and in the Dynamic Island shows whether it is listening, resting or thinking.
• Stop it, or turn the microphone off and on, without opening the app.

WORKING OTHER APPS
mind. was made to work your iPhone for you: to open the app a task needs, read the screen, tap, type and scroll, and tell you what it found or did. iOS lets no app reach into another, so that part is done by a second program, the Pilot, which runs under Apple’s tools for testing apps and is installed from a Mac with Xcode. The Pilot is not part of this download and cannot come from the App Store. Without it, mind. listens, answers and keeps your conversations, and does not work other apps. The pictures on this page show mind. with the Pilot.

With the Pilot, mind. stops and asks before it taps anything that says Send, Pay, Delete or Reset. Allowing is always done by hand: a voice can refuse and can stop, and can never allow.

PRIVATE
• No account, no ads, no tracking and no Kaizōsha server. Nothing is sent to us.
• What you ask, and what is on the screen while it works another app, go to the model you chose: to Anthropic for Claude, to your own server, and nowhere for a model on your device.
• An API key stays in your device’s keychain and goes only to the service it is for.
• Conversations are kept on your device, and leave it only when you share one.

BEFORE YOU DOWNLOAD
mind. needs iOS or iPadOS 26 or later. Claude needs an API key, and what it costs is charged to your own account by Anthropic. Apple Intelligence needs a device that has it, turned on. Speech is turned into words on your device where it can be, and by Apple’s speech recognition where it cannot.

A model can be wrong. Check what matters before you rely on it.

mind. is made by Kaizōsha, and is not affiliated with Anthropic, OpenAI or Apple.

Terms of Service: https://kaizosha.org/terms
Privacy Policy: https://kaizosha.org/privacy
```

## Notes for App Review

```text
mind. is a voice assistant. As downloaded, it listens, answers aloud and in writing with a model the person chooses, and keeps conversations on the device. No account or sign-in is needed, and Kaizōsha runs no server for it.

To try it:
1. Open the app and pass Start. Home opens.
2. Tap Preferences, the button at the top right of Home, then Model.
3. Under Where It Thinks, choose Apple on a device with Apple Intelligence turned on: it needs no key and no network. Otherwise choose Claude and paste an API key from platform.claude.com, or choose Server and give the address of one that speaks OpenAI’s chat completions.
4. Go back to Home, tap New Conversation at the top left, and type a question, or tap Speak and say it.

What this build does not do: the app was made to work other apps as well (open them, read the screen, tap and type). That part is done by a second program, the Pilot, which is a UI-testing runner that a developer installs on their own device from a Mac with Xcode. The Pilot is not in this build and cannot be distributed through the App Store. Without it, a task that needs another app is answered by saying that the Pilot is not running, and nothing outside the app is touched. The description says the same under WORKING OTHER APPS, and the screenshots show conversations from a device that has the Pilot.

The microphone and speech recognition are used to hear what is said. The Live Activity shows whether it is listening, with Stop and a microphone button.
```

## Filing a change

```sh
python3 ../InterfaceKit/Scripts/asc.py PATCH /v1/appStoreVersionLocalizations/162f8ff2-b5a1-4054-bf34-8f8ebe1d8583 \
    '{"data": {"type": "appStoreVersionLocalizations", "id": "162f8ff2-b5a1-4054-bf34-8f8ebe1d8583", "attributes": {"promotionalText": "…"}}}'
```

Where each thing is kept, for the app `6851802039` and its version 1.0:

| What | Resource |
|---|---|
| Subtitle, privacy link | `appInfoLocalizations/f62c35ed-798e-4592-939c-9b3a42061d38` |
| Categories | `appInfos/a9d3e2e4-5503-4200-95ee-16f0da019537` |
| Age rating | `ageRatingDeclarations/a9d3e2e4-5503-4200-95ee-16f0da019537`, read as `include=ageRatingDeclaration` on the app's `appInfos` |
| Content rights | `apps/6851802039` |
| Description, promotional text, keywords, support and marketing links | `appStoreVersionLocalizations/162f8ff2-b5a1-4054-bf34-8f8ebe1d8583` |
| Copyright, release | `appStoreVersions/92c91042-e6fa-4956-90a8-e22a720deba4` |
| Notes for App Review | `appStoreReviewDetails/e6d2aada-ee9d-45e7-8994-a4c4f6bc4074` |
| Screenshots, iPhone 6.9-inch | `appScreenshotSets/a295e1e9-d90a-47cb-94be-49ebb3f4866f` |
| Screenshots, iPad 13-inch | `appScreenshotSets/4c368f0b-1095-4269-9432-42eed014e2e5` |
| Price | `appPriceSchedules/6851802039` |
| Territories | `/v2/appAvailabilities/6851802039` |

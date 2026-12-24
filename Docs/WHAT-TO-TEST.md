# What to Test

mind. 1.0 (2): turning the microphone off pauses the session, and no longer ends it.

This build is the app alone. The part that works other apps, the Pilot, cannot come through TestFlight: a Mac installs it. Without it, everything here works except the last section.

New in this build: pausing
- Tap Speak, then go to the Home Screen. Touch and hold the Dynamic Island, or look at the Lock Screen: mind. says "listening" and has Mic Off.
- Tap Mic Off. The orange dot at the top goes out, and the activity stays: "paused, the microphone is off", with Mic On and a cross.
- Tap Mic On, there or on the Lock Screen. It should say "listening" again without the app opening. Ask something aloud.
- If it says "open mind. to turn it on" instead, open the app: the microphone should turn on by itself. Please say when that happens, and whether the iPhone was locked.
- Tap Mic Off, wait a few minutes, then Mic On. Then tap the cross: the activity goes.
- In the app, tap the microphone button while it listens: it shows a crossed microphone, and the Live Activity stays. Touch and hold it for End the Session.
- Say "stop listening": the same pause.

Opening
- Open the app: two quotation marks circle in, then the Kaizōsha mark appears above "Speak Your mind." The app icon is a dot.
- Turn the iPhone on its side: Start stays beneath the mark. Open and close Preferences there.

A model
- Preferences, Model: choose Claude and paste an API key, or choose Apple to use the model on this iPhone with no key.
- Tap Speak, type "What is the tallest mountain in Japan?" and send. It should answer in a sentence, aloud if answers are read aloud.

Voice
- Tap Speak and allow the microphone and speech recognition. Ask a question aloud. The dot after "mind" moves with your voice.
- Ask a second question without tapping anything. Talk over an answer: it should stop talking and listen.
- Stay quiet for half a minute: it rests. Say "mind, are you there?" and it should wake. Say "never mind" while it rests: it should not.

Preferences
- Open Voice, Care, Live Activity, The Pilot, How to Use and App Version. Search for "microphone". Try Light and Dark.
- Press and hold the mark at the bottom for Credits.

With the Pilot installed from a Mac
- Open mindPilot-Runner from the Home Screen: it shows an empty window, then mind. comes back.
- Ask "Open Calculator and add 2 and 3". Watch it work, and check the Live Activity on the Lock Screen: Stop, and the round button for the microphone.
- Ask for something that sends or deletes, such as deleting a note you made for this: it must stop and ask first. Refuse, and nothing is deleted.
- Open mind. while it is working another app: the work pauses until you tap Continue.

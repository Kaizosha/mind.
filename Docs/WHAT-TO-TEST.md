# What to Test

mind. 1.0 (3): Home, where what you asked is kept. And turning the microphone off pauses the session.

This build is the app alone. The part that works other apps, the Pilot, cannot come through TestFlight: a Mac installs it. Without it, everything here works except the last section.

New in this build: Home
- Open the app. The mark on the icon swells, beats twice, and the app opens through its dot. On a new install Start is shown once: tap Speak. After that the opening gives way to Home.
- Tap New Conversation at the top of Home, type "What is the tallest mountain in Japan?" and send. Close the conversation: it is on Home as a card, under Today.
- Tap the card: it opens where it stopped. Ask "And the second tallest?" It should know what you were talking about.
- Touch and hold a card: Pin, Rename, Share, Delete. Pin one and it moves under Pinned. Rename one. Delete asks first.
- Tap the search button in the bottom bar and type a word from an answer.
- Tap the button with three lines in the bottom bar: Newest First, Oldest First, Title, and Cards or List.
- Speak, in the middle of the bar, opens a conversation with the microphone on. While a session is on it says Listening, Resting, Working or Paused.
- On the Home Screen, touch and hold the app's icon: Speak and New Conversation.
- Preferences, Conversations: how many are kept and the room they take. Turn Keep Conversations off, ask something, and check that it is not on Home.

New in this build: pausing
- Tap Speak, then go to the Home Screen. Touch and hold the Dynamic Island, or look at the Lock Screen: mind. says "listening" and has Mic Off.
- Tap Mic Off. The orange dot at the top goes out, and the activity stays: "paused, the microphone is off", with Mic On and a cross.
- Tap Mic On, there or on the Lock Screen. It should say "listening" again without the app opening. Ask something aloud.
- If it says "open mind. to turn it on" instead, open the app: the microphone should turn on by itself. Please say when that happens, and whether the iPhone was locked.
- Tap the cross: the activity goes.
- In the app, tap the microphone button while it listens: it shows a crossed microphone, and the Live Activity stays. Touch and hold it for End the Session.

New in this build: asking
- A conversation grows from the bottom: the newest line is just above where you type.
- The question before a risky step has a filled Allow and a quiet Don't Allow. Allow is red when the step pays or deletes.

A model
- Preferences, Model: choose Claude and paste an API key, or choose Apple to use the model on this iPhone with no key.

Voice
- Tap Speak and allow the microphone and speech recognition. Ask a question aloud. The dot after "mind" moves with your voice.
- Ask a second question without tapping anything. Talk over an answer: it should stop talking and listen.
- Stay quiet for half a minute: it rests. Say "mind, are you there?" and it should wake.

Preferences
- Open Voice, Care, Conversations, Live Activity, The Pilot, How to Use and App Version. Try Light and Dark.

With the Pilot installed from a Mac
- Open mindPilot-Runner from the Home Screen: it shows an empty window, then mind. comes back.
- Ask "Open Calculator and add 2 and 3". Watch it work, and check the Live Activity on the Lock Screen.
- Ask for a setting far down Settings without using search. It should scroll a screen at a time and stop on it, not fly past.
- Ask for something that deletes, such as a note you made for this: it must stop and ask first. With another app in front the question comes in the Dynamic Island, with Allow in red. Tap Don't Allow there: nothing is deleted, and mind. does not open.
- Ask again and leave the question unanswered: after a quarter of a minute mind. opens and asks in its own sheet.
- Open mind. while it is working another app: the work pauses until you tap Continue.

# What to Test

mind. 1.0 (5): a new icon and opening, and Setup, for what it takes to get ready.

This build is the app alone. The part that works other apps, the Pilot, cannot come through TestFlight: a Mac installs it. Without it, everything here works except the last section.

New in this build: Setup
- Open the app and tap Speak. The first time after this update Setup comes up before the conversation, even with everything ready. The line under its title says what is missing, or Ready.
- Where It Thinks: choose Claude and paste an API key (Get an API Key opens the page that makes one), or Server and give an address and a model, or Apple for the model on this iPhone, which needs no key.
- Hearing You: if it says Not Asked Yet, tap Allow the Microphone and answer iOS's two questions. If it says Not Allowed, Allow in Settings leads there.
- Working Other Apps: whether the Pilot is running, and how it is started.
- With a model chosen there is a tick at the top right. Tap it: the conversation opens with the microphone on.
- Close the conversation and tap Speak again: it goes straight in. Setup is not in the way twice.
- Preferences, Model: tap Remove the Saved Key. Close Preferences and tap Speak: Setup comes up, says Needs an API Key, and has no tick. Close it.
- Still with no key, tap New Conversation, type a question and send. Setup comes up above the conversation. Close it: what you typed is still there. Send again, paste the key, tap the tick: the question is asked.
- Setup is also in Preferences, under Get Help.

Home
- Open the app from the Home Screen: the dot on its icon dissolves into Home, with no jump.
- On a new install Start is shown once. After that the app opens on Home, where each conversation is a card. Tap one: it opens where it stopped, and knows what was said.
- Touch and hold a card: Pin, Rename, Share, Delete. Try search and the arrange button in the bottom bar.
- Touch and hold the app's icon on the Home Screen: Speak and New Conversation.
- With VoiceOver on, close a conversation and go through Home: the frame should stand around each card.

Voice
- Tap Speak and ask a question aloud. The dot after "mind" moves with your voice. Ask a second without tapping anything. Talk over an answer: it should stop and listen.
- Stay quiet for half a minute: it rests. Say "mind, are you there?" and it should wake.

A lost network
- Ask a question and turn on Airplane Mode in Control Center before the answer comes. mind. says Waiting for the network. Turn it off within a minute: the answer comes, with nothing asked twice.

Pausing
- Tap Speak, then go to the Home Screen. Touch and hold the Dynamic Island, or look at the Lock Screen: mind. says "listening" and has Mic Off.
- Tap Mic Off: the activity stays and says paused, with Mic On and a cross. Mic On should carry on without the app opening. If it says "open mind. to turn it on", open the app, and please say whether the iPhone was locked.
- In the app, tap the microphone button while it listens to pause. Touch and hold it for End the Session.

Preferences
- Open Model, Voice, Care, Conversations, The Pilot, How to Use and App Version. Try Light and Dark.

With the Pilot installed from a Mac
- Open mindPilot-Runner from the Home Screen: it shows an empty window, then mind. comes back. Setup and Preferences should say the Pilot is ready.
- Ask "Open Maps": it opens at once, with no model asked.
- Ask "Open Calculator and add 2 and 3". Calculator opens at once. Watch it work, and check the Live Activity on the Lock Screen.
- Ask for a setting far down Settings without using search. It should scroll a screen at a time and stop on it.
- Make two notes and ask it to delete both: it must stop and ask before each. With another app in front the question comes in the Dynamic Island, Allow in red. Allow the first, tap Don't Allow for the second: that note stays, and mind. does not open.
- Leave such a question unanswered. After fifteen seconds mind. comes forward and asks in a sheet of its own: Don't Allow on the left and Allow on the right, with Allow in red. Pulling the sheet down refuses.
- Open mind. while it is working another app: the work pauses until you tap Continue.

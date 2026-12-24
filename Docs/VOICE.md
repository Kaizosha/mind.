# Voice

## An open microphone

With Keep Listening on, one tap opens the microphone and it stays open: through answers, through work in other apps, and through whatever takes the sound away for a while (a call, Siri, headphones coming and going). You can:

- say one thing after another, with no tap between;
- add to a task while it runs ("and make it for six people"), which reaches the model with the next screen;
- talk over an answer to cut it short;
- say "stop" to halt the work.

With Keep Listening off, each tap takes one request and closes the microphone at the first pause.

## Turning the microphone off

Off is a pause, not an end. Tap the microphone button, tap Mic Off in the Live Activity, or say "stop listening": the microphone closes, the orange dot at the top of the screen goes out, and the session stays. The Live Activity says "paused, the microphone is off". Mic On there turns it on again without opening the app, from the Lock Screen too, and so does the app's own button.

To end the session, tap the cross beside Mic On, or touch and hold the microphone button and choose End the Session. With Keep Listening off there is no session to keep: each tap is one request.

Mic Off in the Live Activity drops what was being said at that moment. The app's own button hands it over as a request, since there the words are on the screen to be seen.

While work is under way the Live Activity has both: Stop for the work, and a round button for the microphone.

If iOS will not open the microphone from the Lock Screen, the activity says "open mind. to turn it on", and opening the app turns it on.

## Resting, and the name

An open microphone hears the room: a television, people talking to each other. So after half a minute of quiet, mind. rests. Resting, it takes only what is said to it by name.

The name is "mind", an everyday word, so it counts only where a person would put a name:

| Said | Taken as |
|---|---|
| "Mind, what is on my calendar?" | A call: "what is on my calendar?" |
| "OK mind, open Maps" | A call: a word such as "ok", "so" or "well" may come first |
| "…hey mind, set a timer" | A call wherever it falls, after "hey", "hi", "hello" or "yo" |
| "Never mind", "I don't mind" | Not a call: the name is not at the start |
| "Mind you, it was late", "mind the gap" | Not a call: "you", "the", "if" and the like after it make a phrase of it |
| "Mind." and nothing more | It wakes, and waits to hear what for |

The rules are in `App/Voice/Hearing.swift` and are checked by `Tests/VoiceTests.swift`.

What happens after a quiet spell is a choice in Preferences, under Voice: wait for the name (the default), keep taking everything, or close the microphone.

## Where the sound goes

Speech is turned into words by the iPhone's own recognizer. Where the iPhone can do that itself it is made to (`requiresOnDeviceRecognition`), so the sound goes nowhere. On an iPhone or in a language where it cannot, Apple's speech service does it, as it does for dictation.

While mind. rests, what it hears is made out on the iPhone, only far enough to tell whether it was said to it. What was not is dropped: it is not kept, not shown, and not sent to a model. A resting microphone also passes sound to the recognizer only when there is a voice in it.

mind. rests only where the iPhone makes out speech itself. Where it cannot, the microphone is closed after the quiet spell instead, so that a room is never sent to a speech service.

Words said to mind. go to the model you chose, as typed words do.

## Words it acts on at once

No model is asked about these. They are in `App/Voice/Spoken.swift`.

| Said | What happens |
|---|---|
| "stop", "cancel", "never mind", "hold on", "that's enough", "mind, stop" | The work stops. While something is being done, "stop" is acted on before you have finished saying it. |
| "that's all", "goodbye", "I'm done" | It rests until called by name. |
| "stop listening", "mic off", "close the microphone" | The microphone is turned off and the session is kept. Mic On in the Live Activity turns it on again. |
| "no", "don't", "don't do that", to a step waiting to be allowed | The step is refused. |

There is no word that allows a step. Something that sends, pays or deletes is allowed by hand: with Allow in the app, or with Allow in the Live Activity.

## Its own voice

Answers are read aloud when Read Answers Aloud is on. So that mind. does not hear itself, its voice is kept out of what the microphone hears: by the iPhone's own echo cancelling where that works, by the audio engine's voice processing otherwise, and not at all when the voice comes out of headphones, where there is nothing to keep out. Where it cannot be kept out, the microphone is held while mind. speaks.

## The keeper of sound

Three things want the audio session: the microphone, the voice, and the silence that keeps the app running while it works another app. `App/Voice/Air.swift` is the only thing that touches the session. Each part says what it needs and when it needs it no longer, the session is shaped for everything needed at once, and it is let go only when nothing needs it. `Air` also brings the sound back after a call, Siri or another app has taken it.

## Stopping without a word

- The Stop button in the conversation, on the Lock Screen and in the Dynamic Island.
- The volume buttons, when Volume Buttons Stop the Work is on in Preferences, under Care.
- Opening mind. while it works another app pauses the work until you say to go on.

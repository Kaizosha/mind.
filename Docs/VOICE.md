# Voice

What a person says to mind., and what it says back, is in the manual: [Voice](../Manual/08-voice.md) and [Stopping It](../Manual/14-stopping-it.md). This page is how it is made.

## The name

Whether "mind" was a call or only a word is decided in `App/Voice/Hearing.swift` and checked by `Tests/VoiceTests.swift`. The manual has what is taken as what.

## Words it acts on at once

"Stop", "that's all", "stop listening", and "no" to a step that waits: no model is asked about these. They are in `App/Voice/Spoken.swift`. There is no word that allows a step, and none is to be added.

## Where the sound goes

Speech is turned into words by the iPhone's own recognizer. Where the iPhone can do that itself it is made to (`requiresOnDeviceRecognition`), so the sound goes nowhere. On an iPhone or in a language where it cannot, Apple's speech service does it, as it does for dictation.

While mind. rests, what it hears is made out on the iPhone, only far enough to tell whether it was said to it. What was not is dropped: it is not kept, not shown, and not sent to a model. A resting microphone also passes sound to the recognizer only when there is a voice in it.

mind. rests only where the iPhone makes out speech itself. Where it cannot, the microphone is closed after the quiet spell instead, so that a room is never sent to a speech service.

Words said to mind. go to the model you chose, as typed words do.

## Its own voice

Answers are read aloud when Read Answers Aloud is on. So that mind. does not hear itself, its voice is kept out of what the microphone hears: by the iPhone's own echo cancelling where that works, by the audio engine's voice processing otherwise, and not at all when the voice comes out of headphones, where there is nothing to keep out. Where it cannot be kept out, the microphone is held while mind. speaks.

## The keeper of sound

Three things want the audio session: the microphone, the voice, and the silence that keeps the app running while it works another app. `App/Voice/Air.swift` is the only thing that touches the session. Each part says what it needs and when it needs it no longer, the session is shaped for everything needed at once, and it is let go only when nothing needs it. `Air` also brings the sound back after a call, Siri or another app has taken it.

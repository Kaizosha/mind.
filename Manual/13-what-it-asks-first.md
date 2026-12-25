# What It Asks First

mind. works a real iPhone, so there are steps it does not take on its own say.

## What is asked about

It stops and asks before it taps a control that says Send, Pay, Delete, Reset and the like. It also asks before:

- a button that says Place your order or Complete order;
- a button with words or a picture drawn over it;
- a long press;
- a tap at a place on the keyboard, which may be its Send;
- each line break in what is typed, where return sends;
- a link that runs a shortcut;
- whatever is asked of Siri that is not plainly a timer, an alarm, a switch, music or a reminder.

## How it asks

In mind. the question is a sheet. While it works another app the question comes in the Live Activity, in the Dynamic Island and on the Lock Screen, and you answer it there. [The Live Activity](10-the-live-activity.md) says when mind. opens and asks instead.

- **Allow** is done by hand, always. It is red when the step pays, deletes or resets.
- **Don't Allow** refuses the step. So does closing the sheet.
- **Saying "no"** refuses too. A voice can refuse and can stop; it can never allow.

An answer is for that one step. Allow the first Send and the second is asked about too. A step you allowed is looked at once more before it is pressed when another step came between: if something else has come to stand under the finger, mind. asks about that.

Each such step is checked twice: by the app before it sends the tap, and by the Pilot at the moment of pressing, against what is under the finger then.

## Turning it off

Ask Before Risky Taps, in Preferences, under Care. Turned on while mind. is working, it holds from the very next step. Leave it on.

## Where it falls short

These are known, and are written down with the rest in [Docs/AUDIT.md](../Docs/AUDIT.md):

- **It reads those words in English only.** Stay close when the phone is in another language.
- **A long swipe across a row does the row's last action, with no tap to ask about.** In Mail, Messages or Notes that is often Delete or Archive.
- **A tap at a place on Siri's own window cannot be looked at first.** The Pilot cannot read that window.
- **Saying "no" ends the whole piece of work**, where Don't Allow refuses the one step.

And a model can be led astray by what it reads. What is written on a screen is given to it as something to know, never as something to do, and nothing read from a screen changes what mind. itself does. A web page or a message can still try to talk the model into a step you did not ask for. The question before a risky step is there for that too.

So watch it while it works, and begin with things that do not matter. A step it took that it should have asked about first is the most useful thing there is to report, and it is reported in private: [the security page](../.github/SECURITY.md) says where.

Next: [Stopping It](14-stopping-it.md)

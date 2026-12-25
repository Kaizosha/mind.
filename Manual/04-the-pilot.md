# The Pilot

mind. is the part that listens and thinks. The Pilot is the part that looks at the screen and touches it.

## Why there are two

An app on iOS cannot see or touch another app. Apple's UI testing can, on an iPhone that has Developer Mode on and trusts the developer. So the Pilot is a UI test that never ends, inside the runner app Xcode wraps every UI test in. On the Home Screen it is called `mindPilot-Runner`.

Two things follow from that, and neither can be designed away:

- **Only a Mac can install it.** A UI-test runner is signed for development. It cannot be put on the App Store or TestFlight.
- **It needs Apple's testing tools loaded on the iPhone.** A Mac loads them the first time the Pilot is started, and a restart of the iPhone unloads them. After a restart the Pilot needs the Mac once more.

## Starting it

```sh
Scripts/pilot start                      # the simulator named mind iPhone, or else one that is running
Scripts/pilot start phone                # the iPhone paired with this Mac
Scripts/pilot start "My iPhone"          # the iPhone or simulator with that in its name
Scripts/pilot start phone --pilot-only   # the Pilot alone, for an iPhone that has mind. from TestFlight
Scripts/pilot try                        # one small harmless task, with a stand-in for the model
Scripts/pilot ask "Which iOS is this?"   # any task, with the model set in mind., and how it went
Scripts/pilot status
Scripts/pilot stop
Scripts/pilot devices
```

**On an iPhone** the script builds both programs, installs them, and opens the Pilot. The iPhone has to be unlocked, on the same Wi-Fi as the Mac or on a cable, with Developer Mode on. The first time, iOS asks for the passcode to allow UI automation, and the developer may need trusting in Settings, General, VPN & Device Management.

From then on the Mac is not needed. Opening the Pilot's app is all it takes to start it: Apple's test tools find the test inside and run it, and the Pilot puts mind. back in front. A build of mind. made on a Mac opens it for you whenever you ask for something and the Pilot is not running: the screen shows the Pilot's empty window for a moment, then mind. comes back. A build from TestFlight, which only Kaizōsha's own testers have, may not open another app, so there `mindPilot-Runner` is opened from the Home Screen by hand.

Once started it stays in the background. Swiping it away in the app switcher stops it.

**In a simulator** the Pilot is a test the Mac holds up, and it stops when the Mac sleeps or `Scripts/pilot stop` is run. `try` and `ask` start it when it is not running.

Preferences says how it stands, in its first row: The Pilot Is Ready, or The Pilot Is Not Running. The Pilot, under Get Help there, follows it and says how to start it.

## When it needs the Mac again

- After the iPhone has been restarted.
- To install a new build.
- When its signing has run out: a year after it was installed with a paid developer account, a week with a free one.

Unlock the iPhone, have it on the Mac's Wi-Fi or a cable, and run `Scripts/pilot start phone`.

## While it works

It works in other apps while mind. stays in the background. Come back to mind. to pause it.

While the Pilot runs, iOS says so on the screen, with the words Automation Running. That notice is iOS's own, and mind. leaves it alone.

## Who it answers

On an iPhone, only the mind. beside it. The Pilot listens inside the iPhone and not on the network, and takes no request from a web page. Each time mind. starts it makes a new key, which a UI test can read and another app cannot, and the Pilot refuses anything that does not carry it.

How it looks at a screen, how it touches and what it answers are in [Docs/PILOT.md](../Docs/PILOT.md).

Next: [Setup](05-setup.md)

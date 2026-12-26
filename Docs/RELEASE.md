# Release

mind. is a tool for developers, and it is given out as source. `main` is the release: whoever has a Mac builds it and puts it on an iPhone of their own. It is not on the App Store, and nothing of it is sent there. What makes it useful runs under Apple's testing tools, which the App Store does not allow an app to depend on.

## From source

[Building and Installing](../Manual/03-building-and-installing.md) has every step, from the clone to the first trial. One command does the work:

```sh
Scripts/pilot start phone
```

It builds the app and the Pilot, installs both, and opens the Pilot. That is the whole of mind., and there is no other way to have all of it.

## Before a version

- A CHANGELOG entry, and the version's What's New in `App/AppContent.swift`.
- `Scripts/check` passing.
- A trial on an iPhone: `Scripts/pilot start phone`, then `Scripts/pilot try phone`.

## TestFlight, for its maker alone

Nobody needs TestFlight to use mind. It is a convenience for the iPhone of the person who makes it, and `ship.json` names the one group a build goes to, which is theirs. The kit's tool does it, as for every Kaizōsha app:

```sh
python3 ../InterfaceKit/Scripts/ship.py check    # says what would ship, and what stands in the way
python3 ../InterfaceKit/Scripts/ship.py bump     # next build number; commit and push
python3 ../InterfaceKit/Scripts/ship.py all      # check, archive, upload, TestFlight
```

`ship.py` ships only a clean checkout whose HEAD is pushed, so every TestFlight build is a commit on `main`. It archives, uploads, waits for processing, fills What to Test from `Docs/WHAT-TO-TEST.md`, which may have 4,000 characters, and adds the build to the group. It never submits for App Review. The App Store Connect key stays on the Mac, in `~/.appstoreconnect`.

TestFlight hangs on the app's record in App Store Connect, so the record stays. It holds a version 1.0 that was never submitted, and the last thing `ship.py` does is to choose the new build for that draft. Nothing is sent by it.

### What a TestFlight build is

The app alone. The Pilot is a UI-test runner, signed for development, and TestFlight does not carry one. Such a build listens, answers and keeps conversations, and cannot work other apps until a Mac with this repository installs the Pilot beside it:

```sh
Scripts/pilot start phone --pilot-only
```

Two differences from a build made on a Mac remain:

- **It cannot start the Pilot itself.** Opening another app that has no address to be opened by takes a call iOS does not make public. That call is compiled only into builds made on a Mac for an iPhone (`DEBUG` in `App/Phone/PilotStarter.swift`). A shipped build has no trace of it, so when the Pilot is not running the app asks the person to open `mindPilot-Runner` from the Home Screen.
- **The Pilot still needs the Mac** after the iPhone is restarted, and when its signing runs out.

### When Apple refuses an upload

An upload that Xcode hands over without complaint can still be refused while Apple processes it. The build then never appears, and `ship.py testflight` goes on saying `NOT YET LISTED` until it gives up. Ask what became of it (6851802039 is mind. in App Store Connect):

```sh
python3 ../InterfaceKit/Scripts/asc.py GET '/v1/apps/6851802039/buildUploads?limit=3'
```

Each upload has a `state`, and one that was refused lists its `errors`. 1.0 (3) was refused with code 90626: a description shown in Shortcuts said "on this iPhone", and those words may not name a device. `Tests/ShortcutsTests.swift` keeps them from it. Mend what is named, take the next build number with `ship.py bump`, and upload again.

## Identifiers

| | |
|---|---|
| App | `org.kaizosha.mind` |
| Live Activity | `org.kaizosha.mind.Activity` |
| Pilot | `org.kaizosha.mind.Pilot.xctrunner` |
| Keychain | `org.kaizosha.mind.keys`. A key saved under the app's first identifier, `org.kaizosha.Freefall`, is found through the keychain group listed in `App/mind.entitlements` and carried over the first time it is read. |

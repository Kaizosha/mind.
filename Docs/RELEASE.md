# Release

mind. ships to TestFlight with the kit's tool, like every Kaizōsha app.

```sh
python3 ../InterfaceKit/Scripts/ship.py check    # says what would ship, and what stands in the way
python3 ../InterfaceKit/Scripts/ship.py bump     # next build number; commit and push
python3 ../InterfaceKit/Scripts/ship.py all      # check, archive, upload, TestFlight
```

`ship.py` ships only a clean checkout whose HEAD is pushed, so every TestFlight build is a commit on `main`. It archives, uploads, waits for processing, fills What to Test from `Docs/WHAT-TO-TEST.md`, and adds the build to the internal TestFlight groups. It never submits for App Review. The App Store Connect key stays on the Mac, in `~/.appstoreconnect`.

## Before the first build

App Store Connect needs three things, once.

1. **The identifiers**, `org.kaizosha.mind` and `org.kaizosha.mind.Activity`, registered with the developer account. A build for an iPhone does not do this: it signs with the team's wildcard profile and registers nothing. Register them under Certificates, Identifiers & Profiles, or with the kit's client:

   ```sh
   python3 ../InterfaceKit/Scripts/asc.py POST /v1/bundleIds '{"data": {"type": "bundleIds", "attributes": {"identifier": "org.kaizosha.mind", "name": "mind", "platform": "UNIVERSAL"}}}'
   ```

2. **A record of the app**, which only a person can make: the API does not. In App Store Connect, under Apps, add a new app for iOS with the bundle identifier `org.kaizosha.mind`. The house's apps are named Kaizōsha and then their own name.
3. **An internal TestFlight group** on that record, with its testers in it. `ship.py` adds each build to every internal group the app has, and a new record has none.

## Before every build

- A CHANGELOG entry, and the version's What's New in `App/AppContent.swift`.
- `Docs/WHAT-TO-TEST.md`: at most 4,000 characters, steps a tester can follow.
- `Scripts/check` passing.
- A trial on an iPhone: `Scripts/pilot start phone`, then `Scripts/pilot try phone`.

## When Apple refuses an upload

An upload that Xcode hands over without complaint can still be refused while Apple processes it. The build then never appears, and `ship.py testflight` goes on saying `NOT YET LISTED` until it gives up. Ask what became of it (6851802039 is mind. in App Store Connect):

```sh
python3 ../InterfaceKit/Scripts/asc.py GET '/v1/apps/6851802039/buildUploads?limit=3'
```

Each upload has a `state`, and one that was refused lists its `errors`. 1.0 (3) was refused with code 90626: a description shown in Shortcuts said "on this iPhone", and those words may not name a device. `Tests/ShortcutsTests.swift` keeps them from it. Mend what is named, take the next build number with `ship.py bump`, and upload again.

## What a TestFlight build is

Only the app ships. The Pilot is a UI-test runner, signed for development, and neither TestFlight nor the App Store carries one. So a tester who has only the TestFlight build can open mind., talk to it, set up a model and have a conversation with it, and it can answer what it knows. It cannot work other apps until a Pilot is on the phone.

To give a TestFlight build its hands, a Mac with this repository installs the Pilot beside it:

```sh
Scripts/pilot start phone --pilot-only
```

Two differences from a build made on a Mac remain:

- **It cannot start the Pilot itself.** Opening another app that has no address to be opened by takes a call iOS does not make public. That call is compiled only into builds made on a Mac for an iPhone (`DEBUG` in `App/Phone/PilotStarter.swift`). A shipped build has no trace of it, so when the Pilot is not running the app asks the person to open `mindPilot-Runner` from the Home Screen.
- **The Pilot still needs the Mac** after the iPhone is restarted, and when its signing runs out.

This is also why mind. is for TestFlight and for your own devices, and is not an App Store app as it stands: what makes it useful runs under Apple's testing tools, which the App Store does not allow an app to depend on. It is why the source is open: anyone with a Mac can build it for an iPhone of their own, as [the manual](../Manual/03-building-and-installing.md) says. Its record has a listing all the same, and nothing of it has been submitted: [APP-REVIEW.md](APP-REVIEW.md) says what is in it and what is left to do, and [LISTING.md](LISTING.md) has its words.

## Identifiers

| | |
|---|---|
| App | `org.kaizosha.mind` |
| Live Activity | `org.kaizosha.mind.Activity` |
| Pilot | `org.kaizosha.mind.Pilot.xctrunner` |
| Keychain | `org.kaizosha.mind.keys`. A key saved under the app's first identifier, `org.kaizosha.Freefall`, is found through the keychain group listed in `App/mind.entitlements` and carried over the first time it is read. |

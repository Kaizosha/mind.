# Troubleshooting

## The Pilot Is Not Running

- **After the iPhone was restarted** it needs the Mac once: unlock the iPhone, have it on the Mac's Wi-Fi or a cable, and run `Scripts/pilot start phone`.
- **Otherwise** ask for something, and a build made on a Mac starts it. Or open `mindPilot-Runner` from the Home Screen.
- **iOS asked for the passcode and nobody answered.** The question goes away and the Pilot is not running. Run `Scripts/pilot start phone` again and enter the passcode on the iPhone.
- **The developer is not trusted.** Settings, General, VPN & Device Management.
- **Its signing has run out**: a year after it was installed with a paid team, a week with a free one. Run `Scripts/pilot start phone` again.
- **mind. says the Pilot was stuck.** A Pilot stuck on one step for too long leaves, so that it can be started afresh. Try again in a minute.

## The build will not sign

Put your own `team` and `bundleId` in `app.json` and run `python3 Scripts/generate-project.py`. The ones in the repository sign for Kaizōsha alone.

## Xcode says the entitlements file was modified during the build

It was not. Xcode keeps the plan of a build, and in it the moment that file was last written. In a folder that iCloud keeps, as Desktop and Documents often are, iCloud now and then sets a file's time again, off by less than a millionth of a second, and Xcode then takes the file for one that changed in the middle of the build. It says so at every build until the plan is made again. Remove the plans and build once more:

```sh
rm -rf ~/Library/Developer/Xcode/DerivedData/mind-build/Build/Intermediates.noindex/XCBuildData/*.xcbuilddata
```

For a build made in Xcode itself, Clean Build Folder does the same. A folder that iCloud does not keep spares you this.

## The script cannot choose a device

- **More than one iPhone is paired with the Mac.** Name the one you mean. `Scripts/pilot devices` lists what there is.
- **No simulator is running.** Start one from Xcode, or name an iPhone.

## It does not hear me

- **The microphone or speech recognition was refused.** Only the Settings app can allow it again: turn both on there, under mind. Setup has a button that leads there.
- **It is resting.** After half a minute of quiet it takes only what is said to it by name: begin with "mind", or say "hey mind". After a Quiet Spell, in Preferences, under Voice, changes that.
- **The microphone is off.** The wide button beneath Home says Paused. Tap it, or tap Mic On in the Live Activity.

## It wakes when nobody called it

"Mind" is an everyday word, so it counts only at the start of what is said, or after "hey". If the room keeps waking it, choose Close the Microphone under After a Quiet Spell, or turn Keep Listening off.

## It keeps going wrong

- Choose Careful under Speed, in Preferences, under Model.
- Turn Send Screenshots on, and Sharper Screenshots for small print.
- Use a more able model. The one on the iPhone is far smaller.
- An app that tells the accessibility system little, a game for instance, is worked from the screenshot alone, and less surely.

## It stopped and said where it got to

The model had been asked as many times as Steps a Request allows. Raise it in Preferences, under Care, or ask again in the same conversation.

## It says it is waiting for the network

It goes on when the network is back, for up to a minute.

## A server does not answer

- Give the address up to its `/v1`.
- A plain-HTTP address is taken only for a computer on your own network. Anything else has to be HTTPS.
- iOS asks once for leave to reach devices on your network. If that was refused, it is allowed again in the Settings app, under Privacy & Security, Local Network.
- Look Up Models at an address that answers with a web page says that the operation could not be completed. The address gave no list of models.

## A key I corrected is not used

Begin a new conversation. This is number 19 in [Docs/AUDIT.md](../Docs/AUDIT.md).

## I asked for an app that is not on the iPhone

iOS offers to restore it, and while that offer is up the Pilot cannot see mind. Close the offer by hand.

## `Scripts/check` ended with exit code 3

It was stopped for the Mac's sake, because the disk was nearly full. It says nothing about the source.

## Something else

The bugs that are known are in [Docs/AUDIT.md](../Docs/AUDIT.md).

- **For help**, ask in [Discussions](https://github.com/Kaizosha/mind./discussions).
- **For a bug you have seen for yourself**, [open an issue](https://github.com/Kaizosha/mind./issues/new/choose).
- **A step it took that it should have asked about first**, and **a weakness that could be used against someone's iPhone**, are reported in private. [The security page](../.github/SECURITY.md) says where.

Next: [FAQ](19-faq.md)

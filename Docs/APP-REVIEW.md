# App Review notes

How mind. 1.0 stands against the App Review Guidelines, what is in App Store Connect for it, and what is left for the account's owner. Nothing has been submitted, and none of the tools here submit.

## Where it stands

mind. is not an App Store app as it stands. What it was made for, working other apps, is done by the Pilot, which runs under Apple's UI testing and cannot be distributed ([Release](RELEASE.md)). The app the App Store would carry listens, answers with the model the person chose, and keeps conversations. Asked to do something in another app, it says that the Pilot is not running. A reviewer would most likely refuse that, as unfinished (2.1) or for what it leans on (2.5.1).

The listing was filled in all the same, on December 24, 2026, so that the record is whole and a version that can stand alone has a listing to start from. The description says plainly what the download does and what it does not.

## Must be done before submitting

Only the account's owner can do these.

| Item | Why | State |
|---|---|---|
| Decide what is submitted | As above. | Open. |
| Answer App Privacy, and publish it | 5.1.1. The API used here can neither read nor write it. The privacy manifest declares no collected data and no tracking, and Kaizōsha receives nothing from the app. What is asked goes to the model the person chose, under their own key. | Not answered. |
| Give a contact for App Review | A version cannot be submitted without a name, a phone number and an email. | Missing. The notes are filled. |
| Give a reviewer a model | To try it a reviewer needs Apple Intelligence on their device, or a key. A key for them goes in the notes, and is the owner's to make. | Open. |
| Confirm what was declared | The age rating answers, the content rights answer, the price and the territories were chosen while the listing was filled, as below. They are the owner's statements to Apple. | To confirm. |
| Look at the icon again | A dot in a ring in a ring of beads, the way a thing that is live is drawn, and close to the glyph Apple uses for Live Photos. The Human Interface Guidelines keep images "confusingly similar" to Apple's symbols out of app icons. | Open. |

## In App Store Connect now

| Item | State |
|---|---|
| Name and subtitle | Kaizōsha mind. and "Speak your mind." |
| Category | Productivity, then Utilities. |
| Age rating | 12+ on the record, which is 13+ on iOS 26 and later by Apple's table. Declared as an assistant whose model the person chooses, and which can therefore speak of anything: infrequent medical or treatment information, profanity or crude humor, mature or suggestive themes, references to alcohol, tobacco or drugs, sexual content or nudity, horror or fear themes, cartoon or fantasy violence, realistic violence, and guns or other weapons; health or wellness topics; and nothing else. Claude, ChatGPT and Gemini declare much the same. |
| Content rights | Declared as showing third-party content, which is what a model says. |
| Price | Free. The United States is the base territory. |
| Availability | All 175 countries and regions, and new ones as they come. |
| Description, promotional text, keywords, review notes | In [LISTING.md](LISTING.md). |
| Links | `kaizosha.org/privacy`, `kaizosha.org/contact` and `kaizosha.org`, which answered on December 24, 2026. |
| Copyright and release | 2026 KAIZOSHA PRIVATE LIMITED. Manual: after approval it waits to be released by hand. |
| Screenshots | Six for the 6.9-inch iPhone and six for the 13-inch iPad, from the screen tour, with its made-up conversations. |
| Build | 1.0 (4), chosen for the version by `ship.py`. 1.0 (3) was refused as it was uploaded. |
| Not filled | App Privacy, the review contact, accessibility labels, and anything for TestFlight's external testing. Apple's standard license agreement applies. |

## In the build

| Guideline | What the app does |
|---|---|
| 2.1 Completeness | There is no account. With a model set it listens, answers and keeps conversations. Its first purpose does nothing without the Pilot. |
| 2.3 Accurate metadata | The description says, under WORKING OTHER APPS, that the Pilot is not part of the download, and that the pictures show mind. with it. Start still says "say it, and your iphone does it", and the first answer in How to Use describes work the download alone cannot do. |
| 2.5.1 Public APIs | What ships uses public APIs only. The one private call, which opens the Pilot, is compiled into Debug builds alone, and the archives of 1.0 (3) and 1.0 (4) were searched and have no trace of it. The Pilot, which is built on XCTest's own classes, does not ship. |
| 2.5.4 Background audio | The audio background mode keeps the microphone open in other apps during a session the person started. The Live Activity shows it, with Mic Off to close the microphone and a cross to end the session. |
| 2.5.14 Recording | The microphone opens when Speak is tapped or the Talk to mind. shortcut is run, with the system's indicator showing. What is heard is turned into words and never kept as sound. |
| 3.1 Payments | The app is free and sells nothing. Claude is paid for by the person, to Anthropic, on their own account. The app says where a key is made (platform.claude.com) and links to no purchase. |
| 5.1.1 Data collection | No account, and no server of Kaizōsha's. The privacy manifest declares no collected data and no tracking. |
| 5.1.2 Data use and third-party AI | What is asked, what was said before in the conversation, and what is on the screen while it works another app go to the model the person chose: to Anthropic under their own key, to the server they named, or nowhere for Apple Intelligence. Nothing goes to Claude until a key has been given. The model page and How to Use say all this; there is no sheet that asks leave before the first request. |
| 5.2 Other people's names | The listing names Claude, Anthropic, OpenAI, Ollama and Apple Intelligence to say what the app works with, and says it is affiliated with none of them. |
| Export compliance | `ITSAppUsesNonExemptEncryption` is false. |

## Taking the screenshots again

The pictures are the screen tour's (`UITests/ScreenTour.swift`), which opens every screen with the made-up conversations of `MIND_LIBRARY=sample`. The App Store takes an iPhone at 1320 by 2868, which is an iPhone 17 Pro Max, and an iPad at 2064 by 2752, which `mind iPad` is.

```sh
xcrun simctl create "mind iPhone Max" "iPhone 17 Pro Max"
TEST_RUNNER_MIND_PICTURES=/tmp/mind-pictures xcodebuild test -project mind.xcodeproj -scheme mind \
    -destination "platform=iOS Simulator,name=mind iPhone Max" \
    -derivedDataPath "$HOME/Library/Developer/Xcode/DerivedData/mind-build" -only-testing:mindUITests/ScreenTour
xcrun simctl delete "mind iPhone Max"
```

A simulator takes about 2.5 GB once it has started: make room first, and delete it afterwards. For the iPad, name `mind iPad` as the destination.

The six on the record are Start, Home, a conversation, Home as a list, search and How to Use. On the iPad the arrange menu stands in for How to Use, where the logo of Start shows through the sheet.

A picture is filed in three steps with `asc.py`: `POST /v1/appScreenshots` reserves it in its set with its name and size, its bytes are `PUT` to the address that comes back, and `PATCH /v1/appScreenshots/<id>` says `uploaded` with the file's MD5. The sets are named in [LISTING.md](LISTING.md).

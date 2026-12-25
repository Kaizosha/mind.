# FAQ

## Is it on the App Store?

No, and it cannot be. What lets mind. see and touch other apps is the Pilot, a UI-test runner, which only a Mac with Xcode can put on an iPhone. The App Store gives an app no way to work another app. So it comes as source.

## What does it cost?

Nothing. It is open source, under the [MIT license](../LICENSE). The model may cost: Claude is charged to your own account by Anthropic, a server costs whatever it costs, and Apple Intelligence costs nothing.

## Is it safe to let it work my iPhone?

It works a real iPhone with your accounts on it, and it is one person's app. It stops and asks before a step that sends, pays, deletes or resets, and allowing is always done by hand. The ways in which that is known to fall short are in [What It Asks First](13-what-it-asks-first.md). Watch it while it works, and begin with things that do not matter.

## Does Kaizōsha see what I do?

No. mind. has no account, no analytics and no server of its own. [What Leaves Your iPhone](15-what-leaves-your-iphone.md) says where things go.

## Does it listen all the time?

Only while a session is on, and iOS shows its orange dot while the microphone is open. After half a minute of quiet it rests, and what it hears then is made out on the iPhone and dropped unless it is said to mind. by name. Mic Off closes the microphone.

## Do I need the Mac every day?

No. Once the Pilot is installed and started, the Mac is not needed until the iPhone is restarted, a new build is installed, or the signing runs out.

## Why does my iPhone say Automation Running?

That is iOS's own notice that a UI test is running, which is what the Pilot is. mind. leaves it alone.

## Can it use a model of my own?

Yes: any server that speaks OpenAI's chat completions with tools, such as Ollama on a computer on your network. An open model on the iPhone itself is not built, because iOS gives no GPU to an app that is not in front.

## Does it work on an iPad?

The app runs on an iPad, and its checks run on one. An iPad as the device being worked has not been tried.

## Does it work without the Pilot?

It answers what you ask, and works no other app.

## Who makes it?

Kon, at Kaizōsha. mind. is an app of its own: it is not made by, or connected to, Anthropic, OpenAI or Apple.

## May I give out a version of my own?

Yes, under the MIT license. Give it a name and an icon of its own.

## How do I report a bug, or suggest something?

[Open an issue](https://github.com/Kaizosha/mind./issues/new/choose) for a bug you have seen for yourself. Bring an idea or a question to [Discussions](https://github.com/Kaizosha/mind./discussions). A step it took that it should have asked about first, or a weakness, goes where [the security page](../.github/SECURITY.md) says.

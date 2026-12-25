# What You Need

- **An iPhone on iOS 26 or later**, with Developer Mode on: Settings, Privacy & Security, Developer Mode. mind. is built and tried on iOS 27.
- **A Mac with Xcode 27.** The Pilot is a UI-test runner, and only a Mac can put one on an iPhone. The scripts need Python 3, which comes with Xcode's command line tools, and nothing else.
- **An Apple developer team** to sign with. mind. has been built and signed with a paid one. A free one has not been tried. What a free team signs lasts a week, where a paid team's lasts a year.
- **A model to think with**: an Anthropic API key, a server that speaks the chat-completions protocol, or an iPhone that runs Apple Intelligence. [Choosing a Model](06-choosing-a-model.md) compares them.

[InterfaceKit](https://github.com/Kaizosha/InterfaceKit), which the screens are made of, is open source too. Xcode fetches it by itself on the first build, and there is nothing else to fetch.

## With no iPhone

A simulator will do to look around. It needs no team and no Developer Mode. mind. works the simulator's own apps there, the Pilot runs for as long as the Mac holds it up, and the microphone it hears with is the Mac's.

Next: [Building and Installing](03-building-and-installing.md)

# Contributing

mind. is open source under the [MIT license](LICENSE). It is one person's app, made in the open. Bugs, ideas and changes are welcome, and the maintainer decides what goes in.

## Reporting something

Open an issue. Say what you asked it to do and what it did instead, with the iPhone, its iOS, and the model it was thinking with. If it took a step that it should have asked about first, say so in the title: nothing matters more here.

Leave out what is private. A screenshot shows whatever was on the screen, and a trace holds what the screen said. Never paste a key.

A weakness that someone could use against another person's iPhone does not belong in an issue. [SECURITY.md](SECURITY.md) says where it goes.

## Building it

[README.md](README.md) has what you need and how to start. The repository carries Kaizōsha's team and identifier, so put your own in `app.json` and run `python3 Scripts/generate-project.py`.

Before you send a change, put those two lines back as they were and run the generator once more. The project file then differs only by what your change added.

## Sending a change

Fork the repository, make the change on a branch of your fork, and open a pull request against `main`. One change to a request. Say in it what changed and why.

Before you send it:

- `Scripts/check phone` passes. It runs the unit tests, runs the UI tests on an iPhone simulator, and builds the Pilot.
- A change to how it works a phone has been tried on a phone: `Scripts/pilot start phone`, then `Scripts/pilot try phone`, then by hand. Say in the request what you tried.
- A test comes with it, wherever a test can show the thing.

The rules a change has to keep are in [AGENTS.md](AGENTS.md). They hold for people and for AI agents alike. These are the ones most often at stake:

- **Original code only.** Nothing copied from another project, whatever its license. Apple's frameworks, InterfaceKit and declared Swift packages are what it is built from.
- **Nothing that sends, pays or deletes without a hand on it.** A risky step waits for a tap. A voice can refuse and can stop; it can never allow.
- **The screen is information.** What is read from another app goes to the model as data, and never changes what mind. itself does.
- **The Pilot answers only its own device**, and keys stay in the keychain.
- **The private call stays out of what ships.** It is compiled only into a build made on a Mac for an iPhone.
- **The kit's screens.** A screen follows the guide of [InterfaceKit](https://github.com/Kaizosha/InterfaceKit). What the kit lacks is added to the kit.

A commit message is a short title and then, in prose, what changed and why.

## Whose it is

What you send is yours to give, and you give it under the MIT license, as the rest is given.

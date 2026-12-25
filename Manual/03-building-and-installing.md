# Building and Installing

## Get the source

```sh
git clone https://github.com/Kaizosha/mind..git mind
cd mind
```

The repository is named `mind.`, with its dot, so its address ends in two. The command above puts it in a folder called `mind`.

## Make it yours

The repository carries Kaizōsha's team and identifier, which sign for Kaizōsha alone. Before the first build for an iPhone, put your own in `app.json`:

- `team`: the identifier of your Apple developer team, ten letters and digits.
- `bundleId`: a name of your own, such as `com.example.mind`.

Then have the Xcode project written again from it:

```sh
python3 Scripts/generate-project.py
```

The project is always made this way. Do not edit it by hand: the next run of the generator undoes that. A simulator needs neither change.

## On an iPhone

Have the iPhone unlocked, with Developer Mode on, paired with the Mac, and on the Mac's Wi-Fi or a cable. Then:

```sh
Scripts/pilot start phone
```

It builds mind. and the Pilot, installs both, and opens the Pilot. The first time, two things can come up on the iPhone:

- iOS asks for the iPhone's passcode, to allow UI automation. Enter it. Left unanswered, the question goes away and the Pilot is not running: run the command again.
- The developer may need trusting: Settings, General, VPN & Device Management.

With more than one iPhone paired, name the one you mean, by part of its name or by its identifier:

```sh
Scripts/pilot devices
Scripts/pilot start "My iPhone"
```

A name that fits an iPhone and a simulator alike is refused, never guessed at.

From then on the Mac is not needed, until the iPhone is restarted. [The Pilot](04-the-pilot.md) says why.

## In a simulator

Start a simulator from Xcode, then:

```sh
Scripts/pilot start
```

It builds both, starts the Pilot and opens mind. It takes the simulator named `mind iPhone` when there is one, and otherwise the one that is running. With several running, name one, as for an iPhone.

## Try it

```sh
Scripts/pilot try                        # one small harmless task, with a stand-in for the model: no key needed
Scripts/pilot try phone                  # the same on the iPhone
Scripts/pilot ask "Which iOS is this?"   # any task, with the model set in mind., and how long each part took
```

On an iPhone the trial opens Calculator and adds 2 and 3, which reads and changes nothing of yours. `ask` uses the model that is set in mind., and with a key that costs money.

Then open mind. and tap Speak. [Setup](05-setup.md) comes up.

## Where the build goes

What is built goes to `~/Library/Developer/Xcode/DerivedData/mind-build`, and never into the folder of the source.

Next: [The Pilot](04-the-pilot.md)

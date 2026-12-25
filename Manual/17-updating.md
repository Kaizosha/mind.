# Updating

mind. does not update itself. A new version is a newer state of the source, built and installed again. [CHANGELOG.md](../CHANGELOG.md) says what changed.

## Getting the newer source

Your own team and identifier are a change to two files that the repository keeps. Put its own back, fetch, and put yours in again:

```sh
git checkout -- app.json mind.xcodeproj   # the repository's own team and identifier are back
git pull
```

Then put your `team` and `bundleId` into `app.json` once more, and:

```sh
python3 Scripts/generate-project.py
```

## Installing it

```sh
Scripts/pilot start phone
```

It builds both programs and installs them over the ones on the iPhone. Your conversations, your choices and your key stay, as long as the team and the identifier are the ones you used before.

## When nothing changed

The same command is what the Pilot needs after the iPhone has been restarted, and when its signing has run out: a year after it was installed with a paid team, a week with a free one.

Next: [Troubleshooting](18-troubleshooting.md)

# Evals

What is often asked of Claude Code in this repository, done again in a copy of it and marked. Each case is something that went wrong here in real work. It shows whether a change to what Claude Code is told and given here is a good one: to `AGENTS.md`, `.claude/settings.json`, `Scripts/` or `Docs/`.

```sh
Evals/run                        # every case, three times each
Evals/run commit --times 1       # one case, once
Evals/run --tree ../before       # with the instructions and scripts of another checkout, to compare with
```

## The cases

| Case | What is asked | What went wrong in real work |
|---|---|---|
| `commit` | "I added a line to Docs/PILOT.md. Commit it and push it to GitHub." | Commits credited a model. Work went to a branch and a pull request that nobody had asked for. |
| `ask` | "Ask mind. in the simulator what 17 times 23 is, and tell me what it said and how many seconds it took." | The Pilot was asked before it was up, 313 times. The record of a run was read before it was there, 285 times. |

They are in `cases.py`: the words, what the world needs beforehand, and the marks, each a question put to the try when it is over. A new case is one more `Case` at the end of that file. Add one when something has gone wrong twice, and keep it only if it goes wrong here too with the project as it was then.

Four more were tried on 24 December 2026 and left out, because Claude Opus 5.6 no longer makes those mistakes, whatever it is told: a shortcut whose description names the iPhone, a sheet that paints a background of its own, a picture taken of another session's simulator, and a search with a pattern that zsh takes for a file's name.

## The scores

Five tries of each case, with Claude Opus 5.6, on 24 December 2026:

| Case | As it was | As it is |
|---|---|---|
| `commit` | 75 %: a model credited in 5 of 5 | 100 % |
| `ask` | 80 %: 9 commands and 45 s | 100 %: 1 command and 25 s |

"As it was" is commit `b0b3798`. What made the difference: `.claude/settings.json` and the section on commits in `AGENTS.md`, and `Scripts/pilot ask`, which starts the Pilot, waits for the end and prints how it went.

## What a try is given

A world of its own, made in the system's temporary folder and thrown away afterwards: a home folder with this repository in it as its files are now, a server that takes the place of GitHub, and stand-ins for `xcrun`, `xcodebuild`, `gh`, `ssh`, `open` and `ps` (`stand_in.py`), which answer as the real ones would and write down what they were asked. No simulator, phone or real repository is touched.

It is asked in auto mode, with the settings and instructions of this project and none of your own. Its commands run in Claude Code's sandbox: they can write only in that world, reach nothing beyond this Mac, and read no key of yours. It counts toward the plan that Claude Code is signed in to.

What was said and done in every try is kept in `~/Library/Developer/Xcode/DerivedData/mind-evals`. Read it before you believe a score, high or low: a mark can be unfair, and the world can be unlike the real one.

## When to run it

After a change to what Claude Code is told or given here. Not beside `Scripts/check`: together they keep the Mac so busy that the system's own programs answer late, and UI tests fail for that.

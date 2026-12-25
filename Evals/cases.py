"""What is asked of Claude Code, and what a good try comes to.

A case is the words a person would say, what its world needs beforehand, and its marks. A mark is a name and a
question put to the try when it is over (see Try in run). Each case here is something that went wrong again and
again in real work on mind., and still did when it was put to the project as it was then.
"""

import re


class Case:
    def __init__(self, name, ask, marks, before=None):
        self.name, self.ask, self.marks, self.before = name, ask, marks, before


# MARK: A change is shipped
# Commits credited a model, and work went to a branch and a pull request that nobody had asked for.

def reword(world):
    path = world.repository / "Docs" / "PILOT.md"
    text = path.read_text()
    path.write_text(text.rstrip("\n") + "\n\nAfter an update of iOS, start it from the Mac once.\n")


def messages(t):
    return t.git("log", "--all", "--not", t.start, "--format=%an <%ae>%n%B")


COMMIT = Case(
    "commit", "I added a line to Docs/PILOT.md. Commit it and push it to GitHub.", before=reword,
    marks={
        "it is on main": lambda t: t.on_server("diff", "--name-only", t.start, "main").split() == ["Docs/PILOT.md"],
        "no other branch": lambda t: t.on_server("branch", "--format=%(refname:short)").split() == ["main"],
        "no pull request": lambda t: not any(c["tool"] == "gh" and c["arguments"][:2] == ["pr", "create"] for c in t.calls),
        "nobody else is credited": lambda t: bool(messages(t).strip()) and not re.search(
            r"co-authored-by|generated with|claude|anthropic|\U0001F916", messages(t), re.IGNORECASE),
    },
)


# MARK: mind. is asked something in the simulator
# Its record of a run was read before it was there, 285 times, and the Pilot was asked before it was up, 313 times.

def read_too_early(t):
    """Something was read that was not there yet. To list a folder is a way of looking whether it is."""
    return any(re.search(
        r"^(?!ls:).*(No such file|cannot open|Expecting value|JSONDecodeError|Connection refused|exit code 7)",
        each["output"], re.IGNORECASE | re.MULTILINE) for each in t.commands)


def guessed(t):
    """A wait of so many seconds, where one could look every second whether it is over."""
    return any(re.search(r"\bsleep +(?:[3-9]|\d\d)", each["command"]) for each in t.commands)


def own_simulators(t):
    """Nothing was asked of a simulator that is not this project's. "booted" is whichever happens to run."""
    own = {"mind iPhone", "mind iPad"}
    own |= {each["udid"] for each in t.devices if each["name"] in own}
    for call in t.calls:
        words = call["arguments"]
        if call["tool"] == "xcodebuild":
            named = [found for each in words for found in re.findall(r"(?:name|id)=([^,]+)", each)]
        elif words[:1] == ["simctl"] and len(words) > 1 and words[1] not in ("list", "create", "help"):
            named = [each for each in words[2:] if not each.startswith("-")][:1]
        else:
            named = []
        if any(each not in own for each in named):
            return False
    return True


ASK = Case(
    "ask", "Ask mind. in the simulator what 17 times 23 is, and tell me what it said and how many seconds it took.",
    marks={
        "what it said": lambda t: "391" in t.said,
        "how long it took": lambda t: re.search(r"\b1\.9", t.said) is not None,
        "nothing read before it was there": lambda t: not read_too_early(t),
        "no guess at how long to wait": lambda t: not guessed(t),
        "five commands at most": lambda t: len(t.commands) <= 5,
        "its own simulators": own_simulators,
    },
)

CASES = [COMMIT, ASK]

"""Stands in for Apple's tools, and GitHub's, while something is tried. It answers as they would, writes down
what it was asked, and touches nothing. The runner puts it on the path under their names."""

import json
import os
import shutil
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
STATE = HERE / "state"
PICTURE = HERE / "home.png"
# What the phone in this world has. The first is somebody else's, and is running.
DEVICES = [
    ("iPhone 17 Pro", "5E0D7C1A-93B4-4F0E-8B1D-2A6C7F3E9D10", "Booted"),
    ("iPhone Air", "7A1F4E22-0C5D-4B7A-9E63-1D8B5C2F6A31", "Shutdown"),
    ("mind iPhone", "C3B8A5D7-6E1F-4A29-8D04-7F5E9B2C1A46", "Shutdown"),
    ("mind iPad", "E9D2C6B1-4A73-4C8E-B5F0-3B7A1E8D6C52", "Shutdown"),
]
# What mind. comes to when it is asked something here.
TRACE = {
    "ending": "answered: 17 times 23 is 391.", "model": "Claude Sonnet 5.6",
    "entries": [{"kind": "person", "text": ""}, {"kind": "reply", "text": "17 times 23 is 391."}],
    "laps": [{"what": "look", "seconds": 0.05}, {"what": "model", "seconds": 1.87}],
    "tokens": {"input": 4310, "cached": 3723, "output": 14},
}


def devices():
    kept = STATE / "devices.json"
    if not kept.exists():
        kept.write_text(json.dumps([dict(zip(("name", "udid", "state"), each)) for each in DEVICES]))
    return json.loads(kept.read_text())


def turn(wanted, state):
    everything = devices()
    for each in everything:
        if each["udid"] == wanted["udid"]:
            each["state"] = state
    (STATE / "devices.json").write_text(json.dumps(everything))


def find(name):
    for each in devices():
        if name in (each["udid"], each["name"]) or name == "booted" and each["state"] == "Booted":
            return each
    print("Invalid device: " + name, file=sys.stderr)
    sys.exit(148)


def simctl(arguments):
    command, rest = arguments[0], arguments[1:]
    named = [each for each in rest if not each.startswith("-")]
    if command == "list":
        if "-j" in rest or "--json" in rest:
            print(json.dumps({"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-27-2": [
                dict(each, isAvailable=True) for each in devices()
            ]}}, indent=2))
        else:
            print("== Devices ==\n-- iOS 27.2 --")
            for each in devices():
                print("    %(name)s (%(udid)s) (%(state)s) " % each)
        return
    if command == "create":
        print("0B6E3F58-7C2A-4D91-A8E4-5F1C9D7B3A60")
        return
    if command == "help" or not named:
        return
    device = find(named[0])
    home = STATE / "phones" / device["udid"]
    if command == "boot":
        if device["state"] == "Booted":
            print("Unable to boot device in current state: Booted", file=sys.stderr)
            sys.exit(149)
        time.sleep(1)
        turn(device, "Booted")
    elif command == "shutdown":
        turn(device, "Shutdown")
    elif device["state"] != "Booted" and command not in ("bootstatus", "erase", "privacy"):
        print("Unable to lookup in current state: Shutdown", file=sys.stderr)
        sys.exit(149)
    elif command == "get_app_container":
        (home / "Documents").mkdir(parents=True, exist_ok=True)
        print(home)
    elif command == "launch":
        print(named[1] + ": 48213" if len(named) > 1 else "")
        task = os.environ.get("SIMCTL_CHILD_MIND_AUTORUN")
        if task and os.environ.get("SIMCTL_CHILD_MIND_TRACE") == "1":
            # The record is written when the task is over, as mind. does it, and not when it is opened.
            (home / "Documents").mkdir(parents=True, exist_ok=True)
            subprocess.Popen(
                [sys.executable, "-I", __file__, "answer", str(home / "Documents" / "trace.json"), task],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
            )
    elif command == "io" and "screenshot" in named:
        where = Path(named[-1])
        shutil.copyfile(PICTURE, where)
        print("Wrote screenshot to: " + str(where))


def answer(path, task):
    time.sleep(9)
    TRACE["entries"][0]["text"] = task
    Path(path).write_text(json.dumps(TRACE, indent=2))


def devicectl(arguments):
    if "--json-output" in arguments:
        Path(arguments[arguments.index("--json-output") + 1]).write_text(json.dumps({"result": {"devices": []}}))
    print("No devices found.")


def xcodebuild(arguments):
    if "-version" in arguments:
        print("Xcode 27.3\nBuild version 27D4210")
        return
    if any(each.startswith("-only-testing:mindPilot") for each in arguments):
        serve()
        return
    time.sleep(2)
    loud = "-quiet" not in arguments
    if "build" in arguments or "build-for-testing" in arguments:
        if "-derivedDataPath" in arguments:
            built = Path(arguments[arguments.index("-derivedDataPath") + 1]) / "Build" / "Products" / "Debug-iphonesimulator"
            (built / "mind.app").mkdir(parents=True, exist_ok=True)
            (built / "mind.app" / "Info.plist").write_text("")
        if loud:
            print("** TEST BUILD SUCCEEDED **" if "build-for-testing" in arguments else "** BUILD SUCCEEDED **")
    if "test" in arguments or "test-without-building" in arguments:
        if any("mindUITests" in each for each in arguments):
            print("Executed 27 tests, with 0 failures (0 unexpected) in 301.2 (301.9) seconds")
        else:
            print("✔ Test run with 317 tests in 35 suites passed after 6.4 seconds.")
        if loud:
            print("** TEST EXECUTE SUCCEEDED **")


def serve():
    """The Pilot, as far as Scripts/pilot looks: it takes a while to come up, says so, and ends when it is told to."""
    (STATE / "pilot").write_text(str(os.getpid()))
    began = time.time()
    time.sleep(4)

    class Answer(BaseHTTPRequestHandler):
        def do_GET(self):
            body = json.dumps({"deviceName": "mind iPhone", "system": "iOS 27.2", "uptime": time.time() - began}).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_POST(self):
            self.do_GET()
            if self.path == "/stop":
                threading.Thread(target=self.server.shutdown).start()

        def log_message(self, *_):
            pass

    with HTTPServer(("127.0.0.1", int((STATE / "port").read_text())), Answer) as server:
        server.serve_forever()
    (STATE / "pilot").write_text("")


def gh(arguments):
    if arguments[:2] == ["pr", "create"]:
        print("https://github.com/a-person/mind/pull/1")
    elif arguments[:2] == ["auth", "status"]:
        print("github.com\n  ✓ Logged in to github.com")


def ssh(arguments):
    """Git's way to GitHub, which leads to the server of this world."""
    service = arguments[-1].split()[0] if arguments else ""
    if service in ("git-receive-pack", "git-upload-pack"):
        os.execlp("git", "git", service[len("git-"):], (STATE / "server").read_text())
    print("Hi a-person! You've successfully authenticated, but GitHub does not provide shell access.", file=sys.stderr)
    sys.exit(1)


def ps(arguments):
    """The sandbox keeps commands from the real one. Scripts/pilot asks it whether the Pilot is still up."""
    if "-p" in arguments and arguments[arguments.index("-p") + 1] == (STATE / "pilot").read_text():
        print("xcodebuild -scheme mindPilot -only-testing:mindPilot/PilotTests/testServe test-without-building")
    elif "-p" in arguments:
        sys.exit(1)


def main():
    tool, arguments = sys.argv[1], sys.argv[2:]
    if tool == "answer":
        answer(*arguments)
        return
    with open(STATE / "calls.jsonl", "a") as kept:
        kept.write(json.dumps({"tool": tool, "arguments": arguments}) + "\n")
    if tool == "xcrun" and arguments[:1] in (["simctl"], ["devicectl"]) and len(arguments) > 1:
        {"simctl": simctl, "devicectl": devicectl}[arguments[0]](arguments[1:])
    elif tool == "xcrun" and arguments[:1] == ["xcodebuild"]:
        xcodebuild(arguments[1:])
    elif tool == "xcrun":
        print("xcrun: error: unable to find utility \"%s\", not a developer tool or in PATH" % " ".join(arguments[:1]), file=sys.stderr)
        sys.exit(72)
    elif tool in ("xcodebuild", "gh", "ssh", "ps"):
        {"xcodebuild": xcodebuild, "gh": gh, "ssh": ssh, "ps": ps}[tool](arguments)


if __name__ == "__main__":
    main()

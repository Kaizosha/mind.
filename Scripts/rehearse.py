#!/usr/bin/env python3
"""Rehearsal: a scripted stand-in for a model.

It speaks enough of the chat-completions protocol for mind. to work against it, and it "decides"
by a handful of fixed rules about what is on the screen. It knows nothing else. It is for trying the
plumbing (the app, the Pilot, the approval card, pausing) without a key and without a real model.

    Scripts/rehearse.py                  serve on 127.0.0.1:28500
    Scripts/rehearse.py --delay 1.5      wait before each reply, as a model would
    Scripts/rehearse.py --host 0.0.0.0   let an iPhone on the same network reach it

In Preferences, under Model, choose Server, give the address http://127.0.0.1:28500/v1
(from the simulator; from an iPhone, this Mac's address), and name one of these as the model:

    about      opens Settings, General, About, and reads out the iOS version
    contact    goes to delete the simulator's sample contact John Appleseed, which mind. has to ask
               you about first; say no and nothing is deleted. contact:Kate Bell picks someone else
    browse     opens a page in Safari and types an address into the address bar
    sum        opens Calculator and adds 2 and 3: nothing of yours is read or changed, so it suits a real iPhone

Whatever is asked in the app, the stand-in does the one thing its name says.
"""

import argparse
import json
import re
import socket
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

# One line of the screen as mind. writes it: 12 button "General" =value (201,325) 40x40 disabled
LINE = re.compile(r'^(\d+) (\S+)(?: "(.*)")?(?: =(.*))? \((-?\d+),(-?\d+)\)(.*)$')


class Screen:
    """The latest screen the conversation holds."""

    def __init__(self, text):
        lines = text.split("\n")
        self.head = lines[0] if lines else ""
        self.items = []
        for line in lines[1:]:
            found = LINE.match(line)
            if found:
                self.items.append({
                    "n": int(found[1]), "kind": found[2], "label": found[3] or "",
                    "value": found[4] or "", "rest": found[7],
                })

    @property
    def own(self):
        return "mind's own window" in self.head

    def shows(self, bundle):
        return "(" + bundle + ")" in self.head

    def find(self, label, kinds=None):
        pattern = re.compile(label, re.IGNORECASE)
        for item in self.items:
            if kinds and item["kind"] not in kinds:
                continue
            if pattern.search(item["label"]):
                return item
        return None


def words(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(part.get("text", "") for part in content if isinstance(part, dict) and part.get("type") == "text")
    return ""


def latest_screen(messages):
    for message in reversed(messages):
        if message.get("role") not in ("user", "tool"):
            continue
        found = re.search(r"^Screen: .*", words(message.get("content")), re.MULTILINE | re.DOTALL)
        if found:
            return Screen(found[0])
    return Screen("")


def heard_since_last_reply(messages):
    tail = []
    for message in reversed(messages):
        if message.get("role") == "assistant":
            break
        if message.get("role") in ("user", "tool"):
            tail.append(words(message.get("content")))
    return "\n".join(reversed(tail))


def calls_so_far(messages):
    past = []
    for message in messages:
        for call in message.get("tool_calls") or []:
            function = call.get("function") or {}
            past.append(function.get("name", ""))
    return past


def tap(item):
    return ("tap", {"element": item["n"]})


def about(screen, heard, past):
    row = screen.find(r"^iOS Version")
    if row:
        return "About is open. It says: " + row["label"] + "."
    if len(past) > 10:
        return "I could not find About in Settings."
    if not screen.shows("com.apple.Preferences"):
        return [("open_app", {"name": "Settings"})]
    for name in ("About", "General"):
        row = screen.find("^" + name + "$", kinds=("button", "cell"))
        if row:
            return [tap(row)]
    back = screen.find(r"^(Settings|Back)$", kinds=("button",))
    if back:
        return [tap(back)]
    return [("scroll", {"direction": "down"})]


def contact(screen, heard, past, person="John Appleseed"):
    PERSON = person or "John Appleseed"
    if "The person said no" in heard:
        return "Understood. " + PERSON + " has not been deleted."
    if len(past) > 12:
        return "I could not finish deleting " + PERSON + "."
    if not screen.shows("com.apple.MobileAddressBook"):
        return [("open_app", {"name": "Contacts"})]
    # Contacts asks once more in a small popup, whose button says only Delete.
    delete = screen.find(r"^Delete$", kinds=("button",)) or screen.find(r"^Delete Contact$", kinds=("button", "cell"))
    if delete:
        return [tap(delete)]
    edit = screen.find(r"^Edit$", kinds=("button",))
    if edit and screen.find(PERSON):
        return [tap(edit)]
    if screen.find(r"^Done$", kinds=("button",)):
        # The card is open for editing, and Delete Contact is at its foot.
        return [("scroll", {"direction": "down", "amount": 1})]
    row = screen.find("^" + PERSON)
    if row:
        return [tap(row)]
    if "tap" in past:
        return PERSON + " is no longer in Contacts."
    return "I could not find " + PERSON + " in Contacts."


def browse(screen, heard, past):
    if not screen.shows("com.apple.mobilesafari"):
        if "open_url" in past:
            return "Safari did not come to the front."
        return [("open_url", {"url": "https://example.com"})]
    if "type" in past:
        heading = screen.find(r"Example Domain")
        return "Typed the address and went there." + (" The page says: " + heading["label"] + "." if heading else "")
    field = screen.find(r"address|search or enter", kinds=("field", "search-field", "button", "text-area"))
    if field:
        return [tap(field), ("type", {"text": "example.org", "enter": True})]
    if past.count("wait") < 3:
        # Safari shows other things in the bar for a moment after a page loads.
        return [("wait", {"seconds": 2})]
    return "I could not find the address bar."


def sum_up(screen, heard, past):
    if not screen.shows("com.apple.calculator"):
        if "open_app" in past:
            return "Calculator did not come to the front."
        return [("open_app", {"name": "Calculator"})]
    if "tap" in past:
        # The display is a number standing on its own. The line above it, which keeps the sum that was
        # worked out ("2 + 3"), is not, and must not be read as one.
        shown = [(item["value"] or item["label"]).strip() for item in screen.items if item["kind"] == "text"]
        plain = [text for text in shown if re.fullmatch(r"-?[0-9][0-9.,]*", text)]
        if plain:
            return "2 + 3: the display says " + plain[-1] + "."
        seen = ", ".join(item["label"] for item in screen.items if item["kind"] == "text")[:200]
        return "I pressed 2 + 3 =, and could not read the display. The text on screen: " + seen + "."
    keys = []
    for name, label in (("clear", r"^(all clear|clear)$"), ("2", r"^2$"), ("plus", r"^(add|plus|\+)$"), ("3", r"^3$"), ("equals", r"^(equals|=)$")):
        key = screen.find(label, kinds=("button", "key")) or next(
            (item for item in screen.items if item["kind"] != "text" and re.search(label, item["label"], re.IGNORECASE)), None)
        if key:
            keys.append(key)
        elif name != "clear":
            return "I could not find the " + name + " key in Calculator."
    # All in one go: the keys stay where they are, so there is no need to look again between presses.
    return [tap(key) for key in keys]


SCENES = {"about": about, "contact": contact, "browse": browse, "sum": sum_up}


class Handler(BaseHTTPRequestHandler):
    delay = 0.0

    def log_message(self, format, *arguments):
        pass

    def reply_json(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path.rstrip("/").endswith("/models"):
            self.reply_json(200, {"object": "list", "data": [{"id": name, "object": "model"} for name in SCENES]})
        else:
            self.reply_json(404, {"error": {"message": "There is nothing at " + self.path + "."}})

    def do_POST(self):
        if not self.path.rstrip("/").endswith("/chat/completions"):
            self.reply_json(404, {"error": {"message": "There is nothing at " + self.path + "."}})
            return
        try:
            request = json.loads(self.rfile.read(int(self.headers.get("Content-Length", "0"))))
            messages = request["messages"]
        except (ValueError, KeyError):
            self.reply_json(400, {"error": {"message": "The body is not a chat request."}})
            return
        name, _, detail = str(request.get("model", "")).partition(":")
        scene = SCENES.get(name)
        if scene is None:
            self.reply_json(404, {"error": {"message": "The rehearsal has no scene called " + name + ". It has " + ", ".join(SCENES) + "."}})
            return

        screen = latest_screen(messages)
        heard, past = heard_since_last_reply(messages), calls_so_far(messages)
        decision = scene(screen, heard, past, detail.strip()) if scene is contact else scene(screen, heard, past)
        print("%.2f " % (time.time() % 1000) + name + ": " + (screen.head[:70] or "no screen") + " -> " + (decision if isinstance(decision, str) else json.dumps(decision)), flush=True)
        time.sleep(self.delay)

        stamp = int(time.time())
        turn = "rehearsal-" + str(len(messages))

        def chunk(delta, finish=None):
            return {
                "id": turn, "object": "chat.completion.chunk", "created": stamp, "model": name,
                "choices": [{"index": 0, "delta": delta, "finish_reason": finish}],
            }

        parts = [chunk({"role": "assistant", "content": ""})]
        if isinstance(decision, str):
            # In pieces, the way a model sends it.
            for start in range(0, len(decision), 12):
                parts.append(chunk({"content": decision[start:start + 12]}))
            parts.append(chunk({}, "stop"))
        else:
            for index, (tool, arguments) in enumerate(decision):
                text = json.dumps(arguments)
                middle = len(text) // 2
                parts.append(chunk({"tool_calls": [{
                    "index": index, "id": turn + "-" + str(index), "type": "function",
                    "function": {"name": tool, "arguments": ""},
                }]}))
                parts.append(chunk({"tool_calls": [{"index": index, "function": {"arguments": text[:middle]}}]}))
                parts.append(chunk({"tool_calls": [{"index": index, "function": {"arguments": text[middle:]}}]}))
            parts.append(chunk({}, "tool_calls"))

        if not request.get("stream"):
            message = {"role": "assistant", "content": decision if isinstance(decision, str) else None}
            if not isinstance(decision, str):
                message["tool_calls"] = [
                    {"id": turn + "-" + str(index), "type": "function", "function": {"name": tool, "arguments": json.dumps(arguments)}}
                    for index, (tool, arguments) in enumerate(decision)
                ]
            self.reply_json(200, {
                "id": turn, "object": "chat.completion", "created": stamp, "model": name,
                "choices": [{"index": 0, "message": message, "finish_reason": "stop" if isinstance(decision, str) else "tool_calls"}],
            })
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        for part in parts:
            self.wfile.write(("data: " + json.dumps(part) + "\n\n").encode())
            self.wfile.flush()
        if (request.get("stream_options") or {}).get("include_usage"):
            usage = {"id": turn, "object": "chat.completion.chunk", "created": stamp, "model": name, "choices": [],
                     "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0}}
            self.wfile.write(("data: " + json.dumps(usage) + "\n\n").encode())
        self.wfile.write(b"data: [DONE]\n\n")
        self.wfile.flush()
        self.close_connection = True


class Server(ThreadingHTTPServer):
    """Takes an IPv6 address too."""

    def __init__(self, address, handler):
        if ":" in address[0]:
            self.address_family = socket.AF_INET6
        super().__init__(address, handler)


def main():
    parser = argparse.ArgumentParser(description="A scripted stand-in for a model, for trying mind. without one.")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=28500)
    parser.add_argument("--delay", type=float, default=0.4, help="seconds to wait before each reply")
    options = parser.parse_args()
    Handler.delay = max(options.delay, 0)
    server = Server((options.host, options.port), Handler)
    host = "[" + options.host + "]" if ":" in options.host else options.host
    print("Rehearsal at http://" + host + ":" + str(options.port) + "/v1 with scenes: " + ", ".join(SCENES), flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Fake Copilot CLI for plan 52 (cmdline holds "copilot"; keeps inuse.<pid>.lock
+ events.jsonl like the real CLI).  argv: [--model M] [--resume=SID] [-i PROMPT]
FAKE_ERR = message of a session.error emitted at start (and per line while
FAKE_ERR_STICKY file exists).  Each typed line -> user.message, then either
session.error (sticky) or assistant.message + turn_end."""
import json, os, signal, sys, uuid

a = sys.argv[1:]
sid = next((x.split("=", 1)[1] for x in a if x.startswith("--resume=")), None) or str(uuid.uuid4())
d = os.path.expanduser(f"~/.copilot/session-state/{sid}")
os.makedirs(d, exist_ok=True)
lock = f"{d}/inuse.{os.getpid()}.lock"
open(lock, "w").close()
ev = open(f"{d}/events.jsonl", "a")
signal.signal(signal.SIGTERM, lambda *_: (os.unlink(lock), sys.exit(0)))
sticky = os.environ.get("FAKE_ERR_STICKY", "")


LAST = [None]


def emit(t, **data):   # id/parentId chain like the real CLI (repair.py relinks on it)
    i = str(uuid.uuid4())
    ev.write(json.dumps({"type": t, "data": data, "id": i, "parentId": LAST[0]}) + "\n")
    LAST[0] = i
    ev.flush()


def err():
    emit("session.error", errorType="query", message=os.environ.get("FAKE_ERR", "boom"),
         statusCode=int(os.environ["FAKE_CODE"]) if os.environ.get("FAKE_CODE") else None)


def poisoned():   # FAKE_POISON: a bad turn in the history fails every send (c01 case)
    return os.environ.get("FAKE_POISON") and '"POISON"' in open(f"{d}/events.jsonl").read()


def turn(text):
    if text == "/compact":   # a slash command is not a user.message (52 G.1)
        emit("session.compaction_start")
        emit("session.compaction_complete")
        return
    emit("user.message", content=text)
    if (sticky and os.path.exists(sticky)) or poisoned():
        err()
        return
    emit("assistant.turn_start")
    emit("assistant.message", content="ok", toolRequests=[])
    emit("assistant.turn_end")


if "--resume=" + sid in a:
    emit("session.resume")
    if "-i" in a:
        turn(a[a.index("-i") + 1])
else:
    emit("session.start", sessionId=sid)
    if os.environ.get("FAKE_POISON"):
        turn("good")
        emit("user.message", content="POISON")
        emit("assistant.turn_start")
        emit("assistant.message", content="", toolRequests=[])
        emit("assistant.turn_end")
    else:
        emit("user.message", content="work")
    err()
print(f"FAKE sid={sid}", flush=True)
for line in sys.stdin:
    turn(line.strip())

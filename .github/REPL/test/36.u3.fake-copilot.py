#!/usr/bin/env python3
"""Scripted stand-in for a joined GHCP CLI (plan 36 u3 B.2t).  Its cmdline
holds "copilot" and it keeps ~/.copilot/session-state/<sid>/inuse.<pid>.lock
+ events.jsonl exactly as the real CLI does, so room-dispatch's WATCH_PY sees
it as a live WAIT session.  Per typed line (the dispatcher's wake prompt):
BUSY events -> [await FAKE_GO file] -> `room.sh ... next` -> post done ->
IDLE events (assistant.message with 0 toolRequests + turn_end)."""
import json, os, re, signal, subprocess, sys, uuid

sid = str(uuid.uuid4())
d = os.path.expanduser(f"~/.copilot/session-state/{sid}")
os.makedirs(d)
open(f"{d}/inuse.{os.getpid()}.lock", "w").close()
ev = open(f"{d}/events.jsonl", "a")


def emit(t, **data):
    ev.write(json.dumps({"type": t, "data": data}) + "\n")
    ev.flush()


def idle():
    emit("assistant.message", content="ok", toolRequests=[])
    emit("assistant.turn_end")


emit("session.start", sessionId=sid)
idle()
print(f"FAKE sid={sid}", flush=True)
n = 0
# 40 E.3 (40-F9): FAKE_ENTER=deaf never submits a prompt (no user.message);
# FAKE_ENTER=drop loses the 1st Enter: the text waits for the next bare Enter.
enter, held = os.environ.get("FAKE_ENTER", ""), None
for line in sys.stdin:
    if enter == "deaf":
        continue
    if enter == "drop" and held is None and line.strip():
        held = line
        continue
    if held is not None and not line.strip():
        line, held, enter = held, None, ""
    m = re.search(r"run: (.*?) next", line)
    if not m:
        continue
    emit("user.message", content=line.strip())
    n += 1
    print(f"GOT prompt {n}", flush=True)
    emit("assistant.message", content="", toolRequests=[{"toolCallId": "t1", "name": "bash"}])
    go = os.environ.get("FAKE_GO")
    while go and not os.path.exists(go):
        subprocess.run(["inotifywait", "-q", "-e", "create", os.path.dirname(go)],
                       capture_output=True)
    room = m.group(1)
    r = subprocess.run(f"{room} next", shell=True, capture_output=True, text=True)
    out = r.stdout
    print("NEXT", out.strip()[:120], flush=True)
    if r.returncode or not out.strip():
        print(f"NEXTERR rc={r.returncode}", r.stderr.strip()[-300:], flush=True)
    if out.strip().startswith("{"):
        tid = json.loads(out)["id"]
        # B.4 (cj10): FAKE_MODE=hold keeps the claim until killed (reclaim
        # case); hitl also opens an ask_user (never reclaimed, 35 1.3).  Both
        # BLOCK in signal.pause() until killed -- an event wait, not a clock.
        mode = os.environ.get("FAKE_MODE", "")
        if mode == "hitl":
            emit("tool.execution_start", toolCallId="h1", toolName="ask_user")
        if mode in ("hold", "hitl"):
            print(f"HOLD {tid}", flush=True)
            signal.pause()
        ref = subprocess.run(["git", "rev-parse", "--short", "@{u}"],
                             capture_output=True, text=True).stdout.strip() or "none"
        if json.loads(out).get("title", "").startswith("SPLIT"):
            # plan 40 B.2: split into 2 children + integrate, then done ref=split:
            t = f"{room} post task %s --ref none --repo cluster@master --done-when true --parent {tid} --needs '{{\"tier\":\"wsl\"}}'"
            kid = lambda title, deps="": subprocess.run(
                t % title + (f" --deps {deps}" if deps else ""), shell=True,
                capture_output=True, text=True).stdout.strip()
            c1, c2 = kid("child-1"), kid("child-2")
            ref = "split:" + kid("integrate", f"{c1},{c2}")
            print("SPLIT", c1, c2, ref, flush=True)
        subprocess.run(f"{room} post done 'fake did it' --reply-to {tid} --ref {ref}",
                       shell=True, capture_output=True)
    emit("tool.execution_complete", toolCallId="t1")
    idle()

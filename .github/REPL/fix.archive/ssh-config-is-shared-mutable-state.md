# `~/.ssh/config` is SHARED MUTABLE STATE between concurrent sessions

MEASURED 2026-09-16 during plan-06 execution on m03/m04/m05, while another
session was working the same repo on c02.

## The symptom

A stage-2 gate that had printed `READY` for three boxes, run again minutes
later with no change to any box:

```
BOX   RG  JQ  PARALLEL  LSERVER  P11434  MCP  P47390  GHCP  EMACS  VERDICT
m03   (unreachable -- stage 1 not green; CANNOT TELL)
m04   (unreachable -- stage 1 not green; CANNOT TELL)
m05   (unreachable -- stage 1 not green; CANNOT TELL)
EXIT=3
```

Reading that as "the fleet went down" would be wrong in the most expensive
way — it accuses the boxes, the services, and the merge that had just
landed, in that order.

## The control that settled it in one command

```
ssh m03wsl 'hostname'  ->  Could not resolve hostname m03wsl
```

**`Could not resolve hostname` is not a reachability failure.** It never
left the driver: no DNS, no TCP, no sshd. The alias itself had ceased to
exist. That single distinction separates "the box is down" from "my
config no longer describes the box".

## The cause

`~/.ssh/config` is **generated**, not authored — `fleet.py sshconfig`
rewrites it wholesale. Two sessions on one driver share that one file, and
they want different views of it:

| session | wants | emits |
|---|---|---|
| mesh work (this one) | `mNNwsl` on 10.30.x:2200 | 7 Host blocks |
| relay/Windows work | `cNNwsl`, `cNNwin`, `cNN`, `cNNu` | 125 Host blocks |

Caught in the act — the same file, 42 seconds apart:

```
10:44:17   835 bytes    7 Host blocks   (mesh: sv + m01..m05wsl)
earlier    ~,           125 Host blocks (full cNN scheme)
```

Mid-probe the file flipped from one scheme to the other, so a sweep that
started under one alias set finished under another. Re-running once the
file settled returned all three boxes to `READY`, exit 0, with nothing on
any box having changed.

## The rules this produces

1. **`Could not resolve hostname` ⇒ suspect the CONFIG, never the box.**
   It is a driver-local failure. Compare it with `Connection timed out`
   (route/filter) and `Permission denied (publickey)` (sshd answered —
   which is a *reachability success*).
2. **Re-read the alias set before believing a fleet-wide red.** All-boxes-
   fail-identically is far more often one shared local cause than N
   independent remote ones. A per-box probe cannot distinguish them; the
   resolution-vs-timeout distinction can.
3. **Regenerate rather than read** (already in `copilot-instructions.md`
   for the 2224 trap) — and know that regenerating **changes the alias
   namespace other sessions are mid-flight in**.
4. **A CANNOT_TELL that is really a config race must not be recorded as a
   box verdict.** This is exactly why `service-ready.sh` separates exit 3
   from exit 1: "I could not check" is not "it is broken". The exit code
   was right; only a human reading it as a fleet outage would have been
   wrong.

## Why a timestamp is part of the evidence

`stat -c '%y %s' ~/.ssh/config` is the cheapest possible discriminator and
should be reflexive whenever a whole sweep goes red at once. A file whose
mtime is *inside your own probe window* is the answer.

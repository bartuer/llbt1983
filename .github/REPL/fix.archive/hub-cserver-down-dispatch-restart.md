# Hub cserver=DOWN after every room-dispatch restart (plan 58 F)

## Symptom
"c00 cserver down".  At investigation time (2026-10-01 05:30Z) c00, cj00 and
c16 all probed `cserver=ok`.  The DOWN was a 60 s window that repeats.

## Timeline (MEASURED, journalctl)
| hub  | Stopping (exit 143 = deliberate restart) | Started  | gap  |
|------|------------------------------------------|----------|------|
| c00  | 03:00:38, 03:08:55, 05:15:21             | +60 s    | 60 s |
| cj00 | 05:14:14                                 | 05:15:14 | 60 s |
| c16  | 05:16:28                                 | 05:17:28 | 60 s |

svc-reconcile (cj00, every 10 min) ran 05:14:52-05:15:31, inside cj00's gap:
`POST repair svc cj00:cserver:DOWN` (task f96e7b).  Its next sweep at 05:20:23
probed ok and closed it as "transient".  c00's restarts were not caught by a
10 min sweep, but a manual `recipes.sh svc` inside the gap reads the same DOWN.

## Cause
- `bin/room-dispatch.service`: `ExecStartPre=-timeout 60 room.py heal --all`.
- `heal --all` made one ssh read per (hub, channel): 30 chans x 3 hubs = 90
  serial reads, 14 MB raw per hub.  70.9 s on c00, 69.8 s on c09.
- So heal **always** hit the 60 s timeout.  The `-` prefix hid it: heal was
  silently incomplete on every restart, and the unit sat 60 s in
  `activating (start-pre)`.
- `bin/svc-probe.sh` (hub): `systemctl is-active -q room-dispatch` is false
  while activating -> `cserver=DOWN`.

## Fix (both ends)
1. `room.py heal`: one ssh per hub, **in parallel**, that runs a tiny python
   on the hub and returns only the **ids** (gzip'd, 0.35 MB).  heal computes
   the union and then fetches only the MISSING lines (`grep -F`) from the hub
   that has them.  From c09: 70 s -> 2.7 s, same `had=` counts.  From c16:
   42 s cold / 14 s warm.  An intermediate version (one stream per hub with
   gzip'd whole lines) took 3.4 s from c09 but still >60 s from c16: the
   c16->cj00 link is ~37 KB/s, and its ssh connect alone takes 30 s (sea
   ProxyCommand, KEX 18 s).  That link is a separate issue.
   Test: `.github/REPL/test/58.heal.batch.test.sh`, which checks the union across 3
   hubs, a torn tail and an empty chan.
   :trap: Python `str.splitlines()` also splits on \x1e (and \x1c-\x1d, \x85,
   \u2028); use `split("\n")` for a marker-framed stream.
2. `svc-probe.sh`: `active|activating` = ok.  A unit that is starting is not
   down.

## Verified (441a16d, restart 05:53Z)
inactive->Started: cj00 6 s, c00 40 s, c16 42 s (heal completes; it was
killed at 60 s before).  `recipes.sh svc -b cj00,c00,c16` 3 s after the
restart, with all three units activating: cserver=ok x3.  c00/c16 stay at
~40 s because of their slow links to cj00 (ssh connect from c16 = 30 s).

## Repair recipe (hub cserver=DOWN)
```
systemctl status room-dispatch; journalctl -u room-dispatch -n 30
# inactive/failed -> systemctl restart room-dispatch; re-probe after 15 s
```
Non-hub cserver=DOWN = no user-scope MCP -> service-provision.sh step 8
(58 C.3).  `cserver=old` = the checkout is behind origin's
cserver.py/room.py blobs -> box-pull.  Every push to either file makes all
31 boxes `old` until they pull.

## Lesson
A `-`-prefixed ExecStartPre with a timeout can fail on every start and
nobody notices.  Time it (`systemctl show -p ExecStartPre` shows the
status) whenever the data it walks grows.

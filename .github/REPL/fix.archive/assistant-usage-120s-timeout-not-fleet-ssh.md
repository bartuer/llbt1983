# `assistant.usage event within 120s` — measured, NOT caused by fleet_ssh

Date: 2026-09-23
Question: "is the 120s assistant.usage error caused by fleet_ssh?"
Verdict: **No.** Hypothesis falsified by session-event measurement.

## The error

```
session.error @ 2026-09-23T01:51:20.252Z
session event delivery failed: session host did not acknowledge
the assistant.usage event within 120s
```

Occurs **once** in the session. The other 5 grep hits are this
session *discussing* the error (user.message / assistant.message),
not new incidents. Count the `session.error` type, not the string.

## Evidence against the fleet_ssh hypothesis

Measured over 857 tool calls in `events.jsonl`:

| metric                                   | value |
|------------------------------------------|-------|
| ssh/fleet tool calls                     | 439   |
| **max ssh/fleet call duration**          | **30.7s** |
| calls exceeding 120s                     | 12    |
| ...of which ssh/fleet                    | **0** |
| calls in flight at the error instant     | **0** |

1. **No ssh call ever approached 120s.** Slowest was 30.7s — the
   timeout is 4x longer than the worst fleet call in 439 attempts.
2. **All 12 slow calls were `read_bash`** — blocking polls of async
   shells, i.e. the agent *waiting*, not ssh executing.
3. **Nothing was running when it fired.** Zero concurrent tool calls
   at 01:51:20.
4. **The preceding 5 commands were local** — `git add`, `python3`,
   heredocs. No ssh, no relay, no mesh.
5. It fired **118ms after `task_complete`** — at turn teardown, the
   moment usage is flushed.

## What the evidence points to instead

L-server corpus (`/workspace/L-server`) shows a **131-second gap** in
LLM traffic: `01:47:57` → `01:50:08`. The event timeline shows
`assistant.turn_start` at 01:47:56 and the next `assistant.message`
only at 01:50:07 — a long stall with **no tool executing**.

A 120s timer started inside that gap expires at ~01:49:20+120s, and
the failure surfaced at 01:51:20 on the next flush boundary.

So the un-acknowledged party is the **session host / client**, not the
agent and not ssh. This matches upstream reports
(github/copilot-cli #987, #4423): an event-delivery / JSON-RPC
acknowledgement problem between CLI and host.

## Not ruled out

- The 50 `model.model_call_failure` events are a **separate, unrelated**
  bug: `Unknown model 'gpt-5.4-nano'` → HTTP 400 in ~8ms. Harmless
  probes, not connected to this timeout.
- Root cause inside the host's event loop is not observable from here;
  only its symptom (the stall) is.

## Practical consequence

Nothing to fix in `fleet_ssh`. The recipes are well under the budget
(30.7s worst case). Long `read_bash` waits are the only thing that
holds a turn open, and they are polls, not work — but they are the
thing to watch if this recurs, since they can span a flush boundary.


---

## Relationship to `survive_lost_host.md` — AGREEING, not competing

Both notes were written 2026-09-23, about the same error string, by two
sessions that could not see each other's work (this one on helix, the other
on c00). They are easy to mistake for a contradiction. They are not:

|  | this note | `survive_lost_host.md` |
|---|---|---|
| incidents | **1** `session.error` | **357** delivery failures, 2 sessions |
| slowest tool call | 30.7 s (of 439 ssh calls) | 199.3 s ssh, `initial_wait: 700` |
| in flight at failure | **0** | a blocking foreground `ssh` |
| verdict on `fleet_ssh` | **not the cause** | **not the cause** |

**They reach the SAME verdict about `fleet_ssh`** — the other note's own
table lists "`fleet_ssh` is the culprit" as a diagnosis it *disconfirmed*.
Where they differ is the mechanism of the 120 s expiry, and both mechanisms
are real:

* **this note:** the ack timer can expire with **nothing running at all** —
  a stall in LLM traffic (a measured 131 s gap) starts the clock, and the
  failure surfaces at the next flush boundary. No tool call is implicated.
* **the other note:** a foreground tool call that blocks past ~120 s *also*
  pins the host and trips the same fixed budget.

So "the deadline is fixed and anything that keeps the host from acking will
trip it" is the shared finding; a blocking call is **one** way in, not the
only one. The `fleet-ssh.sh` timeout guards landed from the other
investigation remain correct — they remove a way to trip it that this
session happens not to have exercised.

:trap: **DO NOT READ EITHER NOTE AS "THE" CAUSE OF A 120 s ERROR.** Count
`session.error` events (this note's first rule) AND check whether a
foreground call was in flight. Those two facts select which mechanism you
are looking at; assuming one without the other is how the first
investigation blamed context size and `fleet_ssh`, both wrongly.

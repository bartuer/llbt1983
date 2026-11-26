# Enveloped plans as agent units — a document is the dispatch payload

**MEASURED 2026-09-24**, plan 25 Phase 8 and plan 27. Not a design note:
every number below came from a command, and the failures are the point.

The pattern in one line: **the org plan becomes the unit of dispatch.**
Not a prompt, not a script — a durable, reviewable, version-controlled
document handed to an agent session that executes it and edits it back.

```
org_plan authors  ->  plan-route.sh envelopes  ->  GHCP CLI execs
     ^                                                   |
     +------------ the SAME file, edited in place -------+
```

## Why this is not a subagent

`/fleet` and `task()` dispatch a PROMPT and return a SUMMARY. The
reasoning dies with the turn and a human cannot join mid-flight. This
dispatches a FILE and leaves a live tmux session:

| property | subagent | enveloped plan |
|---|---|---|
| unit of work | prompt string | `.org.txt` in git |
| state after the run | summary text | `[X]` marks + counters |
| human can join | no | `tmux attach -t <name>` |
| survives the caller | no | yes — it is a session |
| reviewable BEFORE | no | it is a diff |
| re-runnable | re-prompt, hope | re-exec the same file |

HITL becomes **optional rather than absent**. The session runs
unattended and the NAME is the handle, which is why `<dst>-from-<src>`
is load-bearing and not cosmetic.

## What it actually did

Japan east, 12 boxes. Before: 2 READY. After: **11 of 12 READY 13/13**,
most of it driven by agents reading a document.

Six sub-plans dispatched at 02:56Z, one per fan-out edge:

| outcome | count |
|---|---|
| reached their plan's verdict | **5 of 6** |
| target went offline mid-run | 1 (cj11) |

The sixth did not fail. **Its machine stopped** — dark on `:2200`, `:22`,
`:3389` and ICMP — and its agent was last seen correctly hunting
`fleet.py` for a restart verb.

> :trap: **AN INFRASTRUCTURE FAILURE IS NOT A PATTERN FAILURE, AND THE
> GRADE MUST SAY WHICH.** cj11 renders as `(unreachable — stage 1 not
> green)`, the *same shape* as a box no agent ever touched. Scoring it
> against the dispatch mechanism blames the messenger.

## The three numbers that must be reported apart

```
routed                        7
verified running, at the end  0
reached their plan's verdict  5 of 6 + cj09
```

**Zero running and most succeeded are both true.** Every agent exited —
some after finishing, some on a rate limit — while `tmux ls` listed all
of them as healthy sessions.

A single "N started" figure cannot express that, and printing it would
be simultaneously reassuring and useless. So the only way to tell a
finished session from a killed one is **the plan's own verdict**
(`service-ready.sh`), never the session's existence.

## Four traps, all the same family

Every one is a check that could not fail, or could not reach what it
graded. Every one passed `bash -n`. Two also passed a human reading the
diff.

### 1. `h` is a function, and `.bashrc` returns early

The launcher's obvious form finds nothing:

```bash
tmux new-session -d ... bash -lc "h claude-opus-5 --prompt ..."
```

`h` is defined in `~/.bashrc`, whose line 5 is
`[ -z "$PS1" ] && return`. Measured:

```
ssh cj00 'bash -lc "declare -F h"'   ->  MISSING
inside a real tmux pane              ->  h, rc=0
```

**The failure is silent and looks like success.** tmux reports the
session CREATED, `tmux ls` lists it, and the pane sits at a prompt with
`h: command not found` one screen up. Six healthy-looking jobs, none
running. Fix: open a plain interactive pane, send the command as
keystrokes.

### 2. The driver cannot `ssh` to itself

cj00 graded its own payload `SRC_UNFIT` — the healthiest seeder in the
region excluded on evidence about **reachability**, not the payload.

### 3. The fix for (2) was a no-op that shipped

```bash
ssh -G "$src" | grep -q '^hostname [0-9a-z]'     # ALWAYS TRUE
```

`ssh -G` **echoes the literal alias back** when no `Host` block matches:

```
cj00$  ssh -G cj00  | grep ^hostname   ->  hostname cj00
helix$ ssh -G cj00  | grep ^hostname   ->  hostname 10.12.0.153
```

It compiled, committed and pushed cleanly while changing nothing. The
dry-run printed the identical error and only a hand re-run of the branch
showed the condition had never been false.

> **Verify a fix by the output it was supposed to change, not by rc=0.**

### 4. The liveness detector was the bug it existed to catch

Killed an agent by hand; `pane_state` answered `running` on a pane dead
for minutes. The pattern was `*'# '` — prompt-then-space, which is what
a human *sees*. `cat -A` shows what tmux captures:

```
root@CPC-bazho-TIUWJ:/workspace/cluster#$
```

`$` is end-of-line: the text ends at `#`, no trailing space, so the
pattern never matched. **A check that cannot fire always says healthy.**

It paid for itself immediately — surveying the six peer sessions with
the corrected detector returned **all six EXITED**, while `tmux ls` on
cj00 still listed six healthy sessions. Six listed, zero running.

## What the pattern does NOT solve

- **It does not supervise itself.** Agents exit on completion *and* on
  429s, and the session outlives the agent in both cases. A `--watch`
  poller is required, not optional (plan 27 Phase 2).
- **It does not bound concurrency.** Six concurrent `claude-opus-5`
  sessions on one endpoint produced `429 Too Many Requests` and killed
  an agent. Cap at 3–4 and stagger. A watcher without backoff turns one
  429 into a loop.
- **It does not make the plan correct.** A dispatched plan with a wrong
  precondition fails on N boxes instead of one. Checking the seeders
  before dispatch found **four of six sources unfit** — without that
  gate the tree would have run and half-failed.
- **It does not fix the machine.** cj11 proves the ceiling: the envelope
  arrived, the agent worked, the hardware stopped.
- **The parent plan is shared mutable state.** Six agents editing six
  *different* sub-plans race on nothing — that is the design. But all of
  them want to report into the one parent, and that produced a real
  merge conflict on item 8.1 between an agent and the driver.

> Resolved by keeping BOTH records in timestamp order. A later
> measurement **supersedes** an earlier one; it does not erase it.
> Picking a side would have destroyed a real measurement taken by
> another session.

## Why recovery is the strongest argument

When cj09's agent died on a 429, the plan file was still on disk with
its `[X]` marks intact. Restarting was **one `send-keys` with the same
command**, and it resumed and re-read the rules.

A subagent dying that way loses its reasoning entirely. Here **the
envelope is the checkpoint** — which is the property that makes the
whole pattern worth the launcher's complexity.

## The recipe

```bash
bin/plan-route.sh <plan-path> <box> [box ...]   # route + pull + start + verify
bin/plan-route.sh --list <plan> <box>           # dry run
bin/plan-route.sh --watch                       # supervise
```

Four things it does that a bare tmux call does not: routes to the target
box, **pulls the target's checkout first** (a box 25 commits stale runs
a provisioner missing every fix), derives the session name from the plan
filename, and verifies liveness **by the pane**.

:trap: a silent `git pull` failure reads as *"already up to date"* — a
dirty working tree aborts the pull and the router printed
`repo current: <old sha>`, technically true and completely misleading.
Capture the pull's own verdict; do not infer it from before/after.

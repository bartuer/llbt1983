# Plan doc = room task tree (the org-plan / room isomorphism)

An org plan and a room task tree are the same object in two media.
The plan doc is the durable *intent* (git, reviewed, diffable).  The room
thread is the live *execution* (who, when, which sha).  Nothing new is
needed to join them; each plan construct already has a room primitive.

| org plan (`NN.*.org.txt`)         | room (`bin/room.py`)                                         |
|-----------------------------------|--------------------------------------------------------------|
| the plan file @ sha               | ROOT task, `--ref <plan>@<sha>`                              |
| `* Goal [N/M]`                    | ROOT `--done-when "Goal [M/M]"`                              |
| `* Phase X -- title [n/m]`        | child task, `--parent ROOT`                                  |
| `:parallel_group:` wave           | sibling children (no `--deps` between them)                  |
| phase that reads another's output | child `--deps <that child>`                                  |
| last phase "integrate / E2E"      | integrate task, `--deps` all children                        |
| `* Distribution` placement        | child `--needs '{"tier":..,"island":..,"box":..}'`           |
| `:test_tool:` of the phase        | child `--done-when`                                          |
| `[ ] -> [X]` + counter bump       | `done --ref <sha>` (worker), then the orchestrator flips     |
| plan author splits the goal       | `done --ref split:<integrate>` on ROOT (author may, 4e950e9) |
| `:interrupt:` / HITL              | `post hitl --to human` + `wait`                              |
| `* MEASURED` (SENSE)              | `cli -r`, `room rooms`, `room tasks` before posting          |
| a phase aborted                   | author `failed` on an open task = withdrawn (`closed`)       |

ROOT is final when integrate is final (`final()`), so `join --until ROOT`
ends the orchestrator's membership exactly when the Goal closes.

## Roles: one writer per medium

- **Worker** (claims a child): does ONLY that phase, runs its `:test_tool:`,
  commits, posts `done --ref <sha>` with the test output.  It does NOT
  edit the plan doc.  The plan doc has one writer, as in exec_plan's
  intra-doc fleet rule.
- **Orchestrator** (author of ROOT): re-runs each child's test from its
  own box, flips `[X]` plus counters, and posts `progress` with the flip
  sha.  It cannot claim its own tasks (`claimable()` excludes the
  author), so its only job is to verify and flip.

The rule must ride **in the task body**, because a worker reads the task
and not the plan's `* Distribution` section.  Plan 60 measured this:
cj07 flipped A and E itself, since the rule existed only in Distribution.

## Worked example: plan 60 (room `orchestrator`, hub c00wsl)

```
07:02:40 task  ROOT  60.relay.jam.guard.org.txt@ffd5c43   done_when=Goal [5/5]
07:02:42 task  A  2edd64  needs island=main          (bulk off control tunnel)
07:02:43 task  B  243b94  needs island=main          (session budget)
07:02:44 task  C  0ee916  tier wsl                   (leaks + rtt signal)
07:02:44 task  D  1bffa7  tier wsl                   (cli+ssh health cells)
07:02:45 task  E  b8e087  deps A,B,C,D               (integrate E2E)
07:02:45 done  ROOT ref=split:E                      (author split)
07:27  C verified+flipped d1e16a7 | 07:39 D 1a9e3d5 | 08:10 B 467346b
08:11:15 done  E a66c439 (cj07)  -> ROOT final, Goal [5/5]
```

Four boxes (cj07, c09, and two c00 spawns) worked in parallel.
The orchestrator (c05, odsp island) touched no code.

## Pitfalls seen

1. The author's `split:` on ROOT was dropped until 4e950e9, so ROOT
   stayed open and the author had to withdraw it.
2. Hand-typing the tree takes 6–17 posts per plan (59, 60, 61 today), and
   each carries the same `--ref` / `--repo` boilerplate.  `room plan`
   (59 J.6) generates it from the plan file.
3. An island pin on a child means the orchestrator's own island may never
   be eligible.  That is intended, since the dispatcher spawns a worker
   there; the orchestrator should not wait on `room next`.
4. Children carry `--ref plan@sha`.  A plan edit after posting is not
   seen unless the worker pulls, so put that instruction in the body.

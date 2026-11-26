# Session name = identity; task info = tmux options (proposal, for discussion)

Context 2026-10-01: c09 is reworking the `cli -r` SESSION / WORK columns
(plan 39). Question: should a "rename" subverb rename the **tmux session**,
should the name carry the task, or should it be a docker-style random name?

## MEASURED: what the tmux session name is wired into today

| consumer | keyed on the name how | if the session is renamed |
|---|---|---|
| `room.py me_name()` → every post's `from` | `tmux display -p '#S'` at post time | new posts come from a NEW identity |
| `room.members()` (join/leave) | last join\|leave by `from` | old name stays "joined" forever, new name is not a member → dispatcher never wakes it |
| room cursor `~/.copilot/room-cursor/v2.<file>.<name>` | file name | `read` replays the whole room |
| task claim / `done` / `failed` / `to=@name` | `from` == claimant | `done` from a different `from` than the `ack` |
| `plan-route.sh slot_list` + `room_gate.py slots=` | `awk -F+ 'NF==4'` on the name | renamed slot drops out of the cap → box over-admits |
| `slot parse/resume/stop`, registry `slot=` | parses `box+repo+plan+TID` | resume/stop cannot find it |
| `room-dispatch` `ours` / Watch | `tmux ls` ∩ registry `slot` | dispatcher loses its own spawn |
| `cli-restore.py` manifest | `name\|cwd\|sid\|…` | ok after next save, but group (`since`) is per name |

Measured on c01 (tmux 3.x), throwaway session:
- `tmux rename-session` keeps the **session environment** (`ORCH_SID`) and
  **user options** (`@task`, `@work`) — they move with the session.
- After rename the `NF==4` slot counter drops it: 0.

So **renaming the tmux session is possible, but it is an identity change**,
and at least 7 places would need to follow it (leave+join, move cursor,
rewrite registry, …). Not worth it.

## The current name is too long because it carries data

`c09+cluster+53,datasets,microcosmo+20260930T130328Z-a92320` is a 4-field
record (box, repo, plan, TID) stored in a name. `cli -r` then has to cut it
to `c09+cluster+5~130328Z-a92320`, and it goes stale: this c09 session was
spawned for plan 53 and is now doing plan 39 work in `al_build`.

## Proposal

1. **Name = identity, short, immutable, chosen once at birth.**
   `<box>-<adj>-<noun>` (docker style), e.g. `c09-brave-otter`.
   - box prefix keeps `cli -r` / `ssh -t c09wsl tmux attach -t …` obvious;
   - ~100 adj × ~100 nouns per box, check `tmux has-session` and retry on hit;
   - a human may pick the name instead (`cli new my-name`), same rules:
     `[a-z0-9-]`, ≤ 24 chars, no `+ , | :` (tmux and room CHAN_RE safe).
2. **Task data moves off the name into tmux user options** (survive rename,
   one `tmux ls -F` reads them all):
   `@slot=1 @repo=cluster @plan=53.datasets.microcosmo @tid=2026…-a92320`
   plus `ORCH_SID` in the env as today.
   - `slot_list` / `room_gate slots=` → `tmux ls -F '#{session_name} #{@slot}' | awk '$2==1'`
   - `slot parse` → read the options, not the name.
3. **WORK column = what it is doing now**, not what it was spawned for:
   the latest room post `wi` (already how `cli -r` derives it, 39 G3), or
   `@work` set by `exec_plan` on each flip (`tmux set -t "$TMUX_PANE" @work 56/B`).
4. **A display label is separate and freely renamable:** Copilot `/rename`
   already writes `workspace.yaml name:` and the pane title
   (`wsl_plugin_defender - GitHub Copilot`). `cli -r` can show it as a LABEL
   column; nobody keys on it, so renaming it is safe at any time.
5. **`cli rename` therefore changes the label only.** Renaming the
   identity is refused (or, if ever needed, implemented in `room.py` as
   one op: post leave(old) + join(new, same chans) + move cursor + rewrite
   registry `slot`).

## Should the namer live in room?

Yes: the name is the room identity (`from`). Put `pick_name(box)` next to
`me_name()` in `bin/room.py`; `plan-route.sh slot start`, `cli new` and
`cli-restore` call it. One generator, one validity regex, no drift.

## Migration

Existing `+` names keep working: `slot_list` accepts `@slot=1 OR NF==4`
until no `+` session is left (they die with their task). No forced renames.

## How to rename: Copilot `/rename` + `cli`, not a skill

| what | how | stored |
|---|---|---|
| label, inside the session | Copilot built-in `/rename <label>` (or `/rename` = auto-name) | `workspace.yaml name:` + `user_named: true`, pane title `<label> - GitHub Copilot` (MEASURED c01) |
| label, from outside | `cli rename <session> <label>` → `tmux set -t =<session> @label <label>` | tmux user option (survives `rename-session`, MEASURED) |
| identity | not renamable; `pick_name(box)` at birth | tmux session name = room `from` |

`cli -r` SESSION column shows `@label` → `workspace.yaml name:` → identity,
first non-empty (it already reads `cwd:` from the same `workspace.yaml`,
cli-sessions.sh:131).  `cli rename` must never call `tmux rename-session`.
Not a skill: a skill runs only inside an agent turn and would duplicate
`/rename`; do not edit a live session's `workspace.yaml` from outside (the
CLI owns and rewrites it).

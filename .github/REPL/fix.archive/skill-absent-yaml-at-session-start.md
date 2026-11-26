# `skill prg` not found: a SKILL.md broken at session load stays absent for the session

Date: 2026-10-03. Box: cj01 (`cj01_67_idle`, session a2f5a19c). Context: the plan 74 loop-monitor work.

## Symptom

`skill prg` → `Skill prg not found`. The available-skills list for this session had no
**prg** and no **solve**. Both are present in `~/.copilot/skills/` as valid symlinks.
The prg frontmatter on disk parses now. Meanwhile the monitor session on cj10
(`ad472aa8`, cj10_68_B) invoked `prg` four times on 10-03 (08:36 to 14:54Z).

## Root cause (measured)

The CLI reads skills when a session **starts or resumes**. A SKILL.md whose YAML
frontmatter fails to parse is **silently dropped**, and the catalog is not re-read
afterwards.

| commit | time (UTC) | prg/solve frontmatter |
|---|---|---|
| c9229f7 | 10-02 11:46 | **BROKEN**: `mapping values are not allowed here` (unquoted `': '` inside description) |
| bd135f9 | 10-02 15:10 | ok: "fix ABSENT at session start" |

Session a2f5a19c timeline: `session.start` 10:42Z, then `session.resume` at 13:00, 13:06
and **13:10Z**. That resume was the last catalog read, and it ran while c9229f7 was checked
out (`git merge-base --is-ancestor`: c9229f7 present at 13:00, bd135f9 absent at
13:10). The session has run ever since on that catalog, so prg is missing **a day after
the file was fixed**.

cj10's monitor session started 10:28Z, *before* c9229f7, and has no resume inside the broken
window. It therefore kept a good prg. **The same file can be present in one session and absent in another**, depending only on
when each session last loaded its catalog.

Ruled out:
- the symlink (`~/.copilot/skills/prg` → repo, resolves);
- nested or broken links;
- the current YAML (17/17 parse);
- size limits. The runtime has description/hint/content/catalog caps, but session_rescue's
  1014-char description loads, and prg works elsewhere.

## Fix

1. **This session:** the file is already correct, so nothing in the repo needs to change.
   Reload the catalog with `/skills` reload, or `/restart`/resume, or use a fresh session.
   Until then, an agent can `view .github/skills/prg/SKILL.md` and follow it directly.
2. **Next time:** `bin/skill-lint.sh` parses every `.github/skills/*/SKILL.md` frontmatter
   and exits 1 if any fails. Run it before committing a SKILL.md edit. Tested by mutation:
   c9229f7's prg → `BROKEN prg: mapping values are not allowed here`, rc=1. HEAD → 17 ok,
   rc=0.

:trap: **A BROKEN SKILL IS NOT AN ERROR, IT IS AN ABSENCE.** No warning appears at load. The
first sign is `not found`, hours later, in a session whose file looks fine. Lint at commit
time, because the load itself will never complain.

## Session-search notes (how this was found)

- The cloud `session_store_sql` was unavailable here, and the local tool view was stale. Use direct sqlite
  `~/.copilot/session-store.db?mode=ro`, which is live (102 turns). `immutable=1` skips the WAL and gives
  91 turns. See [session-query-cost-and-the-wal-trap.md](session-query-cost-and-the-wal-trap.md).
- Cross-box: `ssh cj10wsl` then `rg -l loop-monitor /root/.copilot/session-state/*/events.jsonl`,
  then `jq` over `user.message`, `skill.invoked` and `session.resume`.

## Loop-monitor work (plan 74 M, cj10_68_B session ad472aa8), from that search

| time 10-03 | user ask → commit |
|---|---|
| 14:14 | add a monitor role; check cli LLM 429; ramp 8→16→32→24 sessions |
| 14:28 | `598709d` Phase M `loop-monitor.sh`: room key events, fix table, lserver 429 |
| 14:27 | `7bcbd9c` join_gold backs off on proxy `rate_limited` (with b65f094 + `--jg 2` = the B3 yield fix) |
| 15:18 | "loop-monitor should be general" → `887e452` `bin/loop-monitor.sh` + `cli loop ROOM` |
| 15:19 | "no central place to track progress" → `88a083a` hub heartbeat ledger + `eval-progress.sh --hub`; `fd6fde9` `yield-ledger.sh` reads committed snapshots |
| 15:37 | `fca2402` (this box) B3 yield snapshot: 825 questions / 288 cases, `.github/skills/askbench/out/e1224/74B.yield.2026-10-03T1531Z.json` |
| 15:52 | bug: `cli loop core` → `cat /var/lib/agent-room/-.jsonl` (room name lost) |
| 16:04 | `1e07cf5` `cli eval`: probe-only eval progress + TOTAL row; `cli-raw` passes `loop/` |

Path note: the user-sent `.github/skills/out/e1224/...` omits `askbench/`. The committed
path is the one in the table.

## Recurrence 2026-10-05 (c01 CPC-bazho-6YW5D, session 40b365e9)

`skill prg` -> not found; askbench and solve also absent. `copilot skill list` in a fresh
process lists all 18, and `bin/skill-lint.sh` at HEAD 4fbd7b4 reports 18 ok, so the file
on disk is fine (796 lines later, the description is still 823 chars).
Last catalog read = `session.resume` 2026-10-02T13:14:21Z, inside the c9229f7 window
(11:46-15:10Z). askbench did not exist until 5baede7 (10-04). Same root cause, a
different box: the skill-lint from the first incident was never wired into a hook.

Fix (gate, not advice):
- `bin/pre-commit.sh` = nokeys + skill-lint on the STAGED SKILL.md blobs; exit 1 refuses
  the commit. Mutation test: `': '` re-injected into prg -> `BROKEN prg: mapping values
  are not allowed here`, rc=1; restored -> rc=0.
- `bin/box-pull.sh` links it as `.git/hooks/pre-commit` on every box at each pull, and
  prints `<box> SKILL-BROKEN ...` when the pulled tree carries a broken SKILL.md.
- The live session still needs `/skills` reload or `/restart`. No file fix reaches a
  catalog that is already loaded.

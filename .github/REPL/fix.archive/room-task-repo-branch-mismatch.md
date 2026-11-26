# Room task repo / branch / tier mismatch: a task nobody can claim

## Symptom
A task stays `open` for an hour or more. `room tasks` shows a stream of `pass` lines,
and every `pass` carries the same gate reason:

- `branch master!=main`: plan 55 A/B (dev, 2026-10-10). Posted `--repo ssg_agent@main`,
  but every fleet clone sits on `master`.
- `no worker` / `repo cluster absent`: plan 273 G-K (commits, 2026-10-10). The plan file
  lives in **ssg_agent**, yet `room plan` posted the children as `cluster@master`.
- `tier wsl!=ctr`: a `tier ctr` task in a room with no ctr member.

Nothing in the room tells the author. Execution silently waits for hours until a human
asks "why is nobody working on X?".

## Cause (bin/room.py)
1. `room plan` / `room help` take `--repo`, and both default to the literal `cluster@master`
   (argparse, about l.1808 and l.1816). The default ignores which git repo the plan file is in.
2. `post task` checks only that `repo` contains `@` (about l.680-710). It never checks that
   `NAME@BRANCH` exists on origin, or that the branch is more than a scaffold. For ssg_agent,
   `origin/main` = c4f4e88 "Initial commit", while `origin/HEAD` = master.
3. `gate()` (about l.900) refuses correctly on each claimant, but each refusal is only a
   per-claimant `pass`. Nobody aggregates "every pass for this task is the same gate".

## Fix (plan 91) -- landed: A d484b20d, B f9c85715, C 85964afd; E2E room t91 2026-10-10
- `room plan` / `room help` take the default repo from the plan file: `basename(git
  toplevel)@<origin HEAD branch>`.
- `post task` refuses `NAME@BRANCH` when origin has no such branch, or when the branch is a
  scaffold (one commit, or behind origin/HEAD by more than 100 commits). It prints the
  correct name.
- `clean --report` and the dispatcher flag a task as `MISMATCH` when it has 3 or more passes
  and all of them share one gate class (branch / repo / tier / island). The tool posts one
  `issue` to the author with the suggested fix.
- E2E (room t91): `post task --repo ssg_agent@main` -> rc=1 `scaffold (1 commit); use ssg_agent@master`;
  forced post + 3 `next` (t91_a/b/c, `branch master!=main`) -> `MISMATCH <id> branch`; dispatcher
  `alert_mismatch` posted 1 issue to the author, 2nd sweep 0; `room plan 273 --dry-run` from ssg_agent
  -> 11 x `ssg_agent@master`, 0 `cluster@master`.

## Manual recovery (still valid for an old task; the MISMATCH issue names the repost)
1. Repost each task with the corrected `--repo`/`--needs` and a body that says `Replaces <id>`.
2. Remap the deps to the new ids.
3. `cd <plan's repo> && room -c CHAN clean <plan>@<sha>` closes the replaced tasks.
   Measured 2026-10-10: 273 G and H were claimed within 1 min of the repost.

## Same family
`origin-went-401-mid-session.md` (repo disable/enable keepalive): a silent environment drift
that should be swept by a tool, not discovered by a human.

# A project skill dir REPLACES `~/.copilot/skills`, it does not merge

MEASURED 2026-09-21 on `CPC-bazho-ZLP0K` (c05). `fleet_ssh` was linked
into `~/.copilot/skills/`, the link resolved, the script ran — and the
skill still did not load in a session running from
`/workspace/OfficeAgent`.

## The measurement that settles it

Same box, same symlink, three working directories, one fresh session
each. Read from each session's own `events.jsonl` `<available_skills>`
block, never from asking the model:

| cwd | skills loaded | `fleet_ssh` |
|---|---|---|
| `/tmp` (no project) | 3 | **YES** |
| `/workspace/cluster` (owns it) | 17 | **YES** |
| `/workspace/OfficeAgent` | 19 | **NO** |

The 19 loaded under OfficeAgent are **all** from
`OfficeAgent/.github/skills/`; not one personal-scope skill survives.
So the rule is not "project wins ties" — **the presence of a project
skill directory excludes personal scope wholesale.**

## Why that is easy to get wrong

Every cheap check passes while the skill is still absent:

```
readlink ~/.copilot/skills/fleet_ssh   -> /workspace/cluster/.github/skills/fleet_ssh
test -f  ~/.copilot/skills/fleet_ssh/SKILL.md   -> OK
~/.copilot/skills/fleet_ssh/fleet-ssh.sh -b c01 host=hostname  -> runs, returns a row
```

A resolving symlink and a runnable script prove the *files* are fine.
They say nothing about whether the CLI **loaded** it — that is decided
by cwd, at session start.

## The fix

Link it into the **project** dir of the repo you actually work in
(personal scope stays, for neutral-cwd sessions):

```bash
ln -sfn /workspace/cluster/.github/skills/fleet_ssh \
        /workspace/OfficeAgent/.github/skills/fleet_ssh
```

Then keep it out of the repo — it is machine-local wiring, not content.
`.git/info/exclude` is the right place; **not** `.gitignore`, which is
shared and would push one box's layout onto everyone:

```bash
printf '\n.github/skills/fleet_ssh\n' >> /workspace/OfficeAgent/.git/info/exclude
```

Without this the symlink sits as `??` in `git status` and any broad
`git add` commits it. In this shared checkout that has already happened
once — another session's `git add` swept in seven files staged by a
different one.

Verified after the fix: `count=19, fleet_ssh present: True` from
`/workspace/OfficeAgent`, and `git status --porcelain .github/skills/`
is empty. Applied on c01–c05.

## :trap: A RUNNING SESSION NEVER PICKS UP A NEW SKILL

`<available_skills>` is built **once, at session start**. The session
that reported "fleet_ssh does not load" began at 02:17; the link was
created at 04:18. It was never going to see it, and no amount of
re-linking would change that session.

Fix the link, then **start a new session**. To verify without one,
launch a throwaway and read ITS events file:

```bash
cd <target-cwd>
set -a; eval "$(tr '\0' '\n' < /proc/<live-copilot-pid>/environ \
   | grep -E '^COPILOT_PROVIDER_' | sed 's/^/export /')"; set +a
copilot --model claude-opus-5 -p "reply ok" --allow-all-tools   # prints a resume id
```

Two traps in that command, both measured here:
- a bare `copilot` dies with *"No authentication information found"* —
  it does not inherit `COPILOT_PROVIDER_*` from the parent shell;
- with the provider env set it then demands `--model`
  (*"BYOK providers require an explicit model"*).

Then parse the new session's `available_skills` (see
`copilot-state-and-skill-scopes.md` §3 for why asking the model is
worthless — it denies having skills while its own system message lists
them).

## Dead ends ruled out, so nobody re-walks them

- **Alphabetical truncation** — no. `notebook-bug-repro` loads while
  `meeting-briefing-telemetry`, earlier in sort order, does not.
- **A size budget** — no. `harness-evolution-poc` (37 KB) loads;
  `read_patch` (1 KB) does not.
- **Malformed frontmatter** — no. The dropped skills have valid
  `name:`/`description:` blocks.
- **A ~19 skill cap** — plausible-looking and unproven: 14 *project*
  skills are also dropped (`org_plan`, `prg`, `read_pr`, …), which is a
  real and separate question. It is NOT what hid `fleet_ssh`: personal
  scope was excluded entirely, not trimmed at a limit.

# A skill created mid-session cannot load in that session

Asked twice about `fleet_ssh`, so it is written down rather than
re-diagnosed.

## The symptom

`.github/skills/fleet_ssh/SKILL.md` exists, is well-formed, is committed
and pushed — and `/fleet_ssh` does not resolve. Nothing in the skill is
wrong.

## The cause

**Skills are enumerated once, at session start.** The set is frozen for
the life of the session.

    prg        SKILL.md  2026-08-29
    org_plan   SKILL.md  2026-09-04
    session started       2026-09-09 11:35   <- enumeration happens here
    fleet_ssh  SKILL.md  2026-09-13 10:18    <- created 4 days later

Confirmed from the session's own event log — the loaded set is exactly
the skills that existed on Sep 9:

    grep -o '"name":"[a-z_]*"' \
      ~/.copilot/session-state/$COPILOT_AGENT_SESSION_ID/events.jsonl \
      | sort -u
    -> exec_plan, kiss, org_plan, prg      (no fleet_ssh)

## How to tell this apart from a BROKEN skill

Before blaming timing, rule out the things that genuinely break loading:

```bash
# 1. frontmatter parses?  compare keys against a skill that DOES load
head -8 .github/skills/<name>/SKILL.md | cat -A   # catches stray CR, bad encoding
# 2. same key set as a working skill (name/description/argument-hint/location)
# 3. layout: SKILL.md at .github/skills/<name>/SKILL.md
# 4. committed?  an uncommitted skill still loads locally, so this is not the cause
```

:trap: an unquoted `: ` inside a YAML scalar breaks the parse. Quote any
`description:` that contains a colon-space.

**If all four pass and the file's mtime is after the session start, it is
the timing — not a defect.** Start a new session.

## The practical consequence

A skill is only *discovery sugar* over its scripts. Everything a new
skill does is available immediately by invoking its scripts directly:

    .github/skills/fleet_ssh/recipes.sh service-deep
    .github/skills/fleet_ssh/fleet-ssh.sh -t u node='node -v'

So a mid-session skill is never a blocker — it is a convenience deferred
to the next session. **Write the scripts first and the SKILL.md as a
wrapper**, and the timing never costs anything.

## The mistake worth not repeating

I told the user the skill was "yours to try" the moment I built it,
without checking that a mid-session skill can register. That is a claim
made without verification — the same class as every false-green checkpoint
in this plan. **Verify the delivery mechanism, not just the artifact.**

## `extensions_reload` does NOT reload skills — tried, measured

The obvious escape hatch is a reload tool, so it was tested rather than
assumed:

    extensions_reload
    -> "Extensions reloaded. 0 extension(s) running. No extensions found."

**Extensions and skills are different mechanisms.** Extensions live in
`.github/extensions/` (this repo has none); skills live in
`.github/skills/`. Reloading the former says nothing about the latter,
and reports success either way — a reload that finds zero things to
reload still prints "reloaded".

So there is no mid-session path. Start a new session.

## The skill itself is verified sound, ahead of that session

So the next session gets a working skill rather than a fresh surprise:

    frontmatter keys   name, description, argument-hint, location
                       — identical to `prg`, which loads
    unquoted colon     none (the YAML trap)
    encoding           clean LF, no stray CR (checked with cat -A)
    bash -n            fleet-ssh.sh OK, recipes.sh OK
    dispatch           all 12 recipes resolve

:trap: when auditing "does every listed recipe dispatch?", a naive
`grep -oE '^  [a-z-]+'` over the help text also matches WRAPPED PROSE.
Two lines — `answered at all, ssh works…` and `already passed it.` —
were reported as undispatched recipes. They are sentence continuations,
not names. The audit was wrong, not the script.

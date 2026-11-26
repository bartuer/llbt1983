# `~/.copilot` in the container tier: what persists, what loads, and how both lie

MEASURED 2026-09-19 on `CPC-bazho-PMBMN` + a 10-box fleet sweep, while
executing plan 19 (`19.copilot.persist.org.txt`). Four findings, each of
which cost a probe and none of which is guessable from inside a session.

---

## 1. `/root/.copilot` was on the container's writable layer, fleet-wide

`bin/container-up.sh` mounted `/workspace` and nothing else, so the CLI's
own state — `session-store.db`, `session-state/`, `config.json`,
`skills/` — sat on the overlay and died with the container. That matters
more than it sounds, because **the script itself does `docker rm -f`** on
any container that is not `Running` (step 2). The destroyer was in the
same file as the victim.

Fleet sweep, all 10 reachable boxes:

```
c01..c05, m01..m05    COPILOT_BIND=0     (only /workspace mounted)
```

The positive control was next door on the same box. The *distro*-tier
container, launched by `OfficeAgent/docker/docker.run.sh`, reports:

```
/dev/sde[/root/.officeagent/copilot]  /root/.copilot
```

That launcher has carried the extra `-v` since line 547; cluster's never
adopted it. **The fix already existed one directory over** — the bug was
that two launchers for the same image had diverged, which is the same
shape as the "a fix that lands in one of two bootstraps is half a fix"
trap in `copilot-instructions.md`.

Fixed by porting one flag, defaulting to `/root/.officeagent/copilot`.

### Why per-box, and not the two obvious alternatives

Both are recorded as warnings in `docker.run.sh` (lines 79, 539) and both
end in the same failure — a corrupted sqlite WAL:

- **Not under `/workspace`**: that is one shared ext4 volume across the
  fleet, so two boxes would write one `session-store.db`.
- **Not the distro's own `~/.copilot`**: the CLI runs on the distro too
  (it is where `container-up.sh` is usually driven from), so host and
  container become concurrent writers on that same file.

---

## 2. Report a mount as MEASURED, never as INTENDED

The plan specified `emit COPILOT_STATE "bind:$COPILOT_STATE_DIR"`. That
is a false green, and precisely on the box that needs the warning: the
`-v` is only reached on the **create** arm, so a container that predates
the change takes `already-running`, keeps its overlay, and the variable
echo cheerfully prints `bind:/root/.officeagent/copilot` anyway.

Shipped instead — ask docker what is actually mounted:

```bash
CP_SRC=$(docker inspect -f \
  '{{range .Mounts}}{{if eq .Destination "/root/.copilot"}}{{.Source}}{{end}}{{end}}' "$NAME")
[ -n "$CP_SRC" ] && emit COPILOT_STATE "bind:$CP_SRC" \
                 || emit COPILOT_STATE "UNBOUND (... recreate: docker rm -f $NAME && $0)"
```

Same family as stage 4c's "assert the binary RUNS, not that the symlink
exists". A variable you set is not an observation of the system.

---

## 3. :trap: THE MODEL MISREPORTS ITS OWN SKILLS — READ `events.jsonl`

The authoritative-looking check ("ask the CLI what skills it has")
**returns the wrong answer**, and the wrong answer looks exactly like a
failed work item.

```
$ copilot -p "List every skill available to you"
  -> "I don't have any skills available to me."
```

…while that same session's `events.jsonl` carried a populated
`<available_skills>` block listing **17** skills. The denial was
identical in the project cwd — which provably lists 16 skills
interactively via `/env`. **A probe that fails identically on a
known-good control is not measuring what it names.**

Measure the artifact the CLI actually builds, the system message:

```bash
python3 - <<'EOF'
import json, re
p = "/root/.copilot/session-state/<sid>/events.jsonl"
for line in open(p):
    if "available_skills" in line:
        blk = json.dumps(json.loads(line))
        blk = blk[blk.find("available_skills"):]
        print(sorted(re.findall(r"<name>(.*?)</name>", blk)))
        break
EOF
```

Measured result, and the reason a **neutral cwd** is the whole test:

| cwd                  | skills loaded | `prg` / `fleet_ssh` |
|----------------------|---------------|---------------------|
| `/tmp` (neutral)     | 4             | both present        |
| `/workspace/cluster` | 17            | both present        |

With no project in scope, the only way those two can appear is
personal-scope loading from `~/.copilot/skills/`. The 17-skill row is the
control proving the probe discriminates.

---

## 4. :trap: AUTH HERE IS ENVIRONMENTAL, SO `config.json` PROVES NOTHING

`grep -c copilotTokens /root/.copilot/config.json` returns **0** and the
CLI is still fully authenticated: the live session carries
`COPILOT_PROVIDER_{TYPE,BASE_URL,API_KEY}` in its environ. A bare
`docker exec ... copilot -p` does not inherit them and dies with *"No
authentication information found"* — which, mid-diagnosis, reads as a
skills failure rather than an auth one.

To probe a container's CLI, inherit the running session's provider env:

```bash
docker exec <ctr> sh -lc '
  set -a; eval "$(tr "\0" "\n" < /proc/<pid>/environ \
     | grep -E "^COPILOT_PROVIDER_")"; set +a
  cd /tmp && copilot -p "hi"'
```

Note this cuts **both ways** against the standing rule that "a config
with no `copilotTokens` is preferences-only, not a login": on this tier,
absent `copilotTokens` does not prove absent auth either.

---

## 5. :trap: `ln -sf` WITHOUT `-n` WRITES INTO THE SOURCE REPO

Self-inflicted while mutation-testing, and the blast radius is the fleet.

`ln -sf <tgt> <link>` where `<link>` is **already a symlink to a
directory** does not replace the link — it dereferences it and drops the
new link *inside the target*:

```
/workspace/cluster/.github/skills/prg/prg -> .../skills/prg     # in the REPO
```

Because `/workspace` is one ext4 inode shared by every tier, a one-line
test mutation **inside a throwaway container dirtied the git checkout all
31 boxes read**. `git status` caught it; removed and verified clean.

- `-n` is load-bearing, not cosmetic. Mutation-tested: `ln -sf` for
  `ln -sfn` turns the idempotence assertion red.
- **A mutation test that writes through a bind mount is not sandboxed by
  the container.** Check `git status` after mutating anything touching
  `/workspace`.

### …and `-n` is still not enough: the destination may be a real directory

The `-n` fix was **itself a false green**, caught in code review after
eight green tests. `ln -sfn` is idempotent only when the destination is
*already a symlink*. Against a **real directory** — a leftover `cp`, or
one the CLI created — `-n` does not apply and the link lands inside:

```
$ mkdir skills/prg && echo STALE > skills/prg/SKILL.md
$ ln -sfn /repo/skills/prg skills/prg      # rc=0
$ cat skills/prg/SKILL.md                   # STALE   <- survived
$ ls skills/prg/                            # SKILL.md, prg -> /repo/skills/prg
```

The shipped assertion was `test -e skills/prg/SKILL.md`, which **passed
on the stale file**. A box in that state serves stale skills forever
while emitting `SKILLS=linked`.

Two corrections, both general:

1. **`rm -rf` the destination before linking.** Safe by construction
   here: these paths only ever hold links we own, and `rm -rf` on a
   symlink removes the *link*, never the target (verified — the repo
   copies survived).
2. **Assert resolution, not existence.** `readlink -f <link>` must equal
   the intended path. `test -e <link>/<file>` is not a test that a link
   points anywhere in particular.

**Two of the three false greens in this work were "existence stood in
for identity".** The pattern to distrust: any check whose success is
satisfiable by a file that merely *has the right name*.

Mutation result worth keeping: dropping the `rm -rf` turns the new T4b
red **while the old existence check stays green** — the blind spot,
demonstrated.

### A control keyed off a mutable box passes vacuously, then inverts

The first verifier used the live `officeagent-dev` as its "unbound"
control. `docker inspect` prints nothing for a *missing* container and
nothing for an *unbound* one — indistinguishable — so the control passed
vacuously on any box lacking it. Worse, it was **self-invalidating**:
once a box is correctly re-provisioned that container becomes bound, and
the control would flip to FAIL on exactly the boxes that are right.

A control must be **constructed**, not borrowed from mutable
environment state.

---

## 6. The plan's own `:test_tool:` was unsafe — check before running one

Plan 19 shipped a verification that opened with:

```bash
ssh host 'docker rm -f officeagent-dev; ...'
```

Two independent defects:

1. **It destroys other agents' work.** A fleet sweep found a live
   `copilot` process inside that container on **10/10** boxes. `rm -f`
   kills in-flight sessions mid-turn.
2. **It targets the wrong box anyway.** `host` is the WSL distro: it has
   no cluster checkout (`rc=2`), and its `officeagent-dev` is
   `docker.run.sh`'s — *already bound*. The test would have passed
   against the reference implementation the plan is copying **from**.

Replacement pattern, for any container-tier change: exercise the same
flags and commands on a **throwaway container + throwaway state dir**,
with the live container as a negative control. Then run the real script
unmodified against the throwaway name (`NAME=`, `SSH_PORT=`,
`COPILOT_STATE_DIR=` are all overridable) through create → re-run →
`rm -f` → re-run, which also proves idempotence.

Result: 8/8 assertions green, mutation-tested 2/2, live container and its
two running sessions untouched.

---

## Applying this to a box that is already up

The bind mount requires a **container recreate**, which kills any session
running inside it. WI-2's symlinks do not:

```bash
# safe on a live box, idempotent
docker exec officeagent-dev sh -lc '
  mkdir -p /root/.copilot/skills
  ln -sfn /workspace/cluster/.github/skills/prg       /root/.copilot/skills/prg
  ln -sfn /workspace/cluster/.github/skills/fleet_ssh /root/.copilot/skills/fleet_ssh'

# needs a recreate -- schedule it when no session is live
docker rm -f officeagent-dev && bin/container-up.sh   # then: COPILOT_STATE=bind:...
```

Until recreated, a box honestly reports
`COPILOT_STATE=UNBOUND (overlay; state dies on docker rm -f ...)`.
Boxes still to recreate as of 2026-09-19: **all 10** — each had a live
session, so none was force-recreated.

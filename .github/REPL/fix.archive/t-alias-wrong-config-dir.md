# `t al_build` starts a session the CLI can never list

MEASURED 2026-09-28 on helix (`CPC-bazho-DOABL`).

## Symptom

A session was launched on this box to build augloop in WSL. `cli` could not
list it afterwards. The working hypothesis was that it "failed in the initial
state without start room" — i.e. died before it could register.

## It is not room, and it is not a crash

Ruled out first, because both are cheap and both would have been real causes:

| check | result |
|---|---|
| disk on `/` | 713G free, **26%** used |
| inodes on `/` | **4%** used |
| OOM kills (`dmesg`, journal, cgroup) | none |
| session dirs missing `workspace.yaml` (half-created) | **0 of 1789** |

A session that reaches *any* startup stage writes a directory and an index
row. There is no half-written augloop session anywhere, so nothing crashed
mid-init.

## The two config dirs are a DESIGN, not a mistake

:*** CORRECTION *** An earlier draft of this file called the missing
`--config-dir` on `t` a plain bug. That was wrong about the CAUSE. The split
is deliberate: `/root/.officeagent/copilot` is **bind-mounted into the
container as its `~/.copilot`**, so the container and the WSL host share one
session store.

```
$ docker inspect officeagent-dev | grep officeagent
/root/.officeagent/copilot     -> /root/.copilot
/root/.officeagent/agent-state -> /agent
/root/.officeagent/ws-capture  -> /agent/logs/ws-capture
```

Verified from inside the container: `~/.copilot/session-state/` holds **1789**
dirs and the same 258MB `session-store.db` — it IS the officeagent tree.

So there are two stores on this box, and they mean different things:

| store | who owns it | sessions | newest |
|---|---|---|---|
| `/root/.officeagent/copilot` | the **container** (mounted as its `~/.copilot`) | 2059 | 2026-09-25 |
| `~/.copilot` (WSL host) | the **host**, legacy | 51 | 2026-09-16 |

A host-side CLI that passes `--config-dir /root/.officeagent/copilot` is
*joining the container's store on purpose* — that is what `harness` and `ghec`
do, and it is why they can see container sessions.

## What actually went wrong for `al_build`

`t` (`.bashrc:215`) passes **no** `--config-dir`, so it writes to the host's
legacy `~/.copilot`:

```bash
tmux new -A -s "${FLEET_BOX}.$n" "${e[@]}" \
  "copilot --model ${COPILOT_MODEL:-claude-opus-5-5} --allow-all ${T_ARGS:-}--add-dir /workspace/cluster ${r:---name '$s'}"
```

| line | entry point | `--config-dir` | lands in |
|---|---|---|---|
| 141 | `harness` | `/root/.officeagent/copilot` | shared/container store |
| 185 | (exec block) | `/root/.officeagent/copilot` | shared/container store |
| 191 | `ghec` | `/root/.officeagent/copilot` | shared/container store |
| **215** | **`t`** | **absent** | **host legacy store** |

`t` is the ONLY one of the four that does not join the shared store. A `cli`
listing run from the container (or from any officeagent-config CLI) therefore
cannot see a `t`-launched session. Both halves work; they are simply looking
at different stores.

Whether `t` *should* join the shared store is a real question, not an obvious
yes — a host-side build session arguably belongs to the host. But it must be
DECIDED, because today the choice is implicit and the symptom is "the CLI lost
my session".

## The same split breaks `t`'s resume probe — and this one IS a bug

Independent of which store `t` should write to, its resume probe reads a third
thing:

```bash
grep -lxF -e "id: $s" -e "name: $s" ~/.copilot/session-state/*/workspace.yaml
```

That is the host tree (**51** files) while the work lives in the shared tree
(**1789**). The probe misses, `$r` stays empty, and `t` falls through to
`--name '$s'` — starting a *fresh* session instead of resuming. Silent: you
get a running CLI, just not the one you asked for.

## Two smaller defects in the same line

- **`--add-dir /workspace/cluster` is hardcoded.** `augloop_wsl_build.md`
  asks for `add-dir /workspace/` so sessions can reach the augloop tree. As
  written, an `al_build` session cannot see `/workspace/augloop-workflows`.
- **`FLEET_BOX` is unset in a non-interactive shell** (exported at line 196,
  but `.bashrc` returns early when non-interactive, line 5), so the tmux
  session name becomes `.al_build` with a leading dot rather than
  `helix.al_build`.


## :*** SECOND CORRECTION -- THE SESSION EXISTS AND IS LISTABLE ***

Everything above is about a session that was never created. **That framing was
wrong**, and the user's hint is what broke it: *"the session seems use model
like claude-opus-4-8"*.

MEASURED, today's L-server traffic by model:

| model | calls today |
|---|---|
| `claude-opus-4-8` | **119** |
| `claude-opus-5` | 61 (this session) |
| `gpt-54-mini` | 2 |

All 119 opus-4-8 calls ran 09:11:05 -> 10:04:49. Session
`7bf957f5-63a2-4df7-8c82-810b072193b8` was last updated **10:05:52** -- and its
own event log records **505 `claude-opus-4-8`** calls and **155 augloop
mentions**, including the user asking whether the plan should live in
`augloop-workflow/.github/REPL`.

It IS in the index the CLI lists from:

```
('7bf957f5-...', '/workspace/research/cluster',
 'session  31box failed, session event delivery failed: sessio', '2026-09-25T11:56:47.162Z')
```

So **the augloop work was not lost.** It ran inside an EXISTING session whose
cwd is `/workspace/research/cluster`, not a new one rooted at the augloop tree.

### Why it looked missing

The searches that returned zero were all keyed on the wrong thing:

| search | result | why it missed |
|---|---|---|
| `grep -l augloop */workspace.yaml` | 0 of 1789 | cwd is `research/cluster`; augloop is the SUBJECT, not the root |
| `sessions WHERE cwd LIKE '%augloop%'` | 0 | same |
| summary LIKE `%augloop%` | 0 | the summary is a stale crash string from 09-25 |

The session's `name:` field is a three-day-old error message
(`session 31box failed, session event delivery failed...`), so it does not
mention augloop and is almost unrecognisable in a session list. **That is the
real usability failure** -- not a missing session, a session wearing the wrong
label.

### What this does NOT change

The `t`/`--config-dir` findings below stand on their own measurements and are
still true; they are simply not the cause of *this* symptom. `t` does write to
the host store, its resume probe does read the wrong tree, and `--add-dir` is
still hardcoded to `/workspace/cluster` -- which is exactly why the augloop
work happened in a cluster-rooted session rather than an augloop-rooted one.

:hard-rule: **SEARCH BY MODEL AND TIME WINDOW, NOT ONLY BY NAME.** A session's
cwd/summary reflect where it STARTED and what it was called; the traffic log
reflects what it actually DID. When a session "cannot be found", pivot on the
L-server model+timestamp window before concluding it never existed.

## Evidence

- `t` carries no `--config-dir`, unlike `harness`/`ghec`. [`/root/.bashrc:215`]
- `.officeagent/copilot` is the CONTAINER's `~/.copilot` via bind mount. [`docker inspect officeagent-dev -> /root/.officeagent/copilot:/root/.copilot`]
- Container and host agree on the shared store: 1789 dirs seen from inside. [`docker exec officeagent-dev ls ~/.copilot/session-state`]
- The resume probe reads the wrong tree: 51 vs 1789 `workspace.yaml`. [`/root/.bashrc:210`]
- Host legacy store vs shared store. [`51 rows @2026-09-16 vs 2059 rows @2026-09-25`]
- The augloop work ran in session 7bf957f5, which IS indexed and listable. [`7bf957f5-63a2-4df7-8c82-810b072193b8`]
- That session logged 505 opus-4-8 calls and 155 augloop mentions. [`session-state/7bf957f5.../events.jsonl`]
- Its opus-4-8 traffic window 09:11:05-10:04:49 matches its 10:05:52 update. [`claude-opus-4-8x119 over 2026-09-28T09:11..10:05`]
- Zero sessions have an augloop CWD -- the tree is the subject, not the root. [`grep -l augloop */workspace.yaml -> 0 of 1789`]
- All 162 L-server requests today ran from `/workspace/research/cluster`, none from augloop. [`2026-09-28T09-11-05-334Z_c930a7f0.json`]
- The intent doc asks for `/workspace/`, not `/workspace/cluster`. [`fix.archive/augloop_wsl_build.md:9`]

## Fix

The resume probe is unambiguously wrong and should read whatever store `t`
writes to. The config-dir choice needs a ruling first:

```bash
# if t should join the shared/container store (what harness/ghec do):
copilot --config-dir /root/.officeagent/copilot --model ... --add-dir /workspace ...
#   ...and change the grep at :210 to /root/.officeagent/copilot/session-state/*/
# if t should stay host-local: leave :215, but say so in the comment,
#   and the grep at :210 is already correct -- the surprise is then only
#   that `cli` (officeagent-config) cannot list it, which is BY DESIGN.
```

Until then, launch with `harness` or an explicit `--config-dir`; a
`t`-launched session is invisible to an officeagent-config `cli`.

:trap: **THE PATH IS `augloop-workflows`** — hyphen, trailing `s`. Both
`/workspace/augloop_workflow` and `/workspace/augloop-workflow` are MISSING.
A bad cwd fails during init, before any state is written, which produces the
same "no trace at all" signature as this bug and is easy to confuse with it.

:trap: **THERE ARE TWO CHECKOUTS AND THEY ARE NOT INTERCHANGEABLE.**
`/workspace/augloop-workflows` (ext4, `node_modules` present) and
`/mnt/c/augloop-workflows` (9p/drvfs). The 9p one is slow enough that a plain
`git status` there ran >90s at 62% CPU and pushed load average to 18 — that
slowness is the entire motivation in `augloop_wsl_build.md`. Do not run
repo-wide git/build commands against `/mnt/c`.

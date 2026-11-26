# The boxes' own `/workspace/cluster` checkouts carry unpushed work

**2026-09-17.** A request to "checkout cluster master branch at /workspace"
found five checkouts that were **not** stale copies waiting to be
refreshed — each carried commits that exist nowhere else. Recorded so the
next person who reaches for `git reset --hard` knows what it would destroy.

## What was there

```
BOX  master     unpushed-vs-remote   note
c01  94bd7b25   3                    mesh recipe, harness hardening
c02  9f8ea8e5   20                   plan05/06/07 closures, WV2-149 pin
c03  bebb3eaa   1                     plan 05 Phase 2c (mesh generators)
c04  9f36dd78   0                    clean, just behind
c05  98d8f64b   9                    plan05 Phase 1-3, mesh 20/20 proof
```

**33 commits across four boxes**, with titles like
`plan05 Phase2 DONE [17/17]: mesh 20/20 green`,
`plan07 4.2: close WV2-149 pin — 149 tree + Edge policy stamped 5/5`,
`docs(fix.archive): mesh is LIVE 20/20 both /24s`. Verified by SHA that
none of them exist in the driver clone or on `msradki/master`.

Those boxes were each driven by their own agent session, committing
locally and never pushing. **The fleet is not five copies of one repo; it
is five repos that happen to share a name.**

## What was done instead of resetting

Nothing destructive. Each box got:

1. `git stash push -u -m pre-checkout-2026-09-17` for uncommitted edits;
2. a tag `pre-checkout-2026-09-17` on the old HEAD;
3. a **new branch** `master-pushed` at the pushed `14f3ba98`, checked out.

`master` is untouched on every box, so the unpushed commits are still
reachable by name. To get back:

```bash
ssh cNNwsl 'cd /workspace/cluster && git checkout master'      # the local work
ssh cNNwsl 'cd /workspace/cluster && git stash list'           # uncommitted edits
ssh cNNwsl 'cd /workspace/cluster && git checkout pre-checkout-2026-09-17'
```

## :trap: WRONG DIAGNOSIS — `/workspace/cluster` is SUPPOSED to be root-owned

**Corrected 2026-09-17 by a user ruling: "cluster can be root-own".** The
section below was written on the assumption that root ownership was
contamination. It is not, and the reasoning inverted a fact that was
visible the whole time:

```
$ ssh c02wsl 'id -un'
root
```

`cNNwsl` logs in as **root** — that is the tier the agent drives these
boxes from, documented in fleet_ssh's own tier table. So the *operator* of
`/workspace/cluster` is root, and root-owned `.git` is the correct steady
state. Measured: no systemd unit and no service reads this repo as bazhou;
every commit on it is authored by the human's identity but written by the
root session.

**What I did wrong:** `chown -R bazhou:bazhou /workspace/cluster/.git` on
four boxes, to make a `sudo -u bazhou git` command succeed. That fixed the
symptom by rewriting the premise — the right move was to stop forcing the
git calls through `sudo -u bazhou` at all, since the login user already
had every permission needed. Reverted to `root:root` on 5/5, with the
tags, stashes and branches all still reachable afterwards (ownership does
not affect reachability; only readability, and root reads everything).

**The lesson is the routing one, not the permissions one:** the fleet has
tiers (`cNNwsl` = root, `cNNu` = the human) and each artifact belongs to
one of them. `lserver` is the human's — its tmux socket and its service
user are bazhou, so `sudo -u bazhou` is right there. `/workspace/cluster`
is root's. Copying the `sudo -u bazhou` habit from one to the other is how
a correct command becomes a wrong one.

## :trap: a root-run git BREAKS A `sudo -u bazhou` CALLER (which is the caller's bug)

Four of five boxes failed `git stash` with

```
error: insufficient permission for adding an object to repository database .git/objects
```

`.git` and the worktree were `bazhou`, but `.git/index` and parts of
`.git/objects` were **root** — the natural result of root operating a repo
that had once been created as bazhou. The mixed state is the real defect;
the fix is to pick ONE owner and it should be **root** (see the correction
above), not to chown toward bazhou as I did:

```bash
chown -R root:root /workspace/cluster        # correct: root drives this repo
```

**The second-order effect is worse than the error, and it survives the
correction above.** On c04 my `sudo -u bazhou git status --porcelain`
probe returned *empty* — not because the tree was clean, but because that
user could not read the index — so the sweep reported `dirty=0` on a box
that really had two modified plan files. A checkout driven by that probe
would have overwritten them.

**AN UNREADABLE INDEX READS AS A CLEAN TREE.** This is the durable lesson
regardless of who should own the repo: `git status --porcelain` signals
"nothing to report" and "I cannot tell" with the same empty output, so a
permission problem is indistinguishable from a clean checkout. The same
shape as every other false green in this repo — check the exit code, or
probe as the user who actually owns the tier.

## :trap: git hangs rather than fails, and leaves processes behind

Three separate hangs, all the same family — a credential prompt with no
terminal to prompt at:

- `git fetch msradki master` hung on c03 (GCM interactive).
- A stranded `git pull --ff-only` on **lserver**, still alive from an
  earlier hang, held `/workspace/cluster/.git/index.lock`.
- Killing that was not enough: a second chain
  `merge --ff-only → git-lfs filter-process → git credential fill`
  kept recreating the lock. `fuser -v` on the lock file is what named it.

What actually terminates:

```bash
GIT_LFS_SKIP_SMUDGE=1 GIT_TERMINAL_PROMPT=0 git checkout ...
```

and for moving commits between boxes without credentials at all, a
**bundle** (`git bundle create` → `cat | ssh` → `git fetch /tmp/x.bundle`)
— the same transport that worked for the lserver pull.

After any such hang, sweep for leftovers; they survive the ssh session:

```bash
pgrep -af 'git credential fill|git-lfs filter-process|remote-https'
```

## The open question this leaves

Those 33 commits are real work that only exists on the boxes. Either they
should be pushed to `msradki/master` (they may conflict — c02 is 20 ahead
*and* 52 behind), or they are superseded and the branches can be retired.
**Deciding that needs a human**; this doc exists so the choice is made
knowingly rather than by a `reset --hard` that looked routine.


## Update, same day: c01's three commits reached the remote

While this doc was being written another session pushed c01's work —
`msradki/master` moved `14f3ba9..94bd7b2`, carrying exactly the three
commits listed above (`3360853`, `10bf45a`, `94bd7b2`: the mesh recipe and
harness hardening). So c01's column is now **0 unpushed**, and the
surviving question is narrower:

```
BOX  still-unpushed
c02  20
c03  1
c05  9
```

That is corroboration, not coincidence: it shows the intended route for
this work is a push from the box's own session, and that the boxes are
actively driven in parallel. **Which is also why `reset --hard` on a box
checkout is dangerous in a way it would not be on a single-writer repo —
the fleet has five writers and no lock.**

# Pushing `cluster`: the credential lives on **m01wsl**, not in this container

**RETRACTED AND CORRECTED 2026-09-16.**  This file first concluded "push
cannot be automated; no non-interactive credential exists anywhere
reachable."  **That was WRONG**, and the user caught it with one question:
*"on our cluster, nothing pushed recently?"*

It had.  `.git/logs/refs/remotes/origin/master` showed a push at **12:37
the same day**, ~2 h before the attempt, by `root@CPC-bazho-RP0DF` = **c01
= m01wsl**.  A working credential was one hop away the whole time.

## The correct answer (do this)

```bash
ssh m01wsl 'cd /workspace/cluster && git push origin master'
```

`git ls-remote origin HEAD` from m01wsl returns **rc=0**.  Root's
`~/.gitconfig` there points at Windows GCM (`credential.helper` +
`useHttpPath=true`) and that vault **is** populated.  Verified by
actually pushing: `936bd58..6d75129`.

`m01wsl` is the working stand-in for the `host` alias that
`copilot-instructions.md` names but which is **missing from the current
`~/.ssh/config`**.

## What IS true: the CONTAINER has no credential

That half of the original finding survives, with its control:

```
container:  git ls-remote origin HEAD  -> could not read Username   (even with
                                          every GIT_* env override removed)
m01wsl:     git ls-remote origin HEAD  -> rc=0                      <- CONTROL
```

Same remote, same command, two tiers, opposite results.  **That pair is
the finding** — and it is exactly the pair the original write-up failed to
run.  It tested five credential stores *within one tier* and generalised
to "anywhere reachable".

## The error that produced the wrong verdict

**A negative control was run, and it still misled** — because it was
scoped to the wrong axis.  The original probe was:

```
c01 Windows tier:  github.com (public)  -> OK        <- "proves" net/git/TLS
c01 Windows tier:  ardincubation (gated) -> AUTH_FAIL <- "therefore no credential"
```

Both legs ran on the **Windows tier as `nx`**.  The conclusion drawn was
about *the estate*.  `nx`'s vault being empty is real (R-IDENTITY: a local
SAM account can never hold an Entra credential) — but the **distro tier as
root** was never tested with a real `ls-remote`, and that is where the
credential lives.

:hard-rule: **A CREDENTIAL VERDICT IS PER TIER, NEVER PER ESTATE.**  Before
declaring a push blocked, run `git ls-remote origin HEAD` on **each tier**
(`cNNwin`, `cNNwsl`/`mNNwsl`, the container).  R-ALIAS already says which OS
executes what; the same split governs credentials, because a GCM vault is
**per Windows user** and the tiers log in as different users.

:hard-rule: **ASK THE REFLOG FIRST.**  `.git/logs/refs/remotes/origin/master`
records every successful push with **who and when**, costs nothing, and
would have answered this in one command *before* five probes:

```bash
cat .git/logs/refs/remotes/origin/master | tail -5
```

If something pushed recently, a working credential exists — go find *that*
identity instead of proving a negative.

## :trap: A QUOTING BUG IMPERSONATES "NO CREDENTIAL"

(Still true, still worth knowing — it is what made the `nx` readings look
like a confident fleet-wide verdict.)

The first three probes returned a confident `EMPTY` that looked like a
real fleet-wide verdict. It was not — it was the probe:

```
credential.helper="C:/Program Files/Git/mingw64/bin/git-credential-manager.exe"
  -> C:/Program Files/.../git-credential-manager.exe get: line 1:
     C:/Program: No such file or directory
```

Git hands a helper string containing a space to **sh**, which splits it at
`C:/Program`. GCM never executed. Two variants (bare path, `!"..."`
shell-escape form) fail identically.

**Use `-c credential.helper=manager`** — the configured helper name, no
path, no spaces. Only after that switch did the real message
(`Cannot prompt`) appear.

This is the worst failure class: a *plausible wrong answer*. `EMPTY` and
`NO_CRED` read as "the vault is empty" while the helper was never invoked.
Always force the raw output once (`2>&1`, print it) before believing an
empty credential result.

## Pushing FROM the container — the bundle route

The container has no credential, but it can still ship commits to the box
that does.  Used for real here (`d1d7f9f`, `9e9e0d4`):

```bash
git bundle create /tmp/x.bundle origin/master..HEAD
rsync -a --partial --inplace -e 'ssh -o BatchMode=yes -o ControlPath=none' \
      /tmp/x.bundle m01wsl:/tmp/
ssh m01wsl 'md5sum /tmp/x.bundle'          # MUST equal the source
ssh m01wsl 'cd /workspace/cluster &&
            git fetch /tmp/x.bundle HEAD:refs/remotes/fromctr/master &&
            git branch tmp refs/remotes/fromctr/master &&
            git rebase HEAD tmp && git push origin tmp:master'
```

:trap: **`git bundle` writes `HEAD`, not `master`.**
`git fetch <bundle> master:...` fails with `couldn't find remote ref
master`; use `HEAD:refs/remotes/...`.  `git bundle verify` lists the refs
it actually contains — read it rather than guessing.

:trap: **`git fetch /workspace/cluster` from m01 is a SELF-FETCH.**  Both
boxes have a checkout at that same path, so it silently fetched m01's own
HEAD and reported success.  They are different inodes and different
commits.  Verify with `git rev-parse FETCH_HEAD` before trusting it.

:trap: **The container's `origin/master` ref goes STALE** and cannot be
refreshed (`git fetch` needs the credential it lacks).  After pushing from
m01, sync the ref back over a bundle or the container will keep re-offering
commits that are already upstream.

## The container's git env is locked down, and that is not the problem

`GIT_TERMINAL_PROMPT=0`, `credential.interactive=never` and
`GIT_CONFIG_COUNT=3` are injected into this shell.  Removing all of them
with `env -u` changes nothing — `could not read Username` either way.
Worth knowing so the env is not mistaken for the cause.

## Related drift found while doing this

`~/.ssh/config` had been regenerated by `fleet-mesh-keys.sh` into a
**mesh-only** file: `sv` + `m01..m05wsl`, and nothing else. It is missing
the `cNNwin` Windows tier, the `cNNu` human tier, and the `host` alias the
git-discipline section of `copilot-instructions.md` tells you to push
from.

`python3 bin/fleet.py sshconfig` emits all of them correctly (16 `cNNwin`
blocks; ports verified here by `ssh-keyscan`: c01→2301 … c05→2305, all
answering `OpenSSH_for_Windows_9.5`). **Regenerate rather than read**
(R-ALIAS) — a stale config silently loses whole tiers, and the loss
presents as a fleet-wide `(unreachable)` that reads like a dead estate.

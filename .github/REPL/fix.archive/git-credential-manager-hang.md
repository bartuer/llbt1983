# A Windows credential helper hangs `git` forever on 20 of 31 boxes

MEASURED 2026-10-03 while executing plan 72 (`72.copilotdatasets.sync.org.txt`).

## The symptom, and why it reads as the wrong thing

Three boxes were told to `git clone` the same 56G repo at the same moment.
Two passed 1 GB. The third sat at **exactly 1 MB for more than six minutes**.

The natural reading is "that box has a slow link". It does not. From the
stalled box:

```
$ git ls-remote https://office.visualstudio.com/.../CopilotDatasets HEAD
rc=0                      # network is FINE
```

`du` is the wrong instrument here: a stalled clone and a slow clone produce
the same flat-ish number, and only one of them will ever finish.

## Root cause

`/root/.gitconfig` on the stalled box:

```
credential.helper = !"/mnt/c/Program Files/Git/ucrt64/bin/git-credential-manager.exe"
```

That is the **Windows** GCM, reached over WSL interop. It wants to show an
interactive prompt. A clone started over non-interactive ssh can never
answer it, so the helper blocks forever and the clone blocks behind it. The
working boxes had the headless `/opt/fleet-token/bin/git-credential-fleet`.

## The diagnosis that actually discriminates

```bash
pgrep -af credential-manager      # a live "... get" process IS the stall
```

A `git-credential-manager.exe get` sitting in the process list is the whole
answer. Pair it with the size tell: **frozen at ~1M while peers grow**.

## Fix (reversible, back up first)

```bash
cp /root/.gitconfig /root/.gitconfig.bak.plan72
git config --global --unset-all credential.helper
git config --global credential.helper /opt/fleet-token/bin/git-credential-fleet
```

## :trap: `git -c credential.helper=...` DOES NOT FIX IT

This is the part that cost the most time. Git **appends** credential helpers
rather than replacing them, so a per-command `-c credential.helper=<good>`
leaves the global GCM entry in the list, it still runs first, and it still
blocks. The clone looks unfixed and you conclude the helper is innocent.

**The global value must be UNSET**, not overridden.

## :trap: do not `pkill -9 -f credential-manager` over ssh

The pattern matches the `/init` WSL-interop chain, and killing it **kills
your own ssh session** (rc=255, no output — it looks like the remote command
failed). The orphaned `... get` pids also survive `kill -9` from the Linux
side; they are harmless once the clone itself is gone. Remove the partial
clone and move on rather than fighting them.

## :trap: `nohup ... &` alone did not survive ssh exit

A long clone launched with plain `nohup ... &` vanished when the ssh session
ended, leaving the directory at 1M — **indistinguishable from the credential
stall above**. Two different bugs, one symptom.

```bash
setsid nohup git clone <url> > /tmp/cd-clone.log 2>&1 < /dev/null &
```

and then VERIFY rather than assume:

```bash
pgrep -fc git-remote-https        # must be non-zero
```

## Scale: this was not one bad box

Fleet audit after the first fix (R-FLEET: per-box rows, never a fleet verdict):

```bash
fleet-ssh.sh -b all helper='git config --global --get credential.helper \
  | grep -q credential-manager && echo GCM_BLOCKS || echo ok'
```

**20 of 31 boxes** carried it: c09-c14, c16, c17, cj00-cj08, cj10, cj11,
helix. Clean: c00-c08, c15, and cj09/c04 (the latter two after repair).

All 31 were repaired in one fan-out and re-verified **31/31 ok, zero
STILL_BAD**. Each repaired box keeps `/root/.gitconfig.bak.plan72`.

This also silently explains an unrelated earlier failure in the same session:
a `git push` from helix failed to authenticate against a remote it should
have had access to. helix was one of the 20.

## Why it matters beyond plan 72

Plan 72's relay phases use **rsync**, not git, so the corpus fan-out was never
at risk. The exposure is everything else: any `git pull`/`push`/`clone` driven
over ssh automation on those 20 boxes would hang indefinitely rather than fail
fast. A hang is worse than an error — it consumes a session slot and reports
nothing.

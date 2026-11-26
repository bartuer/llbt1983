# `fleet-wsl-sshd` is not a keepalive — running it emptied root's `authorized_keys`

MEASURED 2026-09-22 on **c05** (`CPC-bazho-ZLP0K`, 10.30.5.74) during
plan 23's teardown. One box, distro tier lost, container tier survived.

## What happened, in order

1. Teardown ran clean on c02–c05 (`PROBLEM=` empty on all four).
2. Item 5.2a renamed `fleet-wsl-*` → `fleet-vm-*`. On c05 that was **two**
   tasks: `fleet-wsl-boot` and `fleet-wsl-sshd`.
3. The renamed tasks sat `Ready/267011` — registered but never started,
   because a rename resets run state (see the sibling finding below).
4. To match the untouched control (c01: `Running/267009`), every
   `fleet-vm-*` task was `/End`-then-`/Run`. That **started
   `fleet-vm-sshd`**, which had been merely *registered* for who knows
   how long.
5. It exited `RC=0` — success — and c05's distro stopped accepting our
   key on 2200.

```
before   m05  CPC-bazho-ZLP0K   (answered every probe all session)
after    m05  root@10.30.5.74: Permission denied (publickey)
```

## It is an AUTH failure, not a dead box — and that distinction is the fix

Graded with a positive control in the same pass, because "permission
denied" and "host down" need opposite responses:

```
10.30.5.74:2200   OPEN     <- sshd is UP and listening
10.30.5.74:2222   OPEN     <- the container tier answers
10.30.5.74:22     refused  <- we disabled Windows sshd earlier, expected
ssh -v            "Authentications that can continue: publickey"
                  -> the server ANSWERED and rejected the key
```

So `/root/.ssh/authorized_keys` on the distro was rewritten. Confirmed
not to be a client-side problem — **a peer holding the identical fleet
key fails the same way**:

```
from c04, /root/.ssh/nx.rsa -> root@10.30.5.74:2200
  root@10.30.5.74: Permission denied (publickey)
from c05's OWN container, same key, via 172.17.0.1 and 10.30.5.74
  Permission denied (publickey)   (both)
also rejected: bazhou@10.30.5.74:2200 (the human tier)
```

Four independent clients, one verdict: the key is not in the file any
more.

## Why the task did this

`fleet-wsl-sshd` runs `wsl.exe -d Ubuntu -u root --exec /bin/bash
/mnt/c/Users/Public/fleet-sshd.sh`. That payload is delivered by
`bin/wsl-task-run.ps1:54-55` and is a **bootstrap** script — it
(re)installs the distro's sshd and writes an `authorized_keys` from
whatever key material the Windows side hands it.

By the time it ran, plan 23 had already removed the fleet key line from
`administrators_authorized_keys` and deleted the `nx` account. So it
did exactly what it was written to do — rebuilt `authorized_keys` from a
Windows-side source **that the teardown had just emptied** — and
reported success.

> **A bootstrap script is not idempotent with respect to a teardown.**
> It reconstructs state from a source of truth; remove that source and
> it reconstructs *nothing*, successfully.

## The three real lessons

**1. A task that is merely REGISTERED has not necessarily RUN.**
`fleet-wsl-sshd` sat `Ready` on c05 indefinitely. Nobody knew what it
would do when started, because nobody had started it. Renaming it and
then starting it — to make its state match a healthy control — is what
executed a stale bootstrap against a freshly-changed world.

**2. `/End`-then-`/Run` is correct for `fleet-vm-boot` and WRONG as a
blanket action.** `fleet-vm-boot`'s action ends in `exec sleep infinity`,
so `Running/267009` *is* its healthy steady state and starting it is
right. `fleet-vm-sshd` is a **one-shot** — `Ready/0` is its healthy
state. Applying the boot task's remedy to every `fleet-vm-*` task
conflated a supervisor with a one-shot installer.

**3. The container tier is a genuinely independent way in, and it paid
off here.** It runs its own sshd on 2222 with its own
`authorized_keys`, unaffected by anything on the distro:

```
ssh -i ~/.ssh/nx.rsa -p 2222 root@10.30.5.74
  -> CPC-bazho-ZLP0Kctr, up 4 days, /root/.ssh/authorized_keys = 6 lines
```

It is not a route *to* the distro (no docker socket, no `/mnt/c`), so it
cannot self-repair this — but it proves the machine is alive and gives a
place to stand.

## Recovery

The distro needs a key written back into `/root/.ssh/authorized_keys`,
and every remote path into it authenticates against that file. So this
needs one of:

- a **human logon** to the Dev Box (the sanctioned remote connection),
  then `wsl -d Ubuntu -u root` and append the public key — the same
  R-IDENTITY limit plan 23 item 0.1 budgets a human for; or
- re-enabling Windows sshd briefly via that logon to push the key.

**Do not delete the box.** It holds a box-local `/workspace/cluster`
checkout, its container, and its service tier
(`fix.archive/box-local-cluster-checkouts.md`).

## What to change before this can happen again

- **Never start a `fleet-*` task whose payload you have not read.**
  Grade `TASKSTATE` per task *kind*: supervisors want
  `Running/267009`, one-shots want `Ready/0`.
- `bin/fleet-task-rename.ps1` must only `/End`-`/Run` a task whose
  action contains `sleep infinity`. Renaming is safe; starting is not.
- The teardown and the bootstrap are now **mutually inconsistent** —
  `fleet-sshd.sh` rebuilds from a Windows source the teardown removes.
  Plan 23 Phase 2 rewrites the provisioner; that rewrite must drop the
  Windows-side key staging, or a reprovision will keep producing this.

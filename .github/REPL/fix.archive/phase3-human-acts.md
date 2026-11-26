# Phase 3's remaining work is THREE HUMAN ACTS, not three tasks

Measured 2026-09-09. Phase 3 has six open items; every one of them is
either finished-except-for-a-human, or blocked behind one of these three
acts. None is blocked on code we have not written.

This file exists so the acts can be handed over as a list, rather than
rediscovered by the next session.

## The three acts

### 1. Give `sv` (47.77.236.244) a SEPARATE ADMIN KEY — unblocks 3.10, 3.7, 3.8

The relay key was rotated and restricted to
`restrict,port-forwarding,command="/bin/false"`. That was **right for the
boxes**, which only ever need a reverse forward — and wrong as the *only*
credential, because the same key is now the admin path too.

Re-verified today; the restriction works exactly as specified:

```
ssh sv 'whoami'            -> (empty)      command="/bin/false"
ssh -s sv sftp             -> (empty)      subsystem refused
ssh -W 127.0.0.1:2301 sv   -> SSH-2.0-OpenSSH_for_Windows_9.5   forwarding OK
```

helix's **live** control master to sv is not a way back in — an old
session can outlive a rotation, so it was worth testing, but the
restriction is per-key and evaluated on the `authorized_keys` line:

```
helix: ssh -O check sv   -> Master running (pid=9295)
helix: ssh sv 'id'       -> (empty)
```

The only credentials that exist on any machine we control are `nx.rsa`
(revoked on sv) and `relay2` (forwarding-only) — on **both** this
container and helix. So this needs console/portal access to
47.77.236.244, which no machine in the cluster has.

Then, at the console:

1. add a separate **unrestricted admin key** for humans/tooling;
2. keep `relay2` restricted for the boxes — that part was correct;
3. add CI04's public key with the same box restriction:

```
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICcKBj3/5WAiS2vvmok9JOl65iZ+WYABx2Kk+CueQ9H8 ci04
```

**Why this is the hinge:** 3.7 (pilot) needs CI04 on the relay, and 3.8
(rollout) is blocked on 3.7. Confirmed CI04 is genuinely absent — no
forwarded port answers for it:

```
127.0.0.1:2303 / 2304 / 2305 / 2404  through sv -> all silent
```

CI04 is otherwise **ready**: sshd, the `nx` account, the fleet key,
proven outbound reach to sv from centralindia, and it generated its own
keypair so no private key ever crossed a log. It is one
`authorized_keys` line away from joining.

### 2. Mint ONE ADO PAT — unblocks 3.5, and with it 3.6b

The feeds require credentials; this is measured, not assumed:

```
https://office.pkgs.visualstudio.com/_packaging/AugmentationLoop/npm/registry/  -> 401
https://pkgs.dev.azure.com/office/_packaging/AugmentationLoop/pypi/simple/      -> 401
```

Git Credential Manager **cannot** substitute, though the provisioner
already wires it for git. Queried non-interactively on helix:

```
dev.azure.com / office.pkgs.visualstudio.com / pkgs.dev.azure.com
    -> username=NONE   password_len=0
```

GCM returns nothing without a human at the box, so it cannot feed an
unattended npm/pip. The PAT is irreducible (R-IDENTITY: bridge with
**artifacts**, not identity — a human mints it once, then it is copied).

Everything around it is done. `bin/ado-auth.sh` writes the public half
unaided and takes the token from the environment:

```bash
bin/ado-auth.sh --check      C01wsl C02wsl      # report, change nothing
bin/ado-auth.sh --urls-only  C01wsl C02wsl      # public half now
ADO_PAT=$(cat pat.txt) bin/ado-auth.sh C01wsl C02wsl   # token half
```

Proved end to end on helix with a **dummy** PAT, then restored:

```
--urls-only    npmrc=105B mode=600 token=no   pipconf=94B  mode=600
ADO_PAT=dummy  npmrc=421B mode=600 token=yes  pipconf=134B mode=600
dummy PAT against the pip feed -> HTTP 401
```

That 401 is the useful part: the request now **carries** credentials and
the server is evaluating them, so a real PAT is the only variable left.

Scope needed: **Packaging (Read)**. Secrets travel ssh/scp only — never
`fleet run`, which echoes its payload into a retained service-side log.

### 3. Take the Docker Desktop licence report to the pool owner — closes 3.2b

3.2b cannot be closed by the fleet: removing Desktop from a pool
definition is a Dev Center image change, and we do not uninstall on a box
a human may be using.

The report corrects its own earlier estimate — the exposure is
**<= 14 boxes across 2 image definitions, not ~31** — and it must exclude
helix, whose copy is user-installed and in active use. Full detail and
the evidence: `docker-desktop-licence-exposure.md`.

## What is NOT blocked

Everything else in Phase 3 is code, and it is written and verified. Two
real bugs were found and fixed while measuring the above, both of which
were silently corrupting results:

- **`fleet prun` returned one box's answer for every box** — fixed
  remote filenames raced under `asyncio` fan-out. Five boxes, five
  identical rows, rc=0, all wrong.
- **`C01` and `C02` shared one ssh ControlPath** — every generated host
  is `127.0.0.1` and ports repeat across boxes, so the mux socket
  collapsed. Presented as "the relay is flaky" while every layer answered
  individually.

Both belong to the same family: **rc=0, a plausible table, wrong
answers.** Neither would have been caught by a test that only asked
whether a command succeeded.

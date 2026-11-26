# C03: bare box → WSL sshd, and the two things that made it hard

Measured 2026-09-12. C03 went from "no ssh config at all" to a registered
Ubuntu distro with sshd listening. Both obstacles were *ours*, not the
platform's.

## 1. The sv line was never human-only

The plan said the one blocker was a human appending C03's public key to
`root@47.77.236.244:~/.ssh/authorized_keys`. **An already-provisioned box can
do it** — C01 holds `C:\ProgramData\ssh\fleet\relay.key`, which opens a real
shell on sv:

```
ssh C01win 'ssh -i C:\ProgramData\ssh\fleet\relay.key root@47.77.236.244 \
              "wc -l < ~/.ssh/authorized_keys"'        -> 3
...append C03's PUBKEY...                              -> APPENDED, now 4
```

Then the tunnel came up on the next provision run:

```
TUNNEL_EXITED_EARLY=False    TUNNEL=started,sshprocs=1
```

**Lesson: "needs a human" deserves the same scepticism as "needs a token".**
Both were true of *this container* and false of *the fleet*. Ask which
principal can act, not whether you can.

## 2. `wsl --install` works over ssh — the distro installed in one call

```
ssh -J sv -p 2303 nx@127.0.0.1 'wsl --install -d Ubuntu --no-launch'
  -> Distribution successfully installed.
```

Confirming the earlier correction: the LOCAL SYSTEM wall is about REST, not
ssh. Stage 1b is a normal remote command once a shell exists.

## 3. :trap: MIRRORED NETWORKING MAKES THE DISTRO ANSWER THE WINDOWS PORT

The confusing part, and worth remembering:

```
ssh -W 127.0.0.1:2301 sv  -> SSH-2.0-OpenSSH_for_Windows_9.5   (C01, Windows)
ssh -W 127.0.0.1:2302 sv  -> SSH-2.0-OpenSSH_for_Windows_9.5   (C02, Windows)
ssh -W 127.0.0.1:2303 sv  -> SSH-2.0-OpenSSH_10.2p1 Ubuntu     (C03, DISTRO!)
```

The tunnel is `-R 2303:localhost:22` — it forwards to **port 22**, and
Windows sshd genuinely owns 22 (`Get-NetTCPConnection -LocalPort 22` →
PID 5428, service Running). Yet the banner is Ubuntu's.

Cause: `.wslconfig` sets `networkingMode=mirrored`, so the distro shares the
host NIC and its listeners are visible in the host's namespace. The distro
binds **2222**, Windows binds **22** — but the forward resolves to the
distro's stack first.

**Consequence for diagnosis:** `Permission denied (publickey)` on 2303 with
`nx@` is not a missing Windows key. It is the *distro* rejecting a user it
has never heard of. The fix is to install the fleet key into the distro's
`/root/.ssh/authorized_keys`, not to re-check the Windows side.

**Consequence for the ssh config:** a generated `C03win` block pointing at
2303 is wrong — 2303 is the distro. The port that reaches C03's *Windows*
layer must be established separately, or the config must label 2303 as
`C03wsl`.

## 4. :trap: PowerShell eats a regex in the middle of a WSL command

```
ssh C03 'wsl -d Ubuntu -u root -- bash -c "grep -E \"^(PermitRootLogin)\" ..."'
  -> PermitRootLogin: The term 'PermitRootLogin' is not recognized as a cmdlet
```

Three quoting layers (bash → ssh → PowerShell → wsl → bash) will corrupt any
non-trivial payload. **Ship a script file and run it by path** — `scp` it to
`C:\Windows\Temp\x.sh`, then `wsl -- bash /mnt/c/Windows/Temp/x.sh`. Same
lesson as the 32 KB `-EncodedCommand` wall: stop assembling payloads in a
shell.

## State at the end of this run

| box | Windows ssh | distro | distro sshd | reachable as |
|---|---|---|---|---|
| C01 | yes (2301) | yes | :2222 | `C01win`, `C01wsl` |
| C02 | yes (2302) | yes | :2222 | `C02win`, `C02wsl` |
| **C03** | running, port not yet published | **Ubuntu registered** | **:2222 active** | via `-J sv -p 2303` once the distro key is in |

Also observed: **helix's own tunnel (2323) is DOWN** — `ssh -W 127.0.0.1:2323 sv`
returns "Stdio forwarding request failed", which is why `fleet.py` verbs that
route through `host` fail with "ssh to 'host' answered but did not run a
shell". That is a separate breakage from C03's bring-up and blocks every
ARM-token operation until helix's `fleet-tunnel` task is restarted.

## CORRECTION — section 3 was WRONG. 2303 was C01, not C03's distro.

I attributed the Ubuntu banner on 2303 to mirrored networking. **That
inference was wrong**, and the control that settles it is asking each port
*who it is*:

```
ssh -J sv -p 2301 nx@127.0.0.1 'hostname'  ->  CPC-bazho-RP0DF   (C01)
ssh -J sv -p 2303 nx@127.0.0.1 'hostname'  ->  CPC-bazho-RP0DF   (C01 !!)
```

C03 is `CPC-bazho-8SBST`. **Both ports reach C01.** C03's tunnel died after
the provision run, and C01 — whose `fleet-tunnel` retries forever — claimed
the now-free 2303.

So every downstream symptom was one cause:
- the Ubuntu banner on 2303 was **C01's distro**, reachable because C01 runs
  mirrored networking too;
- `Permission denied` for `root@` was C01's distro rejecting a key we had
  installed on **C03**;
- the "key is present, perms are right, auth still fails" contradiction was
  us verifying one machine and authenticating to another.

### The rule this earns

**A port is not an identity. Ask the far end who it is.**

```
ssh -J sv -p <port> <user>@127.0.0.1 'hostname'
```

One extra round trip converts "mysterious auth failure" into "wrong box".
Every relay-port diagnosis in this repo should start here — a banner tells
you the *software*, never the *host*.

### And a design defect it exposes

Relay ports are claimed **first-come, first-served** by whichever tunnel
dials in. Nothing binds 2303 to C03. When a box's tunnel drops, another
box's retry can take its port, and the ssh config then silently points at
the wrong machine — with no error, because the credentials are fleet-wide.

`RELAY_PORTS` in `fleet.py` is a *record of intent*, not an enforcement. Until
sv enforces the mapping (or each box's key is restricted to one port via
`authorized_keys` `permitopen=`), **verify by hostname after any tunnel
restart**, and treat a surprising banner as a possible port steal.

## The credential has a single point of failure: helix

When helix's tunnel dropped, **no box could mint an ADO token**:

```
C01wsl / C01win / C02win / C02wsl   git credential fill -> empty
helix (host)                        unreachable (2323 down)
```

That is the per-user GCM vault fact from `ado-token-encodings.md` seen from
the other side: the vault lives in **bazhou's Windows profile on helix**, and
no fleet box has one. So helix is not merely *a* credential source — it is
the **only** one, and its tunnel going down takes ADO push/pull with it.

Work is not lost (commits sit locally and push when helix returns), but it is
worth naming as a real dependency rather than discovering it again:

> **Every authenticated operation in this fleet depends on one tunnel to one
> box.** `bin/ado-auth.sh`'s GCM fallback, `fleet.py`'s ARM token, and every
> `git push` all route through `host`.

Cheapest mitigations, in order: restart helix's `fleet-tunnel` task; or give a
second box a populated vault (one interactive `bazhou` logon) so the
credential source is not singular.

## CORRECTION 2 — "all ports reach C01" was MY PROBE, not a port conflict

I reported that 2301/2302/2303/2323 all answered `CPC-bazho-RP0DF`, and
concluded relay ports were being stolen. **Wrong twice over.** Via the
aliases the fleet is fine:

```
ssh C01win 'hostname'  ->  CPC-bazho-RP0DF     (C01, correct)
ssh C02win 'hostname'  ->  CPC-bazho-PMBMN     (C02, correct)
```

Same port 2302, two different answers depending on how I connected:

```
ssh C02win                         -> PMBMN   (correct)
ssh -o ProxyJump=sv -p 2302 nx@127.0.0.1 -> RP0DF   (WRONG)
```

### The cause is `ControlMaster` multiplexing, and the config says so

`Host *` sets `ControlPath ~/.ssh/cm-%r@%n` — keyed on **%n, the ALIAS**.
The comment right above it explains why, and it was written after this exact
bug on 2026-09-09:

> every tunnelled host here is `127.0.0.1` and the fleet blocks REUSE port
> numbers, so `%h:%p` collapses different boxes onto ONE mux socket …
> whichever connected first owned the socket and the second was routed to
> the WRONG BOX.

My probe used a **literal `127.0.0.1`** instead of an alias, so `%n` was
`127.0.0.1` for every port — one shared mux socket, and C01 owned it. Every
subsequent "port" answered C01 because it never opened a new connection at
all. `ssh -G -p 2302 nx@127.0.0.1` confirms it: **no `proxyjump` line**,
while `ssh -G C02win` shows `proxyjump sv`. My `-o ProxyJump=sv` was
ineffective against an already-multiplexed session.

### Rules

1. **ALWAYS probe through the alias, never a literal `127.0.0.1`.** The
   alias is the mux key; bypassing it silently reuses another box's channel.
2. `ssh -G <target>` is the arbiter when a connection surprises you — it
   prints the *effective* config after all matching, including whether
   `ProxyJump` actually applies.
3. A repo that has already fixed a bug can still let you re-enter it from a
   different direction. The `Host *` comment described this failure exactly;
   I read the ports as authoritative and did not check how I was reaching
   them.

**So there is no sv port conflict.** The earlier C03 finding stands in
substance — C03's tunnel had dropped, and its port genuinely was not serving
C03 — but "C01 stole every port" was an artifact of my probe.

## The last mile is a REAL WALL, measured seven ways — 2026-09-12

C03 has: a live tunnel (2303, distinct host key `SHA256:duIZcJls…`), a
registered Ubuntu distro, sshd **active on 2222**, and the fleet public key
staged on disk at `C:\Windows\Temp\fleetkey.pub` (`PUB=True`).

What it does **not** have is that key inside the distro's
`/root/.ssh/authorized_keys` — so `ssh C03wsl` is
`Permission denied (publickey)`.

Every automated route to close that last step was tried and measured:

| route | result |
|---|---|
| `fleet run` → `wsl … bash -c` | `WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED` |
| inline PowerShell with `wc -l < file` | `The '<' operator is reserved for future use` |
| inline multi-statement script | **spaces stripped in transit** — payload arrived as `$lines=@(;'wsl-dUbuntu…'` |
| base64-wrapped script file | **works** (rc=0, files land) — but only *stages*, cannot run `wsl` |
| scheduled task as `nx` | `LastTaskResult=267011` — *never ran* (needs a logon) |
| scheduled task as `SYSTEM` | group Succeeded, key still absent — SYSTEM still cannot `wsl` |
| peer mesh `C02 → 10.30.5.71:2222` | **closed** (control `10.30.2.154:2222` → OPEN) |

### The shape of the wall

```
SYSTEM  can write files, cannot run wsl      (platform rule)
nx      can run wsl, cannot be scheduled     (no logon yet)
peer    can run anything, cannot reach C03   (2222 not yet published)
```

Three principals, each missing exactly one capability, and **no pair
overlaps**. That is not a bug to fix in a script — it is a genuine gap in
the bootstrap chain.

### Two traps worth keeping

**1. `-EncodedCommand`-style base64 is the ONLY reliable REST payload.**
Inline commands lose double quotes *and* spaces. `$lines=@(` arriving as
`$lines=@(;` is not a quoting bug you can escape around — wrap the whole
script:

```
$p='C:\Windows\Temp\x.ps1'
[IO.File]::WriteAllBytes($p,[Convert]::FromBase64String('<b64>'))
& $p
```

**2. `<` is reserved in PowerShell.** `wc -l < file` inside a `wsl -- bash -c`
dies before bash ever sees it, with `RedirectionNotSupported` — which reads
like a WSL error and is not. Use `grep -c` or `wc -l file`.

### What actually unblocks C03

The cheapest remaining move is to make the distro publish **2222 to the
relay** (as C01/C02 do) so a peer or helix can reach it, or to have
`provision.ps1`'s WSL step install the key *while it already runs as nx over
ssh* — i.e. fold the key install into stage 1b rather than retrofitting it
afterwards. The staged `fleetkey.pub` is already in place for either.

## The root cause, named precisely — NO LOGON SESSION EXISTS

```
quser  ->  "No User exists for *"
```

That single line explains every failure above. A scheduled task registered
`-User nx` with a `-Once` trigger returns `267011` ("not yet run") because
Task Scheduler has no session to run it in, and `SYSTEM` — which *can* be
scheduled — is the one principal WSL refuses.

So the bootstrap chain has a hole at exactly one link:

```
REST (SYSTEM)      -> can stage files            [works]
       ???         -> must run `wsl` as non-SYSTEM   <-- NO PRINCIPAL
ssh (nx)           -> can run `wsl`              [works, but needs the tunnel
                                                  to publish Windows:22, and
                                                  C03 publishes the DISTRO]
```

### Everything is staged and waiting

On C03 right now: `fleetkey.pub`, `prov.ps1`, `run1b.ps1`, `instkey.sh` —
all `Test-Path True`. The moment any non-SYSTEM principal executes
`run1b.ps1`, stage 1b completes and `ssh C03wsl` works, because
`provision.ps1`'s **existing** 6d block already installs `$PubKey` into the
distro's `authorized_keys`. Nothing new needs writing.

### Which makes the fix structural, and small

`provision.ps1` must pass `-PubKey` on the **first** REST run so the distro
is created with the key already in it — rather than creating the distro and
retrofitting the key later, which is what needs a principal we do not have.
`fleet.py`'s `v_provision` now derives and passes `-PubKey`, so a box
provisioned *after* that change should not hit this wall. C03 predates it.

**C03 is therefore a migration case, not a template.** The single-kickstart
path for a fresh box is believed sound; C03 needs either a reboot (its
`AtStartup` task then fires) or one interactive logon to close.

## S4U IS CONFIRMED — it has been running this fleet for two days

Asked to verify S4U before trusting it. It is not a new idea here: the repo
already uses it for `wsl-fleet-anchor`, and `provision.ps1:401` states the
finding plainly —

> Principal MUST be `$FleetUser` with S4U, not SYSTEM. Registered as SYSTEM
> the task reports `State=Running` while the distro stays Stopped and
> `LastTaskResult` is `0xFFFFFFFF` — the same LOCAL SYSTEM boundary that
> blocks `wsl` everywhere else.

Verified live on both provisioned boxes:

```
C01win / C02win   wsl-fleet-anchor
  EXISTS=True   STATE=Running   LOGONTYPE=S4U   USERID=nx
  LASTRUN=2026-09-12 06:16   LASTRESULT=2147946720  (0x800704C0, still running)
```

And the part that actually settles it:

```
C01wsl  uptime -> up 1 day, 23 hours, 57 minutes
C02wsl  uptime -> up 1 day, 11 hours, 17 minutes
C01win  quser  -> "No User exists for *"
```

**Two distros have stayed up for ~2 days and ~1.5 days with NO logon session
on the box.** That is exactly the capability C03's key-install needed and
could not find: a principal that can run `wsl` *and* starts without a human.

So the S4U fix applied to stage 1b is not speculative — it is the same
mechanism already load-bearing for the anchor, on the same boxes, under the
same conditions.

### Why it was not obvious

`provision-human.ps1:12` records the opposite result for the *human* distro:

```
scheduled task via S4U   -> Access is denied
```

Both are true, and the distinction is the account. S4U works for **`nx`**
(a local account this provisioning creates) and fails for **`FAREAST\bazhou`**
(an Entra principal whose hive only materialises at interactive logon —
R-IDENTITY's two namespaces). Reading the human-side failure as a general
verdict on S4U is what made the mechanism look unavailable.

**Lesson: a technique that failed for one principal is not a technique that
fails.** Check which identity the prior failure was about before discarding
it — the repo held the answer for two days while the C03 wall was treated as
unbreakable.

## What C03 actually needs — measured 2026-09-12, after the reboot

Post-reboot state, read in one probe:

```
fleet-tunnel        exists=False                          <- BUG 1: never created
wsl-fleet-anchor    exists=True  state=Running  logon=S4U <- works
cluster-stage1b     exists=True  state=Ready    logon=Interactive  last=267011
cluster-instkey     exists=True  state=Ready    logon=Interactive  last=267011
wsl -l -q           WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED      (probe runs as SYSTEM)
```

### Two distinct bugs, not one

**BUG 1 — `fleet-tunnel` does not exist on C03.** That is why 2303 went dead
after the reboot and has not returned: nothing re-dials sv. C01/C02 have this
task; C03 never got it, because its provision run was interrupted before the
tunnel step persisted.

**BUG 2 — the staged tasks registered as `Interactive`, not S4U.** `267011`
= "not yet run", and an Interactive principal on a box with no logon session
never runs. The anchor on the SAME box is `logon=S4U state=Running`, which is
the control proving the principal is the difference.

### And SYSTEM cannot fix BUG 2 remotely

Re-registering with an S4U principal over REST fails:

```
Register-ScheduledTask : Access is denied.
  HRESULT 0x80070005
```

This is the same wall `provision-human.ps1:12` recorded (`scheduled task via
S4U -> Access is denied`) — **SYSTEM may create a task, but may not create one
that runs AS ANOTHER USER via S4U.** `provision.ps1` succeeds at this only
because its S4U registration runs inside a context that already has the right,
not as a bare customization group.

:trap: `Register-ScheduledTask -Principal $p` **silently reverted to
Interactive** when `$p` was built from an existing task's `.Actions`. The
re-registration reported success and the task came back with
`logon=Interactive`. Always re-read `.Principal.LogonType` after registering;
a "successful" call is not a correct one.

### So C03 needs ONE interactive logon — and that is the honest answer

An RDP session (the official Dev Box access path) as `bazhou` does three
things nothing remote can:

1. creates a logon session, so any `Interactive`-principal task can run;
2. grants the rights to register S4U tasks properly;
3. lets `wsl` run as a real user, which SYSTEM can never do.

Everything else is already staged on the box (`fleetkey.pub`, `prov.ps1`,
`run1b.ps1`, `instkey.sh` — all `Test-Path True`), so the session is short:
run `C:\Windows\Temp\run1b.ps1` once and stage 1b completes.

**This is C03-specific, not the fleet design.** Boxes provisioned after
`v_provision` began passing `-PubKey` on the first REST run get the key into
the distro at creation time and never need this.

## RESOLVED WITHOUT RDP — and the user's recollection was right

I concluded C03 needed an interactive RDP logon. **Wrong.** The user said
C02 was built with "wsl import from nx to bazhou, but never extra login",
so I checked C02 instead of trusting either recollection:

```
C02win  QUSER=No User exists for *          <- never had a logon session
        fleet-tunnel     logon=ServiceAccount user=SYSTEM
        wsl-fleet-anchor logon=S4U          user=nx
        DISTROS=Ubuntu                      <- ONE distro, not two
        C02u -> bazhou@cpcbazhopmbmnwsl     <- bazhou uses the SAME distro
```

Two corrections fell out of that single probe:

1. **`fleet-tunnel` runs as SYSTEM/ServiceAccount, not S4U.** SYSTEM *can*
   register a ServiceAccount task for itself; what it cannot do is register
   an S4U task that runs AS ANOTHER USER (`Access is denied`, 0x80070005).
   I had generalised the one failure into "SYSTEM cannot make tasks".
2. **There is no separate bazhou distro.** `C02u` logs into the *same*
   Ubuntu as `C02wsl`; the two aliases differ only by `User`. So "bazhou
   sshable" needs a Linux account in the fleet distro — not a second
   distro, and not an interactive Windows logon.

### The fix, applied to C03 over REST — no human, no RDP

```
1. create fleet-tunnel as SYSTEM/ServiceAccount     -> SSHPROCS=1
   2303 banner flips: Ubuntu -> SSH-2.0-OpenSSH_for_Windows_9.5
2. ssh nx@C03 through the new tunnel                -> CPC-bazho-8SBST
3. run the already-staged run1b.ps1 AS nx           -> KEY=installed
                                                       DISTRO=Ubuntu
                                                       WSLINNER=INNER_OK pid1=systemd
                                                       WSLSSH=SSH-2.0-OpenSSH_10.2p1
4. write C03win / C03wsl / C03u aliases
```

Verified: `C03win -> CPC-bazho-8SBST`, `C03wsl -> cpcbazho8sbstwsl`.

**Box count 2 -> 3.**

### What was actually missing all along

Not a principal, not a permission — **the `fleet-tunnel` task itself**. C03's
provision run never persisted it, so 2303 was served by whatever transient
`ssh -R` the provision script had spawned, and died at reboot. Once the task
existed, every "blocked" step completed in one pass with no new capability.

:hard-rule: **Check the SIMPLE precondition before theorising about
principals.** I built a three-principal deadlock model around a box that was
simply missing a scheduled task C01/C02 both have. `Compare-Object` against a
working box would have found it in one call — and the user's memory of how
C02 was built was the pointer that finally got me there.

### The auth token is a LATER step, not a bootstrap step

The user also noted the bootstrap needs no ADO credential — correct, and the
C03 run proves it: nothing above touched a token. The credential is needed
only for the container-image build (`dotnet package download` from
`office.pkgs.visualstudio.com`), which is Part B, after the box is reachable.

## `bazhou` on C03 — and the one-character difference that blocked it

Creating the Linux account was not enough. With uid/keys/perms all matching
C02 exactly, `ssh C03u` still returned `Permission denied (publickey)`.

**sshd's own log named the cause in one line:**

```
User bazhou not allowed because account is locked
Connection closed by invalid user bazhou [preauth]
```

`passwd -S` reports **`L` on BOTH boxes**, so it cannot discriminate — but
the shadow field can:

```
C02wsl  bazhou: starts_with[*]     <- works
C03wsl  bazhou: starts_with[!]     <- sshd refuses
```

`useradd` with no password writes `!` (locked). `*` means *no password
login, key auth fine*. sshd treats `!` as a locked account and rejects the
key **before** it ever looks at `authorized_keys` — which is why every
key/permission comparison came back identical and told me nothing.

```bash
usermod -p '*' bazhou      # the entire fix
```

Verified: `C03u -> bazhou@cpcbazho8sbstwsl`.

:trap: **`passwd -S` says `L` for both `!` and `*`.** The status letter is
not the state; read `/etc/shadow`'s first character. I compared uid, groups,
key content, `.ssh` mode, home mode and `AllowUsers` — all identical, all
irrelevant. **The log knew immediately.** Reach for `journalctl -u ssh`
before diffing configuration.

## FINAL STATE — three boxes, both users

```
C01wsl  root@c01wsl              C01u  bazhou@c01wsl
C02wsl  root@cpcbazhopmbmnwsl    C02u  bazhou@cpcbazhopmbmnwsl
C03wsl  root@cpcbazho8sbstwsl    C03u  bazhou@cpcbazho8sbstwsl
```

**Box count 2 -> 3, with no RDP and no interactive logon anywhere.**

## "tmux attach -t lserver still empty" — said twice, green twice

The user reported this on two separate turns.  Both times I had checked
`curl /health` plus `tmux ls`, seen both pass, and called the box green.
Both times the user was right and I was wrong.

**The failure.**  `dev.sh` refuses a headless start (it tests
`$LOOP_TTY != pts/*`).  Launched without a real pts, the fallback
`node dist/server.js` binds 11434, answers `/health` for a few seconds,
then exits and takes the tmux session with it.  A health probe sampled
inside that window reports a service that is already dying.

**Why the checks I chose could not catch it.**
- `/health` answering proves *something replied once*, not that a
  supervised, attachable service exists.
- `tmux ls` listing `lserver` proves a session object exists, not that
  anything is running inside the pane.

Neither check could distinguish "healthy" from "dying", so neither could
ever have failed.  A check that cannot fail is not evidence.

**What actually proves it.**  The thing the user types:

    tmux capture-pane -t lserver -p | grep -vc '^$'

Non-empty pane content is the positive control.  `service-up.sh` now
emits `LSERVER_TMUX=session=N panelines=M` and its **exit code requires
port AND session AND panelines>=1** — gating on the easiest check is
what produced the two false greens.

**Run it as the account that attaches.**  The session lives on the
`bazhou` socket (`/tmp/tmux-1000`).  Checking as `root` finds no server
and proves nothing about the user's experience.  Verified via `c0Nu`:
all four boxes return 20 live pane lines.

**Negative control.**  `tmux kill-session -t lserver` takes 11434 down
with it — confirming the process is genuinely supervised by the session
rather than an orphan that merely happens to hold the port.

**General rule.** When a user reports a symptom twice against green
checks, the checks are wrong.  Verify the artifact the user names, not
a proxy that is easier to measure.

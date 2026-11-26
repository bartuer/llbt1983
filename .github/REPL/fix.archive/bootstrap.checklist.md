# BOOTSTRAP (stage 1) — the readiness checklist

MEASURED 2026-09-18. Gate: `bin/box-ready.sh`. Plan: `05.bootstrap.mesh.org.txt`.
Execution plans: **11.bootstrap.provision** / **12.bootstrap.repair**.

**What stage 1 owns**: a box that a human can `ssh cNNwsl` into, as the
human, on the 10.30 subnet, and that comes back by itself. Nothing above
this line is measurable until every row here is green — that is why the
ladder gates.

## The gate as shipped

UPDATED 2026-09-18 by plan 12 Phase 1. Every rendered column is graded.

```
BOX  DISTRO  OWNER  NXWSL  SUDO  SUBNET  SSHD  VMWP  KEEP  RELAY
```
exit **0** all ready · **1** a gap or an unreachable box · **2** bad args.

Verdict predicate (`box-ready.sh`, `verdict_row()`), verbatim:

```bash
[ "$nxwsl"  = "none" ]              || return 1
[ "$sudo"   = "ok" ]                || return 1
[ "$sshd"   = "up" ]                || return 1
[ "$subnet" != "NAT" ]              || return 1
[ "$subnet" != "-" ]                || return 1
[ "$keep"   = "ok" ]                || return 1
[ "$relay"  = "up" ]                || return 1
[ "${vmwp:-0}" -ge 1 ] 2>/dev/null  || return 1
```

**What changed, and why each was a false green.** The old predicate graded
5 of 8 rendered cells:

- **`RELAY` was rendered and NOT graded** — `relay=down` still exited 0 —
  and its probe read the scheduled-task State, a proxy MEASURED WRONG.
  Now it grades the **banner**: `ssh -W 127.0.0.1:<port> <jump>` must
  answer `SSH-2.0-`. The task State is still collected as `relaytask=`
  for diagnosis, and a disagreement is printed. **Do not re-grade it.**
- **`keepalive` was measured and thrown away.** Now both halves —
  `is-active` is **not** `is-enabled` — as a four-way word.
- **`vmwp` did not exist.** Now graded, and it is what separates fault 1
  from fault 3 (below), which need opposite repairs.
- **`sshd=up?` → `WRONGHOST`.** A shrug became a name plus the hostname
  the alias actually reached.

**The grades are pure functions, so they are testable without a box**:
`bin/box-ready.sh --self-test` drives `grade_keepalive`, `grade_sshd` and
`verdict_row` with synthesized inputs — **29 checks, 0 failed** — proving
every cell can go RED. That suite was itself counter-tested with four
mutants of the file (keepalive ignoring `is-enabled`; RELAY ungraded;
VMWP ungraded; `up?` instead of `WRONGHOST`): all four exit 1, unmutated
control exits 0.

:trap: **A MUTATION TEST THAT DOES NOT ASSERT ITS EDIT APPLIED GRADES
NOTHING.** The first mutant here reported `0 failed` — its `sed` pattern
had never matched, so the "mutant" was a byte-identical copy. That reads
exactly like "the gate cannot catch this bug". Diff the mutant first.

## The facts, and what each needs to be REAL

**13 facts.**  The four columns are the four things the user must be able
to rely on, and a fact is only REAL when all four are filled:

- **SCRIPT** — a named provisioner produces it (R-REPEATABLE); hand-work is
  a gap, not a state.
- **QUERY** — answerable in ONE `fleet-ssh.sh` line, so a reviewer never
  reads a script to learn the state.
- **SURVIVES** — still true after a reboot, unattended.
- **REPAIR** — one idempotent command puts it back.

| # | fact | SCRIPT (provisions) | QUERY (one fleet_ssh line) | SURVIVES | REPAIR |
|---|------|---------------------|---------------------------|----------|--------|
| F1 | Windows OpenSSH capability + sshd :22 Automatic | `provision.ps1:100-118` | — (it *is* the transport) | yes | same |
| F2 | `nx` local admin + fleet pubkey in `administrators_authorized_keys` | `provision.ps1:119-157` | yes | yes | same |
| F3 | firewall 22 scoped to 10.30.0.0/16; 2200/2222 mesh; Hyper-V rules **with `-VMCreatorId`** | `provision.ps1:160-241` | yes | yes¹ | same (idempotent `Set-`) |
| F4 | **ONE** distro per box, owned by the HUMAN, none by `nx` | **NONE — human-only** | yes (`DISTRO/OWNER/NXWSL`) | yes | destroy-half only |
| F5 | `.wslconfig` `networkingMode=mirrored` + `vmIdleTimeout=-1` in the OWNER's profile | `provision.ps1:613-679` | yes | file yes | write yes / **apply no** |
| F6 | mirrored actually **YIELDS** a 10.30 addr INSIDE the distro | report-only | yes (`SUBNET`) | yes once applied | **NONE** |
| F7 | sshd in the distro on :2200 — installed · one drop-in owns the port · no squatter | `provision-wsl.sh:530-678` + `fleet-wsl-init.sh:22-124` | partly² | yes | two channels |
| F8 | the human is a **NOPASSWD** sudoer (`sudo -n true` → 0) | `provision-wsl.sh` | yes (`SUDO`) | yes | same |
| F9 | the VM is **STARTED** (`vmwp` ≥ 1), not merely configured | `fleet-wsl-boot` task | **not in the gate** | logon-trigger only³ | `wsl-task-run.ps1` |
| F10 | `wsl-keepalive.service` active **AND enabled** inside the distro | **BOTH channels**⁴ | measured, discarded | yes | either channel |
| F14 | apt manifest matches `bin/packages.bootstrap.txt` | `packages-apply.sh` | set-diff, not scalar | yes | `apply` |
| F15 | `fleet-tunnel` relay task Running | `provision.ps1` → `fleet-tunnel-task.ps1`⁵ | yes (`RELAY`, ungraded) | **yes** (boot trigger + PT1M) | re-run the call |
| F16 | mesh: peer→peer 2200 across the N×(N−1) matrix | `fleet-mesh-keys.sh` | **no** — needs `mesh-verify.sh` | yes | same |
| F17 | `/root/.ssh/nx.rsa` present at **0600** in the distro — the ONE key both container legs depend on | `fleet-mesh-keys.sh` (scp'd with the config) | yes (`stat -c %a`) | yes (distro fs) | re-run mesh-keys |

## The QUERY column, as runnable probes (plan 11 item 3.2)

The QUERY column above says *whether* a fact is queryable. It does not say
**how**, so every reader re-derived the probe. These are the measured
commands, copy-pasteable, 2026-09-18 — one row per box, no `(unreachable)`.

**They are TWO invocations, not one, because the facts live on two TIERS.**
A single sweep cannot reach both: `-t win` hoists each command into
`powershell.exe`, so a bash probe there answers from the wrong OS (the
documented `-t win` trap) and a PowerShell probe on the WSL tier is a
syntax error.

```bash
# WSL tier — F4, F6, F7, F8, F10
.github/skills/fleet_ssh/fleet-ssh.sh \
  f4_owner='ls /mnt/c/Users/ 2>/dev/null | grep -qi bazhou && echo human || echo CHECK' \
  f6_subnet='ip -4 addr show eth0 2>/dev/null | grep -oE "10\.30\.[0-9.]+" | head -1 || echo NO10.30' \
  f7_sshd='ss -lnt 2>/dev/null | grep -c ":2200 "' \
  f8_sudo='su - bazhou -c "sudo -n true" 2>/dev/null && echo NOPASSWD || echo NO' \
  f10_keep='printf "%s/%s" "$(systemctl is-active wsl-keepalive)" "$(systemctl is-enabled wsl-keepalive)"'

# WINDOWS tier — F2, F5, F9, F15  (PowerShell, never bash)
.github/skills/fleet_ssh/fleet-ssh.sh -t win \
  f2_nx='if ((Get-LocalGroupMember Administrators | Where-Object {$_.Name -like "*nx"}).Count -ge 1) {"admin"} else {"NO"}' \
  f2_key='@(Select-String -Path "$env:ProgramData\ssh\administrators_authorized_keys" -Pattern "ssh-" -EA SilentlyContinue).Count' \
  f1_sshd='(Get-Service sshd).Status' \
  f5_wslcfg='if (Select-String -Path "$env:USERPROFILE\.wslconfig" -Pattern "networkingMode=mirrored" -Quiet) {"mirrored"} else {"NO"}' \
  f9_vmwp='@(Get-Process vmwp -EA SilentlyContinue).Count' \
  f15_relay='(Get-ScheduledTask fleet-tunnel -EA SilentlyContinue).State'
```

`f10_keep` prints `active/enabled` as ONE cell on purpose: `is-active` is
not `is-enabled`, and a guard that is active but not enabled is armed until
the next reboot and silently absent after it.

:trap: **`f15_relay` IS THE WEAK PROBE — do not grade on it.** MEASURED:
c04 reads `State=Ready` while its relay is **healthy**. `Ready` means the
last launched instance exited; the tunnel an earlier instance established
is still forwarding. The authoritative probe is the BANNER, through `sv`:

```bash
ssh -W 127.0.0.1:2304 sv </dev/null | head -c 40
#   -> SSH-2.0-OpenSSH_for_Windows_9.5
```

`bin/box-ready.sh`'s RELAY cell already grades it this way (plan 12).

:trap: **and the obvious LOCAL check is wrong.** `Test-NetConnection
127.0.0.1 -Port 2304` on the box returns **False** — the listener is on
`sv`, not on the box. Probing locally calls a healthy relay dead on 5/5.

**Four facts deliberately have no one-line probe**, and inventing weak ones
would be worse than saying so:

| fact | why not a cell |
|---|---|
| F1 | it **is** the transport — if a row printed, sshd answered. A column would be true by construction. |
| F3 | firewall rules are a SET; `Get-NetFirewallRule` needs a set-diff. |
| F14 | apt manifest is a set-diff; `bin/packages-apply.sh check` owns it and returns a per-package verdict. |
| F16 | N×(N−1) ORDERED PAIRS. A star sweep from the driver cannot measure a mesh — `bin/mesh-verify.sh` exists for exactly this. |

:trap: **F17 IS NOT F16.** F16 grades distro→distro on 2200 (the peer
mesh). F17 is the LOCAL key file, and it is the precondition for two
different hops F16 never touches: `ssh devcontainer` (distro→its own
container, :2222) and `ssh host` (container→its own distro, 172.17.0.1
:2200). MEASURED 2026-09-19: 0600 on 5/5, and every distro's
`authorized_keys` carries the matching pubkey — so a green F17 is what
makes both container legs *possible*. It does not make them WORK: that
needs the aliases, which are plan 07 item 7.1c and plan 15 Phase 4.

¹ `DefaultInboundAction` can revert to Block on boot — a *different* repair.
² a port check cannot see drop-in ordering; needs a **listing** of
`sshd_config.d/`. RULE-4 passed the entire time c01 served **2201**.
³ reboot + owner signed out = no VM; `wsl-task-run.ps1` returns `267011`.
⁴ CLOSED 2026-09-18 (plan 11 item 1.2). `provision-wsl.sh` now installs the
unit too, and the two channels write a **byte-identical** unit body
(`md5 feebba65009fdc00b30c862cc6a6b611`, diffed in-repo and matched against
all five live boxes). Divergence in the DANGEROUS step (bare `pkill` by
task vs ancestry-sparing kill over ssh) is deliberate and stays; divergence
in WHICH FACTS GET SET was the bug. Both emit `KEEPALIVE_ACTIVE` and
`KEEPALIVE_ENABLED` **separately** — `is-active` is not `is-enabled`, and a
unit active-but-not-enabled is armed until the next reboot and silently
absent after. Mutation-tested on c05: `disable --now` → `inactive/disabled`,
re-run → `active/enabled`.
⁵ CLOSED 2026-09-18 (plan 11 item 1.1). `provision.ps1` §5b now CALLS
`fleet-tunnel-task.ps1` (delivered to `C:\Users\Public`, same shape as
`provision-wsl.sh`) instead of a bare `Start-Process`, which survived
neither a reboot nor an `ssh -N` exit. Two flags are load-bearing at that
call site and **must not be dropped**:
`-NoLPort` — the script's stock `-R 11434` is helix's L-server port and sv
has exactly ONE global listener for it. MEASURED with the positive control
R-MEASURE requires: `-R 29999` (free) → rc=0 client ALIVE; `-R 11434` →
rc=255 `remote port forwarding failed`; `-R 2305` → rc=255. Because
`ExitOnForwardFailure` is per-CLIENT, that one refusal would exit the whole
ssh and take the box's healthy 23NN forward with it — strictly worse than
the `Start-Process` it replaces.
`-WinSshPort 22` — the script's 2200 default is helix's *Windows* sshd; on
a Dev Box 2200 is the DISTRO (R-ALIAS), so 2200 would publish the distro as
`cNNwin`, where `nx` does not exist.
`-IfAbsent` makes it idempotent: VERIFIED no-op on 5/5, every tunnel PID
unchanged (c01 `4452` was 8 days old and untouched). Its compare normalises
`localhost:` → `127.0.0.1:` — a unit test caught that an exact string match
called all five live tasks "wrong" and would have unregistered five healthy
tunnels to rewrite a spelling that resolves to the same address.

## Red cell → repair — ONE command per cell, no "investigate"

Plan 12 item 2.1. **Every value `box-ready.sh` can render appears here**,
including the green ones, so a reader never has to decide whether a cell
they have not seen before is a problem. Enumerated from the source, not
from memory: `grep -oE "printf '(ok|…)'" bin/box-ready.sh`.

The rule this table keeps: **a red cell names one idempotent command.**
"Investigate" is not a repair — it is the absence of one, and it is what
sends the next reader back through the whole ladder by hand.

| column | value | verdict | what it means | repair (idempotent) |
|--------|-------|---------|---------------|---------------------|
| `BOX` | `cNN` | label | the row's subject — a name, not a measured fact | — |
| `BOX` | `(unreachable)` | **RED** | the Windows probe returned nothing, so **no cell on this row was measured** — box off, or the relay is down | `ssh -W 127.0.0.1:<port> sv` to split box-vs-relay; then `python3 bin/fleet.py tunnel --boxes <b> --fix` |
| `DISTRO` | `Ubuntu` | green | the one distro | — |
| `DISTRO` | `NONE` | **RED** | no distro in any user hive | **human-only**, structurally: `bin/provision-human.ps1` at the owner's logon (see Structural limits) |
| `OWNER` | `bazhou` | green | the human owns it (RULE 1) | — |
| `NXWSL` | `none` | green | no nx-owned distro | — |
| `NXWSL` | `PRESENT` | **RED** | an nx-owned distro exists — RULE 1 violation; it binds 2200 *inside itself* and never reaches the host | destroy it: stop `WslService`, delete the `Lxss` key, delete `BasePath`, `[gc]::Collect()` before `reg unload` |
| `NXWSL` | `EXTRA:N` | **RED** | N>1 distros; "one per box" is the rule | same destroy-half as `PRESENT`, against the EXTRA distro only — enumerate first with `bin/box-ready.sh <b>` (its `Lxss` sweep reads every user hive, including signed-out ones) |
| `SUDO` | `ok` | green | `sudo -n true` → 0 for the human | — |
| `SUDO` | `FAIL` | **RED** | the human is not a NOPASSWD sudoer; their shadow field is `*`, so no password can ever work | `bin/fleet-wsl-init.sh` via `bin/wsl-task-run.ps1` (writes the rule, `visudo -c`-validated) |
| `SUDO` | `nossh` | **RED** | the distro-tier ssh did not answer — read `SSHD` on the same row, not this cell | *(repair the `SSHD` fault first)* |
| `SUBNET` | `10.30.x.x` | green | mirrored **yields** a subnet address (the only evidence that counts) | — |
| `SUBNET` | `NAT` | **RED** | `.wslconfig` may say mirrored; the distro still holds `172.31.x` | `.wslconfig` must be in the **owner's** profile, then the **owner** restarts the VM — writing is not applying |
| `SUBNET` | `-` / `nossh` | **RED** | not measured: no distro, or no ssh | *(repair `DISTRO`/`SSHD` first)* |
| `SSHD` | `up` | green | we connected **and** the distro sees its own 2200 listener | — |
| `SSHD` | `DOWN` | **RED** | the distro-tier ssh failed — **four faults wear this one face**, see the ladder below | read `VMWP` on the same row: it names which |
| `SSHD` | `WRONGHOST` | **RED** | we connected, but the host we landed on reports **0** listeners on 2200 — the alias reached something else | check the `ProxyCommand` hop; regenerate with `python3 bin/fleet.py sshconfig` (never hand-edit a stale config) |
| `VMWP` | `1`+ | green | the VM is running | — |
| `VMWP` | `0` | **RED** | fault 1 — the VM is not running (a keepalive **cannot** start a stopped VM; it lives on the filesystem that is not running) | `bin/wsl-task-run.ps1` (`schtasks /Create /XML`, `InteractiveToken`) |
| `KEEP` | `ok` | green | `is-active` **and** `is-enabled` | — |
| `KEEP` | `NOTENA` | **RED** | active but NOT enabled — up now, **dark after the next restart**. This is the false-green the column was added for | `systemctl enable wsl-keepalive` |
| `KEEP` | `DEAD` | **RED** | enabled but not active | `systemctl start wsl-keepalive` |
| `KEEP` | `NONE` | **RED** | the unit is absent — **a distro wipe deletes it with the filesystem** | `bin/fleet-wsl-init.sh` via `bin/wsl-task-run.ps1` |
| `RELAY` | `up` | green | the relay port answered `SSH-2.0-` | — |
| `RELAY` | `DOWN` | **RED** | no banner on the relay port | `bin/fleet-tunnel-task.ps1` (its zero-callers gap is **plan 11 item 1.1**); audit with `python3 bin/fleet.py tunnel --boxes <b> --fix` |
| `RELAY` | `ODD` | **RED** | something answered and it was **not** an ssh daemon — the middlebox signature this network is known for (`Test-NetConnection` completes handshakes for hosts that do not exist) | re-probe with a real `ssh`; treat any port-scan reading as void |
| `RELAY` | `direct` / `noport` | n/a | the alias has no relay hop (a direct/mesh route) — there is no relay to grade | — |

:trap: **`RELAY=up` + task State `notRunning` is NOT a red row.** The
banner is the fact. MEASURED 2026-09-18 on c04 — State `Ready`, port 2304
answering `SSH-2.0-OpenSSH_for_Windows_9.5`. The gate prints the
disagreement and keeps the row green, because the tunnel *is* serving.
Grading the State is what produced a `down` on a working box.

## Idempotence — MEASURED, and by identity, not by exit code

Plan 12 item 2.3, measured 2026-09-18 on c05 (healthy, nothing induced).

**A repair that exits 0 twice is not proven idempotent.** `systemctl start`
on a running unit and `systemctl restart` both exit 0, and one of them is
an outage. The honest test is whether the object is the SAME object
afterwards — so these compare `InvocationID` and `MainPID`, not `$?`:

| repair | run 1 | run 2 | verdict |
|--------|-------|-------|---------|
| `systemctl enable wsl-keepalive` | rc=0 | rc=0 | `UnitFileState=enabled` unchanged |
| `systemctl start wsl-keepalive` | rc=0 | rc=0 | **InvocationID `ffbda044…` and MainPID `497` IDENTICAL across both runs** — the unit was never restarted, and `ActiveEnterTimestamp` stayed 2026-09-16 16:28:39 |
| `bin/packages-apply.sh check` | `PKG_OK all=12` | `PKG_OK all=12` | read-only; no drift |
| `bin/box-ready.sh c05` | exit 0 | exit 0 | byte-identical output — **a read-only gate must not perturb what it measures** |
| `bin/box-ready.sh --ladder c05` | exit 0 | exit 0 | read-only by construction: it names faults, never repairs |
| `fleet.py tunnel --boxes c05` (audit) | same row | same row | relay still answered `SSH-2.0-` after — the audit did not drop a live tunnel |

:trap: **`fleet-tunnel-task.ps1` is only idempotent with `-IfAbsent`.**
Re-registering is DESTRUCTIVE by design — the `Unregister` kills the live
ssh client and the relay port drops until the next PT1M tick. Across a
fleet that is an outage per box *for a task that was already correct*.
`-IfAbsent` makes it a no-op when a correct task exists and still repairs a
wrong or missing one. **Never fan it out without that flag.**

## The three NEW columns as STANDALONE probes — copy-pasteable

Plan 12 item 2.4. The gate answers in one line
(`bin/box-ready.sh c01 c02 c03 c04 c05`, one row per box, exit code
matching the rows). Each new column also answers on its own, so a reviewer
can query one fact without reading the script.

**Every probe below carries its own TIER ASSERTION**, because
:hard-rule: **a uniform column across N boxes is evidence about the PROBE
at least as often as about the fleet.** This is how `-t win` once answered
from Linux on 4/4, and it is how `fleet.py tunnel` currently reports
5/5 `NO TASK` on a fleet where all five have the task
(`fix.archive/fleet-tunnel-audit-asks-the-container.md`).

```bash
# VMWP -- WINDOWS tier.  Asserts $env:OS, so a wrong-tier answer is visible.
printf '%s\n' c01 c02 c03 c04 c05 | parallel --tag -j5 \
  'echo "$env:OS + \" VMWP=\" + (@(Get-Process vmwp -EA SilentlyContinue).Count)" \
   | ssh -o BatchMode=yes {}win "powershell.exe -NoProfile -NonInteractive -Command -"'
# MEASURED 2026-09-18 -> Windows_NT VMWP=1 on 5/5

# KEEPALIVE -- DISTRO tier.  BOTH halves; is-active is NOT is-enabled.
# The tier tag would show `+CONTAINER` if this ever landed in the container.
printf '%s\n' c01 c02 c03 c04 c05 | parallel --tag -j5 \
  'ssh -o BatchMode=yes {}wsl "printf \"tier=%s KEEP=%s/%s\n\" \
     \"\$(grep ^ID= /etc/os-release | cut -d= -f2)\$([ -e /.dockerenv ] && echo +CONTAINER)\" \
     \"\$(systemctl is-active wsl-keepalive)\" \"\$(systemctl is-enabled wsl-keepalive)\""'
# MEASURED 2026-09-18 -> tier=ubuntu KEEP=active/enabled on 5/5

# RELAY -- from THIS side, through sv.  Grade the BANNER, never the task State.
for b in c01 c02 c03 c04 c05; do
  p=$(ssh -G ${b}win | sed -n 's/^port //p'); printf '%-5s %-5s ' "$b" "$p"
  ssh -o BatchMode=yes -W 127.0.0.1:$p sv </dev/null 2>/dev/null | head -c 31; echo
done
# MEASURED 2026-09-18 -> SSH-2.0-OpenSSH_for_Windows_9.5 on 5/5
# CONTROLS: :9999 and :2399 -> empty, rc=255.  The probe CAN say DOWN.
```

:trap: **STAGE THE POWERSHELL ON STDIN, DO NOT INLINE IT WITH ESCAPED
QUOTES.** Caught live while writing this section: the inline form
`ssh {}win "powershell.exe ... -Command \"...\\\"...\\\"...\""` returned
**empty on c01 and c02 and correct on c03/c04/c05** — a 3/5 split that
reads exactly like two broken boxes. Both boxes answered `VMWP=1`
immediately when the same payload was piped to `-Command -`. The ssh exits
**0** either way, so there is no error to notice; a missing row is not a
failing row, and here it was not even a fleet fact. `box-ready.sh`'s own
header states this rule — the probe is staged as a file, never inlined.

## The four faults that all present as `SSHD=DOWN`

`ssh cNNwsl` failing is **four** faults, not one, and the gate collapses
them into one cell. Walk them in order; each has its own repair:

| # | fault | probe | fix |
|---|-------|-------|-----|
| 1 | VM not running | `(Get-Process vmwp).Count` = 0 | `wsl-task-run.ps1` |
| 2 | sshd down inside | task probe → `active=` | `fleet-wsl-init.sh` |
| 3 | **port not projected** | `vmwp=1` **but** host `:2200` has no listener | mirrored projects only for the INTERACTIVE user's VM |
| 4 | no key / sudo | ssh answers, `Permission denied` | `fleet-wsl-init.sh` |

:hard-rule: **NEVER conclude "the VM stopped" from a failed ssh.** That is
fault 3 wearing fault 1's costume — one command separates them and they
need opposite repairs.

### The ladder is RUNNABLE, not prose (plan 12 item 2.2)

```bash
bin/box-ready.sh --ladder c05          # READ-ONLY: names the fault, repairs nothing
```

```
c05   vmwp=1   in=yes  listen=2   sudo=ok    :: none ALL_FOUR_CLEAR
```

It walks the rungs in dependency order and **stops at the first that
fails**, because the faults are nested, not parallel: with the VM stopped,
"is sshd up inside" has no answer, and answering it anyway is precisely
how fault 1 gets recorded as fault 2. Exit 0 = all four clear, 1 = a named
fault. The gate's own rows call the same `fault_ladder()`, so the table
and the verb cannot drift apart and disagree about a box.

**It does not repair.** The four faults need opposite actions, so a verb
that guessed and acted would be the failure this ladder exists to prevent.
Naming the fault is the product; the repairs are in the table above.

**Rung 2 refuses to guess.** `vmwp>=1` with no distro ssh is fault 2 *or*
fault 3, and nothing outside the box can split them — deciding needs the
in-VM listener count, which needs the access that just failed. The ladder
says `fault2or3` and names the probe that decides (a Windows-tier
`wsl-task-run.ps1` → `ss -lnt`: a listener inside means fault 3, none
means fault 2). A confident wrong answer here is what costs sessions.

**Verified without breaking a box** (the fleet is shared):

- `bin/box-ready.sh --self-test` drives `fault_ladder` through all four
  rungs plus precedence — an upper rung must MASK every lower one — and
  asserts the exit code tracks the verdict. **40 checks, 0 failed.**
- The wiring, not just the predicate, was walked end-to-end on a HEALTHY
  c05 with `BOX_READY_FORCE_VMWP=0` — a dry-run hook that forces one input
  and leaves every other rung real:

  ```
  BOX_READY_FORCE_VMWP=0 bin/box-ready.sh --ladder c05
  c05  vmwp=0  in=yes  listen=2  sudo=ok  :: fault1 VM_NOT_RUNNING :: bin/wsl-task-run.ps1   (exit 1)
  bin/box-ready.sh --ladder c05
  c05  vmwp=1  in=yes  listen=2  sudo=ok  :: none ALL_FOUR_CLEAR                             (exit 0)
  ```

  Note fault 1 correctly MASKED the live `in=yes listen=2 sudo=ok` rungs.
  The hook can only make a verdict WORSE, so it cannot manufacture a green,
  and the fleet table never reads it.

:blocker: **The real fault-injection arm is NOT done.** The plan's
`:test_tool:` says *break ONE fault deliberately on c05 (stop the VM)*.
c05 is shared with another running agent, so stopping its VM was FENCED
and not performed. What is proven is that the ladder NAMES fault 1 when
its input says so, end-to-end, through the real verb. What is NOT proven
is that a genuinely stopped VM produces `vmwp=0` from the live probe.
That arm needs serializing with whoever holds c05.

## Structural limits — not defects, do not "fix" them

- **Distro CREATION is human-only.** Three mechanisms measured closed: ssh
  as the human (`Invalid user`), writing their profile (files land, hive
  never loads), S4U scheduled task (`Access is denied` — the principal
  *forms*, which makes it look workable until you register). So
  "bootstrap from scratch" can never be fully unattended.
- **APPLYING mirrored needs `wsl --shutdown` BY THE OWNER.** Per-user;
  proven by uptime climbing 60242 → 60281 s across a shutdown as `nx`.
  `provision.ps1` honestly reports `CONFIGURED`, never `APPLIED`.
- **The mesh is irreducibly N×(N−1).** Every attempt to shrink it to one
  line produced a weaker test that passed.

## The gaps this checklist exists to close

1. ~~**`fleet-tunnel-task.ps1` has zero callers**~~ **CLOSED 2026-09-18**
   (plan 11 item 1.1) — `provision.ps1` §5b calls it; see footnote ⁵.
   **STILL OPEN, and it belongs to plan 12:** `RELAY` is ungraded, and its
   probe reads the task State rather than the port, so `down` has been
   measurably WRONG while the tunnel answered `SSH-2.0-`. RE-MEASURED
   2026-09-18 and the trap is live: **c04's task reads `Ready` while its
   tunnel is healthy** on three independent facts — `ssh.exe` alive on the
   box, `sv:2304` returns `SSH-2.0-OpenSSH_for_Wi`, and a real `ssh c04win`
   round-trip returns its hostname. `Ready` means the last *launched
   instance* exited, not that the tunnel died; with a PT1M trigger, which
   state you see is mostly where in the cycle you looked. **Grade the PORT,
   never the State** (`LastTaskResult=255` on c04 is `ExitOnForwardFailure`
   refusing a DUPLICATE — evidence the tunnel is UP).
2. **`keepalive` is collected and dropped** — a box that goes dark at the
   next idle reads fully green. (`box-ready.sh:109` measures it and never
   renders it; plan 12 owns that file.)
3. **`vmwp` is invisible** — the single most expensive stage-1 fault
   (1/5 → 5/5) presents as `SSHD=DOWN`.
4. ~~**keepalive is missing from the ssh channel**~~ **CLOSED 2026-09-18**
   (plan 11 item 1.2) — both channels now install a byte-identical unit;
   see footnote ⁴.
5. **No no-human path back into a rebooted box** whose owner never logs
   in (`fleet-wsl-boot` is a `<LogonTrigger>`).
   **RECORDED LIMIT — see the section below. Do not re-measure this.**

## THE RECORDED LIMIT: a rebooted box needs a human, and that is STRUCTURAL

**MEASURED 2026-09-18 (plan 11 item 1.3). This is a DELIVERABLE, not a
gap — it exists so the next session does not re-run the measurement or,
worse, go hunting a fourth mechanism. R-IDENTITY forbids that hunt
explicitly, and this repo has already lost a full session to it.**

The probe, run on 5/5 boxes (`quser` + the task's own principal):

```
c01..c05   quser: bazhou  STATE=Disc   <- DISCONNECTED, not signed out
           fleet-wsl-boot=Running  LOGON=Interactive  USER=bazhou
           TRIGGER=MSFT_TaskLogonTrigger   RC=267009   VMWP=1
```

**`267009` is `SCHED_S_TASK_RUNNING`, and it is the task working as
designed** — its action is `sleep infinity`, so it sits `Running`
forever. That is the *healthy* reading, and it is a DIFFERENT code from
the failure this limit is about:

| code | meaning | when |
|---|---|---|
| `267009` | `SCHED_S_TASK_RUNNING` | today — a disconnected session still EXISTS, so the logon trigger fired and the VM is up (`VMWP=1` on 5/5) |
| **`267011`** | **`SCHED_S_TASK_HAS_NOT_RUN`** | **after a reboot with the owner signed OUT — the task never ran at all** |

**Why the fleet looks fine today and is not.** `STATE=Disc` is a
*disconnected* session, not an absent one: the logon already happened
(c01 logged on 9/14, and the box last booted 9/10 — the session outlived
nothing, it simply persists). A **reboot destroys it**, and
`<LogonTrigger>` has nothing to fire on until a human signs in again.

**The three mechanisms are CLOSED, each measured, none re-openable:**

| mechanism | result | why it is structural |
|---|---|---|
| scheduled task via S4U | `Access is denied` at `Register-ScheduledTask` | Windows cannot mint an S4U token for an **Entra-only** account; the principal *forms*, which makes it look workable until you register |
| ssh as the human | `Invalid user` (server log; the client misleadingly says `publickey`) | same S4U call refused from the other direction — `Win32-OpenSSH#1787`, open, no fix |
| write the human's profile | files land, hive never loads | WSL registers in `HKCU\...\Lxss`, which loads only at **interactive logon** |

**What a human must do** — one command, once, after a reboot:

```
sign in to the box interactively (RDP/console) as FAREAST\bazhou
```

That logon fires `fleet-wsl-boot`, which starts the VM; everything else
(`wsl-keepalive`, sshd on 2200, the relay task) is already automatic and
survives on its own. `bin/wsl-task-run.ps1` is the no-RDP restart path
for a VM that stopped **while a session still exists** — it returns
`267011` when there is no session, which is this same limit.

:hard-rule: **`InteractiveToken` NEEDS A LIVE SESSION. A DISCONNECTED
ONE COUNTS; A REBOOTED-AND-SIGNED-OUT ONE DOES NOT.** Reading `VMWP=1`
today and concluding "reboot survival works" is the trap — it measures a
session that a reboot has not yet destroyed.

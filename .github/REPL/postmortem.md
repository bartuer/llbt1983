# cluster Postmortem — a fleet that improves itself, once the meter is chosen

## 0. The one-paragraph version

Two eras, one lesson. **Era 1 (to 09-27): the fleet.** Five, then thirty
Windows Dev Boxes, each running one WSL2 distro over ssh. Almost every
hard problem looked like networking and turned out to be **ownership**:
*which account owns the VM, and is that account logged on?* What remains
works: one human-owned distro per box, sshd on a fixed port, `nx` demoted
to three jobs, and a no-daemon room (flock'd JSONL + tmux send-keys) that
lets agents split and finish plans with no human posts. **Era 2 (10-23 to
10-30, waves 3–6): the hill climb.** That machine then climbed RBCB from
95 to 129/161 and beat cloud 6.1 overall and on ojs and plan (137 Z x3),
missing assert by 0.33 case. **It climbs well as soon as the bench and the
grader are well chosen** — one bench with a same-case reference, one
pinned grader, a measured noise band. Waves 3–4 were spent before that:
8 bench names, 6 graders, a grader-learning repo, and most w3 "steps"
inside the noise. The dominant lesson of both eras is the same: **a
confident wrong answer costs more than an error** — a rule without a
check (§2), a probe that agrees with itself (§2), a grader edited during
a climb (§10). Fix the meter first.

## 1. Architecture as it now stands

### 1.1 Three layers per box, three fixed ports

```
    cNNwin   :22     Windows       — sshd, scheduled tasks, the relay
    cNNwsl   :2200   the WSL distro — the work happens here
    cNN      :2222   the container  — Azure Linux 3.0
```

The bare name is the **container**, not the distro — the single most
repeated bug in the repo's history. `cNNu` is the same distro as
`cNNwsl`, logged in as the human rather than root.

**Ports are fixed and never invented.** Two invented ports (2223 for a
second distro, 2224 for a container displaced from 2222) each outlived
the collision that justified them, leaving numbers nobody could explain.
When a bind fails, delete the squatter; do not renumber.

### 1.2 Two identity namespaces, and nothing bridges them

|                          | resolves                    | holds an Entra identity  |
|--------------------------|-----------------------------|--------------------------|
| `nx` (local SAM)         | sshd, WSL, scheduled tasks  | **never — structurally** |
| `FAREAST\bazhou` (Entra) | desktop, Office, ADO, Graph | yes                      |

The boxes are **Entra-joined, not AD-joined**. Windows OpenSSH
authenticates by minting an S4U token, and Windows cannot mint one for an
Entra-only account ([`Win32-OpenSSH#1787`], open). So `nx` is the only
account that can ssh in, and `nx` is the only account that can never
authenticate to Microsoft. **That single sentence generates most of this
repo's history.**

### 1.3 `nx` does exactly three things

Windows sshd · scheduled tasks · the `sv` relay tunnel. Everything else
it accumulated — owning distros, proxying tokens, anchoring VMs — was
deleted 2026-09-16 (880 lines). [`6992ed5`, `ff96845`]

### 1.4 Two transports, and the mesh is not yet one

The `sv` relay (cross-region) works everywhere. The 10.30/17 mesh is
**25× faster and now works** — measured back-to-back from this container
on 2026-09-16: relay `c03wsl` 7.820 s vs direct `10.30.5.71:2200`
0.308 s.

**This corrects an earlier entry in this same document.** The mesh was
recorded as blocked by an NSG that "does not route between the /24s".
Re-measuring after the distros were rebuilt, c02 reaches all three
10.30.5.x boxes on 2200. Nobody touched an NSG. The original reading was
taken while those boxes **had no listener on 2200 at all** — the distros
had just been wiped — so a closed port was read as a closed network.

**A refused connection cannot distinguish "the network blocks this" from
"nothing is listening".** Prove the destination is serving before blaming
the route. The generator still defaults to the relay (mesh behind
`FLEET_MESH=1`) until c01 is bootstrapped and the last False is explained
— **an ssh Host with a dead route does not fail fast, it hangs.**

## 2. ⭐ The dominant lesson — a rule without a check is a suggestion

Measured 2026-09-16: **9 hard rules, 1 runnable gate.** The rules are
*cited* in 9 scripts, and citation read as coverage for months.

The census is in [`fix.archive/rule-violations-census.md`]:

- **59 of 548 commits (10.8%)** are correction-class.
- **61 of 193 user messages in one session (31.6%)** were corrections —
  3× the commit rate, because a correction made in conversation only
  becomes a commit if the error already reached a file.
- **R-WSLOWNER 15 · R-MEASURE 15 · R-ALIAS 8** — three rules carry 83%
  of classified violations.

Those three share one failure mode: **none of them error.** A violation
returns a confident, plausible, wrong answer. A fleet checkpoint was
"4/4 green on a 4/4 broken fleet" [`c96a884`]; the Windows tier answered
`uname -s` → `Linux` on 4/4 boxes and hid a real drift for a session
[`ddfd9c5`]; an `nx`-owned distro binds `0.0.0.0:2200` *inside itself*,
answers its own loopback, and leaves the host dark while every layer
measures healthy.

**Uniformity across a fleet is evidence about the PROBE at least as often
as about the fleet.** Four boxes agreeing is the signature of one broken
probe, four times.

The corrective is not more prose: `bin/rules-audit.sh` (codebase) and
`bin/box-ready.sh` (boxes), both mutation-tested so they discriminate
rather than merely pass.

## 3. Critical findings worth remembering

### 3.1 ⭐ WSL is per-user all the way down — except where it is not

Registration lives in `HKCU\…\Lxss`, so a distro installed by `nx` is
invisible to the human and vice versa: `wsl -l -q` as `nx` reports *no
installed distributions* on a box running two VMs. `wsl --shutdown` is
per-user too — proved by uptime climbing 60242 → 60281 s across a
shutdown issued as `nx`. `.wslconfig` is per-user and must sit in the
**owner's** profile; ours sat in `C:\Users\nx` while every distro was
the human's, so the setting applied to an account with no VM and the real
VM silently fell back to NAT. [`b18ad30`]

**The exception is the reusable half.** Per-user isolation binds the
`wsl` *CLI*, not the registry. `nx` is a local admin, so it can
`reg load` any user's `NTUSER.DAT`, delete their `Lxss` keys and remove
the VHD — no logon, no RDP. Measured: every distro on c02–c05 wiped
remotely, including one previously declared permanently unreachable.
**CREATE is closed; DESTROY and INSPECT are open** — conflating them cost
a full session of "that box needs a human at the console".

### 3.2 ⭐ Mirrored networking projects ports only for the interactive user's VM

The most expensive finding here. c03 and c04 had byte-identical HNS
objects (`WSL (Hyper-V firewall)`, type=ICS, id=790E58B4); what differed
was whose VM was running:

```
c04  nx_distros=(none)  vmwp=1  host listeners :2200 = ::1,127.0.0.1
c03  nx_distros=Ubuntu  vmwp=0  host listeners :2200 = (none)
```

An `nx` distro on the box is enough to stop projecting the *human's*
ports. This is why the second distro had to go, not merely be ignored.

### 3.3 Configured ≠ applied ≠ has-subnet-access

Three distinct states routinely read as one. `.wslconfig` is re-read only
on VM restart, and that restart must be issued **by the owner** — so a
provisioner can report `CONFIGURED`, never `APPLIED`. And mirrored does
not imply reachability: c01's `.wslconfig` says `networkingMode=mirrored`
while its distro holds `172.31.205.48/20`, a NAT address, with the host
on `10.30.2.154`. **The only evidence is `ip -4 addr | grep 10.30` inside
the distro.** Reading the config file proves nothing.

### 3.4 Never probe the mesh from inside a distro

A distro on NAT reaches its own host through the gateway, so
`/dev/tcp/10.30.x.x/22` returns OPEN for the box you are sitting on and
times out for every peer — which reads exactly like "some boxes are up".
Probe from the Windows layer with `Test-NetConnection`.

### 3.5 Under mirrored, a portproxy is a conflict, not a helper

sshd fails `Bind to port 2200: Address already in use`. A whole
troubleshooting script (`fix-win-portproxy.ps1`) existed to *add* the
thing that was breaking the bind. Deleted.

### 3.6 sudo for the human is a rule, not a detail

`bazhou`'s shadow field is `*` — **no password exists**, so nothing typed
at a prompt can ever succeed and `sudo su` fails regardless. (`*` is
deliberate: locking with `!` breaks publickey auth too.) Group membership
is insufficient — c05's `bazhou` was in group 27 and still prompted. Only
a `NOPASSWD` rule works, it must be written while `wsl -u root` is
available, and it must be `visudo -c`-validated first: a malformed
sudoers file locks everyone out of root on that box.

### 3.7 ControlMaster gives false positives

ssh reuses a live master without dialing `ProxyJump`, so a relay-opened
socket makes a direct alias appear to work. Always `rm ~/.ssh/cm-*` and
pass `-o ControlMaster=no` when testing a route. This fooled the session
repeatedly. It is also why two aliases for one host are forbidden —
ControlMaster keys on `%n`, so one box can hold two mux sockets and
answer inconsistently.

### 3.8 `tar -T` expands bare directory entries recursively

One line in a manifest (`root/local`, a directory) shipped an entire
build tree: the 26.04 Emacs bundle was 381 MiB instead of 198 MiB, half
of it the source it was built from. The same file listed both a directory
and its children, so 22,384 unique paths became 95,610 tar entries, some
files 17×. [`dot-emacs 2c70ea8`, `dot-emacs 8c1863a` — **another repo**;
a bare sha here resolves to nothing, which is the stale-citation trap in
miniature]

### 3.9 ADO's LFS cap is 128 MiB, not the documented 100 MB

Measured by binary search against the real endpoint: 134,217,728 B passes,
+1 byte → HTTP 413. A `500` from the batch PUT means "past the size gate";
`413` is the size rejection. Bundles ship as 120 MiB split parts
reassembled with `cat`. [`d342364`]

### 3.10 The lifetime of a distro belongs to the distro

The retired model kept VMs alive with a Windows scheduled task
(`wsl-fleet-anchor`) that **nobody could restart**: S4U is refused for an
Entra principal and an `Interactive` task needs a live session. A systemd
`wsl-keepalive` unit *inside* the distro survives logoff and reboot and
can be restarted by anyone who can reach the box. [`d8441d6`, `87f9751`]

## 4. The false assumption that cost the most

**"There is no account under which GCM/DPAPI works from inside WSL."**

That conclusion was written down, filed in `fix.archive`, and used to
justify an entire token-bridge layer that ssh'd to another box to borrow
its credential. It was wrong. The measurement had only ever been taken in
an `nx`-owned VM, and the missing variable was not the account name but
**whether the VM's owner has an interactive logon**. In a `bazhou`-owned
distro the mint is non-interactive, no prompt, no click:
`username=bazhou@microsoft.com`, a 2396-char Entra token, first try.
[`fix.archive/gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md`, which supersedes
its own earlier version]

Two proxy layers existed solely because of that false limitation, and
both were net-negative — extra hops, hidden failures, errors that accused
the wrong layer. Both are now deleted.

**The transferable form:** an impossibility claim is only as broad as the
conditions it was measured under. Before building a workaround, ask which
variable the failing measurement held fixed. The genuinely impossible
thing here ([`windows-ssh-entra-impossible.md`] — S4U for an Entra-only
account) has an upstream issue number and a stated mechanism. The false
one had neither, and nobody noticed the difference for months.

**It happened again the same day, which is the real argument for this
section.** The repo then asserted that a fleet-driven box could not reach
a human-owned distro at all — so `provision-wsl.sh` runs *over ssh into
the distro* and could never install the sshd it depends on. A genuine
deadlock, accepted as a law of the platform. The user said plainly: *"sshd
start can be done by windows task."* Measured on c05, four doors:

```
wsl.exe -d Ubuntu as nx          -> WSL_E_DISTRO_NOT_FOUND
Register-ScheduledTask -UserId   -> 0x80070534, name AND raw SID
schtasks /Create /RU bazhou      -> same mapping error
schtasks /Create /XML            -> SUCCESS — UserId=bazhou, Interactive
```

Three APIs failed and I generalised to "the mechanism is closed" without
testing the fourth. The XML path skips the name resolver entirely. This
is **not** S4U — that really is refused for an Entra principal — it is
`InteractiveToken`, which needs only that the owner have a live session.

**The sharpened rule: enumerate the APIs that could express a capability
and test each before recording an impossibility.** *"`Register-ScheduledTask`
fails"* is a fact about a cmdlet. *"A task cannot run as that user"* is a
claim about Windows. They are not the same sentence, and only one of them
was ever measured.

Payoff, immediate: c05 went from unreachable to `sudo=ok`,
`subnet=10.30.5.74`, sshd bound on 2200 — driven entirely by `nx` over
ssh, no RDP. It is the first box to satisfy G5 (mirrored actually
*yielding* subnet access). [`115c03a`, `bin/wsl-task-run.ps1`]

## 5. Where the plans now stand

The fleet plans (01–07 of era 1) are superseded by the per-box service
grid (plan 58/59 svc-reconcile) and the room. The climb plans, 10-30:

| plan | state | note |
|---|---|---|
| 122 wave 3 | Goal [3/4] DONE | G3 carried to the installer (§11) |
| 124 af03 grader/ask | [4/4] DONE | rule03 fixed mid-climb — see §10 |
| 125 / 126 hc3b, h105 | [3/5] MISS / [3/6] open | the forest; cut for next wave |
| 131 / 132 / 133 infra (ojs, no-grader, wserver) | all DONE | the meter fixes that moved most verdicts |
| 134 assert | Goal [0/2] | the one kind still below 6.1 (−0.33) |
| 135 ojs | [3/4], strict bar carried | +.015 beat, CI spans 0 |
| 136 plan / judge | W5 DONE | plan +.114 beyond the .10 judge band |
| **137 wave-6 per kind** | **Goal [2/3]** | x3 129/130/126; ojs+plan yes, assert no |
| 07 grader learning | [2/5], v4 REJECT | closed — see §10 |

**Next wave starts from one bench and one grader** (§10), and ships to a
new box only through the installer (§11).

## 6. `kiss` — what got built that need not have

- **The `nx` WSL model, entire.** A second distro per box, an anchor
  task, a token bridge, an `e`/`eu` alias tier, a side port. Every piece
  existed to work around an account that cannot authenticate. 880 lines.
- **`fix-win-portproxy.ps1`** — added the portproxy that was breaking the
  bind it was invoked to fix.
- **Two invented ports** (2223, 2224), each surviving its own
  justification.
- **`verify-human-wsl.sh`** — verified the two-distro split that no
  longer exists. Its timeouts had already produced a false RED
  [`a483f0b`].

Counterweight, and the reason deletion needs a check of its own: **two
deletions this session were wrong and had to be reverted** —
`helix-tunnel-task.ps1` (the *only* thing that creates the relay task;
`fleet.py` merely audits it) and the `.wslconfig` writer (a host config
file, squarely in `nx`'s scope). The test that separates them is not
"does it mention wsl" but **"does it own or drive a distro"** — now
encoded in `rules-audit.sh` rather than left to judgement.

**Era 2 additions.**
- **The bench/grader forest of waves 3–4.** Four bench names over the
  same 99 cases, plus two iteration tags. Graders were re-unified twice
  (126 G0, 130 CER), and plan 07 built a learned grader that was
  REJECTED. One bench and one pinned grader would have saved two waves.
- **Smoke-targeted generic rules.** 135 B2 and 136 B flipped 0/3 and
  2/17. A generic rule is not a lever until its band is measured.

## 7. `frontier` — open questions needing a human decision

1. **Should `tmux send-keys` into a live pane stay the wake mechanism?**
   It is what makes the swarm work with zero integration, and it is the
   one path that can type into a human's session. (The NSG item that used
   to be here was superseded: the mesh works [`456ad0b`].)
2. **c01's NAT→mirrored fix requires killing the session that would issue
   it.** The distro this work runs inside needs a VM restart by `bazhou`.
   Recommended: do c01 last, accept the session ends there.
3. **Which remaining hard rules get a gate?** R-MEASURE and R-ALIAS are
   23 of 46 violations and have no runnable check. R-AWAIT has 12
   candidate `sleep`s, most legitimate — a naive linter would be noise.
4. **Is the container tier still wanted on every box?** c03/c04 run none,
   and nothing has missed it.
5. **Assert is the one kind below 6.1 (−0.33 case).** Is it worth
   another wave on pig10 grounding (134), or is the remaining gap at the
   noise floor?
6. **Should the installer get a helix field gate on every re-pin** (§11)?
   It costs about 20 min a round and would catch the class of defect
   that has hit every real install.

## 8. The transferable method

- **Measure the premise before building the workaround.** The most
  expensive artifacts here were all built on top of an unmeasured
  impossibility claim.
- **Suspect the probe when a column is uniform.** 4/4 agreement is the
  signature of one broken probe as often as a healthy fleet.
- **A false FAIL is worse than no check.** Writing `rules-audit.sh`
  produced three false verdicts of its own — PowerShell block comments
  read as code, `awk` line numbers read as ports, emitted config text
  read as use. Each is now a `:trap:` in its source. A linter that cries
  wolf trains the reader to ignore it.
- **Delete the generator before the output.** Fixing a box by hand is
  temporary if a script can still reintroduce the fault; R-REPEATABLE's
  "a provisioning fix has two halves" is the same rule from the other
  side.
- **Record the correction next to the claim it corrects.** The
  superseded-in-place pattern (`gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md`
  rewriting its own earlier conclusion, plan 05's `:SUPERSEDED_TABLE:`)
  is what stops a stale snapshot being quoted a day later — which nearly
  destroyed a healthy distro this session.

- **Fix the meter before climbing.** Choose one bench with a same-case
  reference and one pinned grader, and measure the noise band, before
  pulling any lever (§10). A grader edited mid-climb is a probe that
  agrees with itself.

## 9. Since 09-24: the agent layer — what is creative, what is dangerous, what paid

The last four days moved the repo's centre of gravity from *provisioning boxes*
to *coordinating the agents on them*. Of the code added from 09-07 to 09-27
(the devcenter dump and the skills import are excluded):
- provision: 22.8k lines over 21 days;
- ssh/mesh: 9.1k lines;
- cli/room: 7.8k lines, almost all of it from 09-24 on, and 89% of 09-27's code.

Across all components the org/doc text (+103k) outweighs the code (+64k).
[`fix.archive/code-stats-by-component-2026-09-27.md`]

**Creative — ideas worth copying.**
- **No daemon, no port.** The room is an append-only JSONL file on one hub.
  Each write takes a `flock`, each box keeps one ssh ControlMaster
  connection, and readers use `tail -F` (inotify, about 7 ms from append to
  read). Plain ssh lost 26–46 of 100 writes to sshd `MaxStartups`; the
  multiplexed version delivered 100/100. [`965fb89`, `bin/room.py:36`]
- **The collector travels on stdin.** fleet-top keeps one
  `ssh … python3 - < orch-collect.py` per box, so the box's checkout does not
  matter and nothing is installed there. It measured 0.307 s median latency
  and 0/200 missed flips. [`c9b6a36`]
- **The human UI is the API.** The dispatcher wakes an idle CLI by typing a
  `room next` prompt with `tmux send-keys`. Session state
  (WAIT/BUSY/STALL/…) is read from the CLI's own `events.jsonl`, not from an
  agent protocol. Plan 42 was split and finished by the swarm in 16 min with
  0 human posts. [`369d89d`, `5dce1ad`]
- **Org checkboxes are the shared state.** They are backed by a JSONL rollup
  with `merge=union`. The first 3/3-green race test turned out to be a false
  green, and the fix came from re-measuring, not from arguing.
  [`2591e26`, `fix.archive/plan-dispatch.md:132`]

**Dangerous — the ways each idea can do harm.**
- **Typing into a live pane is typing into someone's session.** The same
  send-keys that wakes an agent can drop an Enter (40-F9, fixed by awaiting
  BUSY) [`faf5f8e`]. It could also land text in a pane that is mid-ASK. The
  guard is state-derived, and the state has already been wrong twice: a
  frozen BUSY showed up as a false STALL [`0b9764d`, `5d4557a`].
- **Secrets travel with convenience.** The devcenter dump shipped a
  cleartext password past a scanner that reported clean, and a second pass
  was needed to remove it [`4ff3c8f`, `55ee37a`]. The room forbids verbatim
  prompts and `last_msg` is SECRET-scrubbed [`7a1ed81`]. Both are rules,
  and §2 says what a rule without a gate is worth.
- **Regenerating config on the driver is regenerating the fleet's routes.**
  `fleet-mesh-keys.sh` destroyed the ssh routes to two regions
  [`18f622d`]. The emacs bundle replaced `/root/.bashrc` wholesale
  [`0e91169`].
- **Tests leak processes.** A swarm test left 3 fake sessions and a
  supervisor running on cj10 [`d381448`], and a CLI version number went
  backwards [`f3f2f17`]. Every agent-driving test now needs an orphan sweep.

**Payoff by tool — measured, not assumed.**
- **ssh:** highest payoff. It is the only transport the fleet needed for
  the room, fleet-top, dispatch and the relays. A new port does not cross
  boxes (39-F1), so "ride ssh" was forced, and it was also correct.
- **Linux primitives** (`flock`, inotify/`tail -F`, systemd user units,
  `merge=union`): high payoff. Each one replaced something that would
  otherwise have needed a service.
- **tmux/TUI:** high payoff and high coupling. The pane is the session's
  address, input channel and liveness probe. This one tool is load-bearing
  for the dispatcher, `cli` and the lserver supervisor, and one
  `base-index` tweak broke that supervisor [`9143278`].
- **Org:** high payoff as the durable record: 53 plans, and 770 of 1,308
  commits touch one. Its cost is prose volume; doc lines exceed code lines
  1.6×.
- **Emacs:** low payoff so far, and the finding is worth keeping.
  - It appears in 21 commits, mostly bundle refreshes, and one of them
    clobbered `.bashrc`.
  - Plan 38 is at Goal [0/3], blocked on a dot-emacs push credential
    [`547b36b`].
  - Plan 36-u3 Phase V (vterm sharing tmux) is at [0/5].
  - Nothing in the agent layer depends on it. Keep it as the human's
    editor, and do not put it on the agent path.

**The lesson from this layer:** the cheap primitives (ssh, flock, inotify,
tmux, org) composed into a working swarm in four days, *because* each has
exactly one failure mode that can be observed. What went wrong came from
automation acting on an *inferred* state (a pane is idle, a scan is clean,
a config is regenerable). Gate the inference, not the primitive.

## 10. Waves 3–6: the climb — the machine works, the meter was the cost

**What it took.** 5,011 commits across 9 repos since 10-23, but only
**245 CODE commits (+32.7k lines, 4.9%)**. 79% of commits are bench
ledgers (askbench-eval, +969k lines, mostly debug trajectories) and 16% are
plan/room docs. CODE is front-loaded: w3+w4 hold 190 of the 245; bench
commits peak in w5 (1,591). Every measured score move sits in those 245.
[`fix.archive/wave-retro.count.md`]

**The climb.** RBCB 161 under EVN-local: d1b 95 → w5 Z 113 → w5 FINAL
125 → 137 Z x3 129/130/126. On the 146 cases paired with cloud 6.1:
ALL .783 vs .734, ojs .837 vs .822 (CI spans 0), plan +.114 (CI
[+.025,+.203]), assert 40.3 vs 40.7 (missed). [`EAEval e834fce9eb`]

**⭐ The cluster improves itself well once the bench and grader are well
chosen.** From w5 on there was one bench with a cloud reference on the
same cases (rbcb09) and one pinned grader (EVN-local). Plans 131–137 then
ran in parallel, one orch per kind, and closed in about three days. Before
that, waves 3–4 ran a forest:
- **8 bench names over largely the same cases:** hc3b, af03, h19, h105,
  plus the c125/c126 tags and finbench (a source, not a bench). Each wave
  re-unified graders (126 G0, 130 CER) instead of climbing.
- **6 graders.** rule03 was edited mid-climb and every run was regraded
  (124 G1). Our LLM judge agreed with EVN 4/7 on EVN's own finals.
- **A grader-learning repo** (EAEval, plan 07): 279 commits shared with
  09.3. Its keepers were EVN-local itself (10/10 vs stored EVN), the noise
  ceiling, and the "do not climb plan against the judge" ruling. The
  learned grader v4 was REJECTED (AUC gain −0.002, CI [−.090,+.086]).
- **Steps inside the noise:** most hc3b steps were +1/+2 cases, inside the
  1-run SD. 125 G1 missed by one case (18/44 vs 19).
[`fix.archive/wave-retro.bench-grader.md`]

**Fix the meter first.** The grader and infra fixes moved as many
verdicts as the agent fixes, and moved them earlier:
- rule03 + gold (124 G): af03 37–38/41 vs 34;
- the OfficeJS evaluator keeps the cause, plus a polyfill (131): false
  FAILs became PASS, ERR-lost went to 0;
- wserver connect, with ERROR kept distinct from FAIL (133): 3 of w5's
  ojs +7;
- the universal grader (132): 9 "no grader" cases became graded.

The agent levers that moved were few and specific: grounding staging
(134), ctxcore SKILL rules (134/135), and ssg spec + grounding (136 B2).
Generic prompt rules (135 B2, 0/3) and judge-input changes (136 B, 2/17)
did not move.

**The noise band is the decision rule, not a footnote.** 09.3 W6B on the
same pin, k=2: per-kind flip rate .07–.09. The judge band on plan is .10.
Across pins, flips rise to .137, so never compare runs on different pins.
A lever counts only outside the band. Accept with k=2; use x3 for finals.

**Keep for the next wave:**
- ONE bench: rbcb09 paired-146, reported per kind with n and CI, and
  pinned by bench-manifest;
- ONE grader set: EVN-local, pinned (dev-gpt-61-sol, positional rule,
  wserver OfficeJS, deterministic assert), with cloud 6.1 stored verdicts
  as the reference;
- the room orch-per-kind layout, and hero-size subsets as smoke only.

**Cut:**
- the h105/hc3b/af03 climbs;
- the CER and v4 graders, and grader edits during a climb;
- the c1xx tags;
- pooled numbers without per-kind counts;
- hero runs cited as evidence.

**The same lesson as §2, one layer up.** A grader that changes under the
climb, or a step inside the noise, returns a confident, plausible, wrong
answer — exactly like a probe that agrees with itself. The census rule
carries over: no lever without its measured band, and no bench without a
same-case reference.

## 11. The standalone installer — how the climb leaves the cluster

The cluster is where the climb happens. The workspace repo
(MSRADKI/Excel/_git/workspace) is how its result reaches a box that is
not in the fleet. Since 10-23 it has had 53 commits, but the installer
logic changed by only about 700 lines; the rest is evidence and pins.
[`fix.archive/wave-retro.installer.md`, workspace `cd5c47a`]

**What stands.**
- **Entry.** One line: `irm tinyurl.com/ws-bootstrap | iex`. It installs
  WSL, Ubuntu-26.04 and Git/GCM, clones the repo, then runs
  `install.sh`.
- **Stages.** Stages 0–10 run preflight, archive, container, ssh,
  skills, lserver, tserver, wserver, alserver, aserver and bench. Each
  prints `STAGE=n name OK|FAIL why`. The exit code is the first failing
  stage + 1, so one grep gives the verdict, and each stage can be
  resumed.
- **Bundles, not builds.** git-lfs works like a docker pull, and nothing
  is compiled on the target box. The plan-09 pins are OA 5d233bd (the
  137 Z bench pin), AL eef287f, ssg 61044da, and hero5 as the smoke
  bench. A container e2e provisions in 1065 s against a 1200 s budget
  and ends READY yes. The helix cloud PC installed for real, and its
  smoke read A11=55 in 21 s (plan 08).

**⭐ The idea worth copying: the install report is pushed as evidence.**
Every real install commits its redacted stage lines, so a field failure
arrives as a git commit and nobody has to relay it. It is the room's
"state is a file" idea, applied to users' boxes. Six real installs found
six defects, and each became a fix commit within hours.

**The loss: the container e2e cannot see Windows.** All six field
defects were environment problems on the Windows side:
- corp policy removed Node 18;
- Set-Acl broke under pwsh 7;
- the GitHub 403 on `wsl --install --web-download`;
- an mcr connection reset during the stage-9 pull;
- a stale submodule on resume;
- an install report that hung on SIGTTOU.

The container e2e was green through every one of them. This is §2 once
more: a green check that cannot fail on the thing that breaks. The
frontier choice: add a helix REAL install, plus a reboot, to every
follow-upstream round. It costs about 20 min of one helix box per round.

**Kiss.**
- Upstream is followed by hand, one plan per round (06, 07, 09), so the
  bundles trail the bench by one wave. The 137 Z stack is not bundled
  yet.
- Network stages have no retry: one mcr reset still fails stage 9 and
  every stage after it (open).
- Two user-ruled goals are a week old: reboot survival (02 D.2), and the
  AL built-in pane (03), which is blocked on the TokenServer corp UPN.

**What the next wave ships through it:**
1. the wave-6 final stack, re-bundled;
2. retries for the mcr pull and the WSL download;
3. reboot survival;
4. a live `ssg bench` hero5 run on an installed box (05 G3), so a
   standalone user gets the same score path as the cluster.

Climb gains that never reach the installer stay cluster-only.

## 12. Retro 100-142: what each plan left behind

Eleven orchs reviewed 43 plan docs with zero new bench (partition
`fix.archive/retro.100-142/README.md@e6ce5d41`, one row file per orch in
that folder; plan 143 R1).  Each row gives Goal, measured evidence,
verdict, live code, and keep/remove/fix.

**Kept wins (code stays, folded to default).**
- Bench and grader first: 100 safety rails, 101 fair offp arm (from the 102
  RCA), 109 AF grader, 111 AL grader, 124 af03 rule03 fix (22/34 -> 37/41),
  130 one model-free CER grader, 131 ERROR-never-FAIL, 132 no-grader
  denominators, 133 wserver connect.  Every later number rests on these.
- Ask path: 115 equality joins + `__key` (the real latency win;
  117 measured it; the spec gets no latency credit (147 B)), 116 fan-out
  guard (silent SUM x2.5-x12.8 removed), 113 onx JOIN in
  SQL, 120 prg cache (disk + wall, accuracy equal), 122 U.1 E4h rg cap
  (1M ask 380 s -> 79 s, SQL identical), 139 PRG_ASK_BYPASS (-14 s, -2.5 calls
  per case where it fires; accuracy neutral), 141 B/D/D.5.
- OfficeAgent: 110 askmode=auto (+5 on h30c), 135 FREEZE + CHART, 134 W5 fixes,
  136 C2 grounding + spec.
- Ops: 108 reboot predict, 127 P (cause of disk fill), 138 sign-in notify.

**Measured negative or flat (remove in 141 Phase F, one commit series).**
- 140 PRG_ASK_SQL_BATCH, 142 PRG_ASK_BYPASS_WIDE + PRG_ASK_SHEET + `.bypasswide`,
  141 CTXCORE_141E (gate FAIL) and CTXCORE_141C (byte-identical).
- 123 A.2 (64-65% PASS when fired vs 80-84% base), 118 B.1 rank SQL unless
  a caller survives, 125 A.1/E.2 (hc3b-only, not credited).
- Control-arm switches whose measurement is done: PRG_ASK_NO_FANOUT,
  PRG_ASK_NO_SELFCHECK et al. (113), PRG_ASK_NO_VEXP_AGG (117 F),
  PRG_ASK_TERMS knob (122), OA MATCH FORMAT text (135 H.3, 0 flips).
- 114 h20 augments (do not bite offp), 129 plugin (0/46 preventable, never
  coded), 109 Phase V ask value (S5 17 vs 18 at 1.77x tokens).

**Fix (not remove).**
- Baseline env must live in git: w6final ran both 136 flags =1 via an
  untracked `/workspace/w6final-launch.sh`, and ssg `WSERVER_*` defaults
  differ from the measured record (136, 132).  Fold the measured values
  into the defaults.
- Askmode lives in an untracked per-box lane file; move it into code (113).
- Close the leftover TODO groups as ABORT with the superseding plan:
  101 G7/G8, 106 X.7, 109 V, 114 D/E, 119 R, 120 E, 126 F/Z, 127 A/C/D/E/F,
  134 W7.

**Never again (the list every new plan must pass).**
1. A lever without a pre-registered touched-case set and a fire-count
   target (142 WIDE fired 28 of the 40 needed; 125 keyed on case wording).
2. A measured-negative or flat flag left in code: remove it in the plan
   that measured it.
3. A baseline or default whose env lives in an untracked script or
   per-box file.
4. A bench launched before checking meta (b2m_sha, pins, flags, suite sha)
   and a fleet SENSE of every per-box input (w5 final ran on a stale
   untracked rbcb09 suite).
5. A climb on x1 runs of one small set credited without a live stderr line
   per flip (118/123/125/126: 2-3 credits per round, mostly noise).
6. A lever aimed at a stage nobody had timed (140 parallel SQL).
7. A cross-turn cache without a run scope in its key (128 leak inflated w5).
8. Two splits or two claimants for one task (142 Z, 143 partition), or an
   orch lapse with no backup takeover (107, ~12 h).

**Cost.**  Most spend went to "beat cloud on one run" bars (119 G5, 131,
132, 135 W6, 137 assert) that needed x3 pools to separate a .015 delta from
noise, and to pin drift between orch pushes and pinned benches.  The token
budget rule (touched cases x1, at most one 161 x1) is the answer to both.

Outcome of the integrate steps (R2 flag cleanup, ZF gate=PASS, R3 0 DRIFT, plan 143 [4/4]):
fix.archive/retro.100-142/143.outcome.md.

## Evidence

- the mesh is 25x, measured live: relay 7.820 s vs direct 0.308 s. [`plan 05 item 2.9`]
- 59 of 548 commits are correction-class; R-WSLOWNER and R-MEASURE lead at 15 each. [`fix.archive/rule-violations-census.md`]
- mirrored projects ports only for the interactive user's VM. [`54af06c`]
- `wsl --shutdown` as nx never restarts a bazhou VM (uptime 60242→60281 s). [`6ec293e`]
- `.wslconfig` is per-user and was in the wrong profile. [`b18ad30`]
- the nx-anchored model retired; tokens minted locally. [`281442a`, `6992ed5`, `ff96845`]
- GCM/DPAPI works in a bazhou-owned WSL — superseding "no account works". [`fix.archive/gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md`]
- Windows sshd + Entra is impossible, with an upstream issue. [`fix.archive/windows-ssh-entra-impossible.md`]
- a 4/4 green checkpoint on a 4/4 broken fleet. [`c96a884`]
- the win tier measured WSL and returned Linux on 4/4. [`ddfd9c5`]
- ADO's LFS cap is exactly 134,217,728 B. [`d342364`]
- `tar -T` expanded a bare directory and doubled the bundle. [`dot-emacs 2c70ea8`]
- a Windows task CAN reach a human-owned distro; three APIs refuse, `schtasks /XML` does not. [`115c03a`]
- cli/room is +7.8k code lines, mostly 09-24..09-27; doc +103k vs code +64k. [`7e4d231`]
- room: flock'd JSONL + ssh mux 100/100 vs bare ssh 54-74/100. [`965fb89`]
- fleet-top over ssh: median 0.307 s, 0/200 missed. [`c9b6a36`]
- swarm finished plan 42 in 16 min, 0 human posts, 1 lost Enter. [`369d89d`]
- driver config regeneration destroyed two regions' routes. [`18f622d`]
- the devcenter dump carried a cleartext password past a false-clean scan. [`55ee37a`]
- emacs: plan 38 Goal [0/3], blocked on a push credential. [`547b36b`]
- the climb: 5,011 commits / 9 repos, 245 CODE (+32.7k); RBCB 95 -> 129/161; 137 Z beats 6.1 on ALL/ojs/plan, misses assert by 0.33. [`fix.archive/wave-retro.count.md`, `EAEval e834fce9eb`]
- 8 bench names / 6 graders; only rbcb09 + EVN-local has a same-case cloud reference; 07 v4 REJECT (AUC -0.002). [`fix.archive/wave-retro.bench-grader.md`]
- noise band, same pin, k=2: flip .07-.09 per kind; plan judge band .10; .137 across pins. [`09.3 W6B`]
- installer: 53 commits, ~700 logic lines; 6 real installs, 6 env defects, container e2e green on all. [`fix.archive/wave-retro.installer.md`, workspace `cd5c47a`]

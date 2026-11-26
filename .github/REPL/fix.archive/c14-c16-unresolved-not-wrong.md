# C14–C16: what "the addresses are wrong" actually means (and what it does not)

**2026-09-24.** I twice reported `10.30.10.50/51/52` as "wrong addresses".
The user asked what that meant. The honest answer is that **I did not know**,
and the phrasing smuggled a conclusion past a measurement.

## What is measured

| claim | evidence |
|---|---|
| The three boxes EXIST and are **Running** | `fleet.py live`: C14/C15/C16, project Sydney, pool `1ESSydney_SouthEastAsia`, 16 vCPU / 64 GB |
| Nothing answers at those addresses | all of `:22 :135 :445 :2200 :3389 :5985` dark, from **c00 and helix** |
| The entire `10.30.10.0/24` is empty | 254 hosts × 3 ports: **NOTHING** |
| The probe itself works | control: same probe, `10.30.5.75:5985` → OPEN |
| Routing is not the problem | `ip route get 10.30.10.50` resolves identically to a working address (`dev eth0 src 10.30.1.102`) |
| The addresses came from the USER | session log: "C16 10.30.10.51", "C15 10.30.10.52", "C14 10.30.10.50" |

## What is NOT measured — and this is the point

**"Wrong" is one of at least four explanations, and nothing here separates
them:**

1. The addresses were mistyped or misremembered when supplied.
2. They were correct **when observed** and have since changed — these are
   DHCP leases (`fleet.py` says so explicitly: *"The IP is NOT in inventory
   (it is DHCP and changes on rebuild)"*), so a box that restarted may hold
   a completely different address now.
3. They are correct but sit in a **third visibility domain** that neither
   c00 nor helix can reach. This estate has already been proven to contain
   two such domains inside one /17; assuming there are exactly two is the
   same mistake one layer out.
4. The boxes are Running at the hypervisor but their guest network is not
   up — the state `Running` describes the VM, not the OS
   (`vmwp=1` is not reachability, recorded elsewhere).

Explanation 3 is the one my probes **cannot** rule out, because both of my
vantage points are ones I already know to be limited. An empty /24 scanned
from inside a domain that cannot see the /24 is exactly what explanation 3
predicts — it is indistinguishable from "nothing is there".

## What was done

`bin/fleet-ips.json` now records `c14/c15/c16` as **empty strings**, not as
plausible-looking addresses. An address that no host can confirm is worse
than no address: every generator downstream reads this file and would
render `10.30.10.50` as though it were established fact, exactly as the
corrupted C09–C13 entries did.

**Empty is the honest encoding of "unresolved".**

## MECHANISM FOUND 2026-09-24 — and it makes explanation 3 the likely one

The cause of the "visibility domains" is now measured: **the boundary is
the Dev Center PROJECT, not the subnet.** Across a project boundary only
:135 and :5985 survive; every other port is silently dropped.

C14-C16 are project **Sydney**. Both of my vantage points are in OTHER
projects (c00=ODSP, helix=OfficeAIPlatform), and **no fourth box exists in
Sydney** -- `fleet.py live` shows the project contains exactly C14, C15,
C16. So there is no in-project driver to probe from, and a Sydney box is
PREDICTED to be dark from everywhere I can stand **even when its address
is perfectly correct**. The empty /24 is exactly what the policy produces.

That moves "the addresses are wrong" from *unsupported* to *unlikely*.

### The falsification I attempted, and why it could not decide

If `10.30.10.50` really is C14, a control-plane restart should make it go
dark and return. Submitted: `fleet.py restart --project Sydney --box C14`
-> `RESTART_ACCEPTED`. Watched `.50` (restarted) against `.51` (control)
for ~7 minutes on :5985.

**Both stayed dark the whole time -- so the test decided nothing.** The
project boundary hides the address in BOTH the correct and incorrect case,
which means the observable is identical under both hypotheses. A test whose
two outcomes look the same is not a test, and reporting "still dark,
therefore wrong" would have been the same error a third time.

## How to actually settle it

The user stated: *"I can do ssh to c00 from c09-c16"* — i.e. these boxes can
dial **out**. That is the lead worth following, and it does not require
reaching them at all:

- c00's `auth.log` currently shows inbound connections from exactly ten
  peers, **none** in 10.30.10.x (and also none from the real 10.30.5.15x
  boxes, so this proves only "not recently", not "never").
- **Have C14–C16 dial c00 and read the source address off the wire.** A box
  reporting its own address is authoritative in a way that no outside-in
  scan can be, and it sidesteps every visibility-domain question.

### The tool exists: `bin/whoami-from-the-wire.sh`

Outbound is not filtered; inbound is. So the box tells us its address and
the boundary never gets a vote.

    # 1. on c00 (or any driver the box can reach), start the listener
    bin/whoami-from-the-wire.sh watch 600

    # 2. on C14/C15/C16 -- ONE command, from an RDP window or any shell
    ssh -p 2200 root@10.30.1.102 true

    # 3. c00 prints, within ~10 s:
    #    NEW PEER  10.30.x.y   UNKNOWN      <- that is C14's real address

Step 2 does **not** need to succeed. sshd records the peer before it
decides whether to admit it, so `Permission denied` writes the address
just as well as a login does. Nothing needs to be installed on C14.

### Collect on c00 — helix CANNOT capture this

MEASURED 2026-09-24: helix records **no** sshd connections at all. Its
sshd runs outside systemd (pid 47, not `ssh.service`), so
`journalctl -u ssh` is empty and `/var/log/auth.log` is 0 bytes, dated
Oct 2025. Point a Sydney box at helix and its dial leaves **no trace** —
and the resulting silence reads exactly like "it never dialled".

`whoami-from-the-wire.sh` now warns when the listener is blind, but the
operational rule is simpler: **run the listener on c00.**

**Why the wire and not `hostname -I`:** validated against m08, whose
address we already knew. It self-reports **three**
(`10.30.5.75`, `172.25.159.143`, `172.17.0.1`) and cannot say which one a
peer must dial. The listener's view recorded `10.30.5.75` -- the mesh
address -- unambiguously. Under mirrored networking, self-report is a
guess and the wire is a measurement.

Until then the correct record is **UNRESOLVED**, not "wrong".

## The lesson, which is the same one three times today

"The addresses are wrong" is a statement about the *world*. What I had was
a statement about my *probes*: two vantage points saw nothing. That is the
identical error as:

- `a-port-that-is-open-fleet-wide-is-not-a-discriminator.md` — corrupted
  four correct addresses on the strength of a port that answers everywhere;
- `one-subnet-two-visibility-domains.md` — declared 8 boxes "not created"
  when they existed and one was fully provisioned.

In both of those the user's original data turned out to be right and my
"correction" was wrong. That prior alone should have set the default:
**when my measurement disagrees with the user's supplied fact, the burden
is on my measurement.**


---

# 2026-09-24 late: tested with the boxes AWAKE — still unresolved, and now
# we know the test itself is unavailable

The earlier restart attempt was inconclusive because C14 was `Hibernated`
throughout. `bin/fleet-wake.sh` fixed that: all three woke and the control
plane confirmed **C14/C15/C16 = Running**. That is the first time the
addresses could be tested against live boxes.

## Result: dark from three independent vantage points

    c00   (10.30.1.102)  -> 10.30.10.50/.51/.52   dark on :135 :2200 :5985
    helix (10.18.2.161)  -> same                  dark
    C09   (10.30.5.155)  -> same                  dark

C09 was chosen deliberately: it sits at `.155`, **inside** the `.148+` dark
block, so if that block were its own routing domain it might have reached
`10.30.10.x`. It does not.

## The control that makes this uninformative

Scanning the entire `10.30.10.0/24` on `:5985` from helix: **NOTHING**, all
254 addresses. That is the same signature as the `.148-.254` block in
`10.30.5.0/24` — a large contiguous range that answers nowhere, whose cause
is unknown (see the retraction in
`the-visibility-domain-is-the-project-not-the-subnet.md`).

So the observation "10.30.10.50 is dark" carries **no information about
whether 10.30.10.50 is C14**. Every address in that /24 behaves identically,
including ones no box could possibly occupy.

## Why the outbound trick did not help either

`whoami-from-the-wire.sh` sidesteps inbound filtering by having the box dial
us. Checked c00's journal since the wake: the only source is c00 itself.
That is expected — **nothing on C14 has been configured to dial anything**,
and configuring it requires reaching it, which is the original problem.

The tool remains correct and remains the answer; it just needs one command
run **on** C14, which needs a human with RDP.

## Standing conclusion

- The boxes **exist and are Running** (control plane, repeatedly).
- `10.30.10.50/.51/.52` are **neither confirmed nor refuted**. The registry
  correctly holds `""`.
- No further outside-in probing can settle this. Three vantage points and a
  254-address control have been spent; the next one would be spent for the
  same reason and return the same non-answer.

**Stop probing. The next real step is one command on the box**, via RDP:

    ssh -p 2200 root@10.30.1.102 true      # then read c00's journal

Anything else is re-running a test already known not to discriminate.


---

# 2026-09-25: the errno gave a sharper probe, and it STILL cannot decide

`fleet-connect.py` now records the errno class, which splits `dark` into
`noroute` (L2, ARP never resolved) and `timeout` (L3, packet left and was
dropped). That is a genuinely better instrument than anything used earlier,
so it was worth re-running the question with a **known-empty address as the
control** — the test I had been missing.

## Three observers, one answer

    observer   C14 (10.30.10.58)   EMPTY (10.30.10.99)   verdict
    c00        noroute  3075ms     noroute  3066ms       IDENTICAL
    helix      timeout  6006ms     timeout  6006ms       IDENTICAL
    c09        noroute  3068ms     noroute  3074ms       IDENTICAL

In every ARP domain available to us, **a real box's address and an address
with nothing on it produce the same errno and the same latency.** The
controls are sound — the same probes return `open` in 5-34 ms for
known-good peers (c09 from helix, c11 from c09).

## So the question is CLOSED as unanswerable from here

Not "unlucky", not "needs another scan". Three independent vantage points,
each with a positive control that works and a negative control that is
indistinguishable from the target. **A fourth scan would return the same
non-answer for the same reason**, and running one would be re-measuring a
probe already proven not to discriminate.

## What DID change

The failure now has a named layer, and C14-C16 fail exactly as
c09/c11/c12/c13 do — which are **known-good addresses with live boxes
behind them**. That is mild evidence FOR the supplied addresses: they
behave like correct addresses whose ARP proxy declines for us, not like
malformed ones.

The registry holds them. The remaining step is unchanged and is the only
one that can settle it: **one command ON the box**, via RDP —

    ssh -p 2200 root@10.30.1.102 true      # then read c00's journal

`bin/whoami-from-the-wire.sh watch` is already written for exactly this.


## UPDATE 2026-09-25 — the SECOND wall, measured

Chasing "is c16's emacs and ghcp ready?" found that reachability was
never the only blocker. C16 is behind **three independent scopes**:

| axis | C16 from c00 |
|---|---|
| subscription (token) | no login held anywhere on this fleet |
| project (Dev Center) | `Sydney`, not `ODSP` |
| VNet (proxy-ARP) | `No route to host` |

c04 holds a login named *"Sydney Evaluation Platform"* -- which is a
SUBSCRIPTION (`8c752247-...`) and NOT the `Sydney` PROJECT
(`49e40e7d-...`). `fleet.py live` on c04 returns "dataplane returned no
boxes": a valid token scoped to a subscription holding none of them.

So a token alone would not settle c16, and neither would routing alone.
Full write-up:
`subscription-project-and-vnet-are-three-different-scopes.md`


## RESOLVED 2026-09-25 — c16 IS JAPANEAST, c14 IS .50

This file's title is now half wrong and is kept for its method, not its
conclusion. The addresses WERE wrong:

| box | recorded here | measured |
|-----|---------------|----------|
| c14 | 10.30.10.58   | **10.30.10.50** (the value the user gave) |
| c15 | 10.30.10.52   | 10.30.10.52 (correct) |
| c16 | 10.30.10.51   | **10.12.0.127 — JAPANEAST** |

c16 was never in southeastasia. Probing `10.30.10.51` from five
southeastasia observers produced a uniform `No route to host` that read
as a firewall policy and was simply a wrong number: **at layer 2 a
wrong address and a filtered one are indistinguishable.**

Reached and graded by a concurrent session (`ace79814`): c16 has git
and a repo checkout and NOTHING else -- no rg, jq, node, docker, emacs
or bundle. It never ran a provisioning stage, and it is the only route
to c14/c15.

The method in this file (multi-observer + known-empty control) was
sound and correctly concluded "these observers cannot discriminate".
The error was extending that to "the box is unreachable".

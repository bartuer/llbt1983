# `H4_WV2=noask` is the TRANSPORT, not the pin — and interop proves it

MEASURED 2026-09-18 on m01–m05, while plan 15 read `Goal [5/5]` and
`harness-ready.sh` read `GAP` on every box.

## The two readings that disagree

```
bin/harness-ready.sh m01..m05        ->  H4_WV2=noask   GAP   exit 1
pin-wv2-149.ps1 -CheckOnly (interop) ->  VERDICT=PINNED:149.0.4022.98   5/5
```

Both are correct. They disagree because they reach the Windows tier by
**different routes**, and only one of those routes is up.

| route | mechanism | state |
|---|---|---|
| `ssh ${b}win` | Windows sshd on :22, user `nx` | **DOWN 5/5** — refused on m03, timeout on m01 |
| `/mnt/c` interop from `${b}wsl` | WSL→Windows exec, runs as `fareast\bazhou` | **UP 5/5** |

`harness-ready.sh:270` uses the first. Everything plan 15 verified used
the second.

## Why this is NOT a false green on either side

`noask` is plan 16's deliberate THIRD state (`16.harness.repair.org.txt:224`):
a dark Windows sshd is **CANNOT TELL**, not a pass and not a violation.
Grading it as either would be a lie. The gate is behaving exactly as
designed — it is honest about what it cannot see.

Equally, the pin really is stamped. Verified three independent ways:

```
TREE     present                            (the 149 payload on disk)
PIN      C:\WebView2Pinned\149.0.4022.98    (BrowserExecutableFolder\EXCEL.EXE)
UPDLOCK  0x0                                (EdgeUpdate UpdateDefault=0)
VERDICT  PINNED:149.0.4022.98               (the gate's OWN script, via interop)
```

The last row is the one that settles it: the gate and the interop probe run
**the same `pin-wv2-149.ps1 -CheckOnly`**, on the same box, against the same
registry. Only the transport differs.

## The artifact is deployed — do not go looking for it

A plausible wrong diagnosis is "the gate's script is missing". It is not:

```
/mnt/c/Users/Public/pin-wv2-149.ps1   present 5/5
/mnt/c/Users/Public/harness-up.ps1    ABSENT  5/5   <- different file, not used by H4
```

So `noask` cannot be closed by copying a script.

**And it will not be closed by fixing a box either.** X4 was RESOLVED the
same day (plan 12, 07:12Z) as an **Azure NSG block**, not a host defect:
ICMP permitted while all cross-box TCP is denied is an NSG signature, and
`copilot-instructions.md:645-660` already documented both halves — a
same-box probe returns a fast RST (LoopbackEnabled bypasses Hyper-V
filtering) while cross-box HANGS. The box side is clean: sshd listens,
the firewall rule allows 22 from Any. **Nothing in `bin/` can close this**;
it needs an Azure-side change.

So `H4_WV2=noask` is expected to persist until the NSG is changed, and the
interop route is a **workaround for PROBES, not a fix** for the tier.

## Ownership

The outage is filed as **plan 12 item X4** ("THE WINDOWS TIER IS DOWN
FLEET-WIDE — sshd on :22 refuses", `12.bootstrap.repair.org.txt:515`,
cross-referenced at `:296` and `:434`). It is NOT plan 15's to fix —
plan 15's `:DO_NOT_TOUCH:` covers bootstrap scripts — and it is not plan
16's either; plan 16 correctly renders the state it is handed.

## The generalisable lesson

**A red cell names a LAYER, and the layer it names may not be the one
under test.** Three plans touch this one column:

- plan 15 PROVISIONED the pin (and proved it, by a route that works)
- plan 16 GRADES it (and honestly reports that it cannot reach the tier)
- plan 12 OWNS the transport that would let 16 see what 15 built

Reading `GAP` as "plan 15 regressed" would send a reader to re-provision
a pin that is already correct on five boxes. The cheap discriminator is to
run the grader's own check over a DIFFERENT transport: if it passes, the
fault is the route, not the fact.

Same shape as `which-probe-can-tell-a-dead-box-from-a-dead-hop.md`.

# `cj00d` resolves on cj00 and NXDOMAINs on helix — DNS scope, not a dead box

**Symptom.** From helix (`CPC-bazho-DOABL`, eastasia):

```
$ ssh cj00d
ssh: Could not resolve hostname cpc-bazho-p6kxe.internal.cloudapp.net:
     Name or service not known
```

Read as "cross-region link is down". It is not. The same helix dials
`10.12.0.153:2200` **open in 48 ms** — the box is up and reachable; only the
NAME failed.

## Root cause — each region's resolver answers only for its own VNet

`*.internal.cloudapp.net` is Azure VNet-private DNS. Measured 2026-09-25:

| from | resolver | `cpc-bazho-p6kxe` (cj00, japaneast) | `cpc-bazho-x9h3a` (c11, southeastasia) |
|---|---|---|---|
| cj00 (japaneast) | 10.12.254.4 | **10.12.0.153** | NXDOMAIN |
| helix (eastasia) | 10.18.254.4 | **NXDOMAIN** | NXDOMAIN |

The name is not global. It resolves *inside its own region only*.

## Why "but /prg said cj11 ↔ c11 connect" is also true

Both facts hold; they are about different layers. `fleet-connection.json`
records **IP** dials, and those cross regions fine:

```
observer            edge   state  ms    ip
CPC-bazho-DOABL     cj11   open   47    10.12.0.250
CPC-bazho-DOABL     c11    open   33    10.30.5.156
cj00                cj11   open   2     10.12.0.250
cj00                c11    open   70    10.30.5.156
```

**Routing is cross-region; NAME RESOLUTION is not.** The IP layer is
region-agnostic here, the DNS layer is region-scoped, and `cj00d` is the only
alias family that depends on the DNS layer. So a `d` alias failing while the
plain alias works is *expected*, not a regression.

:trap: **The error message names DNS and the operator reads "box down".**
These are unrelated. Confirm with a raw TCP dial before concluding an outage —
`fleet-connect.py` state is `open`/`dark`, and `dark` never means "down".

## Why keep the `d` aliases at all

The plain alias pins a **measured IP**, which a stop/start can change — cj11
lost `.250` on a restart and had to be re-measured by hand. The FQDN follows
the VM through a re-IP. So: `<box>` is the portable default, `<box>d` is the
re-IP-durable intra-region form.

## What was deployed

`bin/ssh-config-dns-render.sh` renders `<box>d` blocks from `fleet-ips.json`
for **the running host's own region only** — an alias that cannot resolve is
worse than an absent one, because it manufactures a false outage.

- region auto-detected from this host's Windows name in the registry
- marker-bounded replace (`# >>> fleet-dns`), so the hand-curated
  cross-region tunnel blocks survive a regen — the hazard
  `mesh-keys-regen-drops-the-jump-blocks.md` records
- idempotent: applied twice on cj00, 27 → 27 Host blocks, one marker pair
- `--verify` dials every alias and compares the ANSWERING hostname to the
  registry: **12/12 ok on cj00**

:trap: **`ssh` inside a `while read` loop eats the loop's stdin — and the
verifier reported a FALSE GREEN.** First run of `--verify` dialled cj00d,
printed one `ok`, and exited 0; the other 11 rows had been swallowed by ssh.
Fixed with `ssh -n`, plus a row-count assertion (`12/12 aliases verified`) so
the same short-circuit cannot silently recur.

## Evidence
- helix cannot resolve the japaneast FQDN, but dials its IP in 48 ms. [`bin/fleet-connect.py:45`]
- each region's resolver NXDOMAINs every other region. [`cj00 ns=10.12.254.4 vs helix ns=10.18.254.4, measured 2026-09-25`]
- cross-region IP reachability is open in both directions. [`bin/fleet-connection.json`]
- 12/12 `d` aliases land on the registry's box. [`bin/ssh-config-dns-render.sh --verify`]

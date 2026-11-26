# Customization-group audit — plan 23 item 7.1

Generated 2026-09-22T15:27Z from `CPC-bazho-RP0DF` by `bin/customization-audit.sh`.
Endpoint: `72f988bf-86f1-41af-91ab-2d7cd011db47-devcenter-sgimoplppxaka-dc.westus3.devcenter.azure.com`  ·  project `ODSP`

Graded per box (R-FLEET) — never a fleet verdict.  `dirty` means a
retained task log contains one of: relay IP, a PRIVATE KEY block,
`relay.key`, `PrivKeyB64`, `fleet-tunnel`, or a CLEARTEXT
ACCOUNT PASSWORD (inline `ConvertTo-SecureString`, a
`New`/`Set-LocalUser -Password`, `net user`, or a `PW=` echo).

| box | groups | dirty groups | verdict |
|-----|--------|--------------|---------|
| C01 | 63 | 9 | **DIRTY** — svreach1 svbanner1 tun1 tun2 mkuser mkuser2 pwecho nxadmin restart-tunnel |
| C02 | 8 | 1 | **DIRTY** — c02tun |
| C03 | 41 | 0 | clean |

**Totals: 3 boxes, 112 retained groups, 10 dirty.**

Dirty groups CANNOT be deleted (HTTP 405, no cancel verb). The two
routes are (a) ask the Dev Center service owners to expire them, or
(b) delete the box, which takes its history with it.

## What changed since the 2026-09-22 13:48Z audit

The password class is NEW.  The previous run graded **C01 as 5 dirty**
while four of its groups carried the `nx` account password in the clear
-- every pattern in the old set was a key/relay shape, so a password was
invisible to it (and `customization-scan-findings.py` had the identical
blind spot, footering those bodies "no key material").

Both are fixed and must stay in step: this table and the per-group
verdicts in `devbox_custimzation/` now agree at **10 dirty**.

| box | before | after | delta                                  |
|-----|--------|-------|----------------------------------------|
| C01 |      5 |     9 | + mkuser mkuser2 pwecho nxadmin        |
| C02 |      1 |     1 | unchanged (`c02tun` -- PEM key + IP)   |
| C03 |      0 |     0 | unchanged                              |

C04-C08/C17/C00 were re-dumped in the same pass and carry **zero**
`PASSWORD` rows, so the password exposure is C01-only.

:scope: three boxes here, ten re-dumped, inventory says 31.  Boxes that
return no groups TO THIS IDENTITY are UNMEASURED, not clean.

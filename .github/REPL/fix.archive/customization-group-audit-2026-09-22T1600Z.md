# Customization-group audit — plan 23 item 7.1

Generated 2026-09-22T16:04Z from `CPC-bazho-RP0DF` by `bin/customization-audit.sh`.
Endpoint: `72f988bf-86f1-41af-91ab-2d7cd011db47-devcenter-sgimoplppxaka-dc.westus3.devcenter.azure.com`  ·  project `ODSP`

Graded per box (R-FLEET) — never a fleet verdict.  `dirty` means a
retained task log documents a CREDENTIAL or one of the MECHANISMS
plan 23 removes.

- credential: relay IP · a PRIVATE KEY block · `relay.key` ·
  `PrivKeyB64` · a cleartext account password (inline
  `ConvertTo-SecureString`, `-Password`, `net user`, `PW=`)
- mechanism: the `nx` shared admin (`New`/`Set-LocalUser`,
  `Add-LocalGroupMember`) · Windows sshd (`OpenSSH.Server`
  capability, `Set`/`Start-Service sshd`) · a fleet key in an
  `authorized_keys` · a scheduled task (`fleet-tunnel`,
  `cluster-instkey`, any `Register-ScheduledTask`) · a reverse
  tunnel (`ssh -R`)

A log that documents INSTALLING what we reported as removed is dirty
even when it carries no secret.

| box | groups | dirty groups | verdict |
|-----|--------|--------------|---------|
| C01 | 63 | 17 | **DIRTY** |
| C02 | 8 | 3 | **DIRTY** |

**Totals: 2 boxes, 71 retained groups, 20 dirty.**

Dirty groups by box:

- `C01` (17): svreach1 svbanner1 winssh2 prov1 prov2 min1 min2 key1 tun1 tun2 who1 sshdlog2 mkuser mkuser2 pwecho nxadmin restart-tunnel
- `C02` (3): c02cap c02user c02tun

Dirty groups CANNOT be deleted (HTTP 405, no cancel verb). The two
routes are (a) ask the Dev Center service owners to expire them, or
(b) delete the box, which takes its history with it.

## What changed since the 15:27Z run

The MECHANISM rules are new.  The previous run graded C01 **9 dirty**
and C02 **1**; it asked only "did a secret leak?" and was silent on
"did we INSTALL the thing we told the investigation we removed?".

| box | 13:48Z | 15:27Z | this run | what the new rules caught      |
|-----|--------|--------|----------|--------------------------------|
| C01 |      5 |      9 |    **17** | sshd enable, capability, key append, probes |
| C02 |      1 |      1 |     **3** | `c02cap` (capability), `c02user` (nx) |

Newly flagged, and why each is a mechanism this plan removes:

- `c02user` — creates `nx` and adds it to Administrators (G2)
- `winssh2`, `c02cap` — add the `OpenSSH.Server` capability (G3)
- `min1`, `min2`, `prov1`, `prov2` — enable and start sshd (G3)
- `key1` — appends the fleet key to `administrators_authorized_keys` (G2)
- `who1`, `sshdlog2` — read that same key store (weaker: probes, but they
  still name the mechanism in a retained log)

Anchored on VERB+object, never a bare word: plain `nx` matches "Linux",
plain `sshd` matches every probe.  Verified **0 false positives** on the
four platform `enabledevboxping` / `networkinventory` families.

:trap: these patterns are matched against a SPACE-COLLAPSED body and the
pattern is collapsed too, so a rule written with ` +` becomes `+` and
`[^ ]` becomes `[^]`.  Write them with no literal spaces.


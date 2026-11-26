# Dev Box customization config/scripts — full dump, 2026-09-29

What every box in this estate has **submitted** to the Dev Center
customization API, one file per group, bodies REDACTED, each carrying the
`bin/customization-scan-findings.py` verdict. Same artifact class as
`../devbox_config_20260922/` (plan 23 goal **G5**), but this dump covers
**all four projects** instead of ODSP only.

Produced by `bin/customization-dump.sh` with `DC_PROJECT`/`DC_ENDPOINT`
per project (ODSP, OfficeAIPlatform, Sydney, OMRPremium).

## Coverage

| project          | box   | groups | dirty | failed |
|------------------|-------|--------|-------|--------|
| ODSP             | C01   |     63 |     9 |      8 |
| ODSP             | C02   |      8 |     1 |      1 |
| ODSP             | C03   |     41 |     0 |     10 |
| ODSP             | C04   |     13 |     0 |      2 |
| ODSP             | C05   |     11 |     0 |      1 |
| ODSP             | C06   |     15 |     0 |      1 |
| ODSP             | C07   |      4 |     0 |      1 |
| ODSP             | C08   |      4 |     0 |      1 |
| OfficeAIPlatform | C09   |      4 |     0 |      1 |
| OfficeAIPlatform | C10   |      8 |     0 |      1 |
| OfficeAIPlatform | C11   |      4 |     0 |      1 |
| OfficeAIPlatform | C12   |      4 |     0 |      1 |
| OfficeAIPlatform | C13   |      4 |     0 |      1 |
| OfficeAIPlatform | helix |      3 |     0 |      1 |
| Sydney           | C14   |      7 |     0 |      1 |
| Sydney           | C15   |      4 |     0 |      1 |
| OMRPremium       | CJ11  |      5 |     0 |      0 |
| —                | C00 C16 C17 CJ0–CJ10 | 0 | — | — |

**202 groups graded, 202 verdicts, 10 dirty on 2 boxes** — the same 10 as
2026-09-22 (C01: svreach1 · svbanner1 · tun1 · tun2 · restart-tunnel ·
mkuser · mkuser2 · pwecho · nxadmin; C02: c02tun). No new dirty group on
any of the 21 newly covered boxes.

`failed` is the service-side run status. 24 of the 33 failures are
`enabledevboxping-20260907` (v1, superseded by `…pingv2`, Succeeded).
C01's 8 failures are identical to 2026-09-22.

## Delta vs 2026-09-22 (`diff -r -I '^Dumped '`)

- ODSP C01–C08: bodies unchanged; only real change is
  `C06/base1789893203` status `NotStarted` → `Succeeded`.
- C09–C16, CJ0–CJ11, helix: new coverage (0922 was ODSP only).

## Leak classes — measured zero outside the redaction markers

| class                               | files |
|-------------------------------------|-------|
| relay IP literal                    |     0 |
| PEM private-key header              |     0 |
| JWT / JWE (`eyJ…`)                  |     0 |
| long base64 blob (≥80 chars)        |     0 |
| cleartext `$p='…'` password literal |     0 (every hit is a file path) |

## Scope honesty

Box READMEs for the empty boxes say "no groups retained *to this
identity*" — that is **UNMEASURED, not clean**. Nothing was deleted from
the service (HTTP 405); the unredacted bodies remain retained, which is
plan 23 item 7.1.

## Ports named in retained groups (undeletable history)

These appear only in groups ALREADY submitted; the service refuses delete
(HTTP 405), so they are retained history, not live config. The relay they
point at is gone (plan 23), so every tunnel port below is dead.

| port | box | form | files |
|------|-----|------|-------|
| 2301 | C01 | `-R 2301:localhost:22` (DIRTY) | tun2 |
| 2302 | C02 | `-R 2302:localhost:22` (DIRTY) | c02tun |
| 2303 | C03 | `-TunnelPort 2303` | 4 base* |
| 2303 | C04 | `-TunnelPort 2303` (early runs, collided with C03) | base1789126879, base1789128187 |
| 2304 | C04 | `-TunnelPort 2304` | 4 base* |
| 2305 | C05 | `-TunnelPort 2305` | 6 base* |
| 2306 | C06 | `-TunnelPort 2306` | 4 base* |
| 22   | C01, C03 | local sshd probe / `-LocalPort 22` fw rule | check-sshd, svreach1, svbanner1, diag1789164562, net1789137356 |

No 3389/5985/5986/443/8080/11434 anywhere. The retained DIRTY groups name
only the key PATH (`relay.key` under ProgramData ssh\fleet), never key
material (0 PEM hits above); that file is deleted fleet-wide (plan 23 item
3.3: RELAYDIR empty c01-c04, absent c00) and the relay is gone, so the path
is dead.

**CORRECTION 2026-09-29 — the mesh key IS in a retained group.** The
sentence above once said the fleet mesh key "is not referenced by these
groups". Wrong. `C02/c02tun` carries a full `RSA PRIVATE KEY` (scanner
fingerprint `c6bbe2e92c88baac`, 1614 chars) written as `relay.key`, and
that fingerprint is REPRODUCED by hashing the driver's live
`/root/.ssh/nx.rsa` body in the form the group used (lines joined with `|`,
leading and trailing `|`): `c6bbe2e92c88baac`, same length. So the key
written to disk as `relay.key` was the MESH key, and its unredacted body is
retained on the service and cannot be deleted (HTTP 405). "0 PEM hits" in the leak table
means zero in THIS redacted dump, not in the retained bodies. Deleting the
`relay.key` file did not remove it from the service. Only rotating `nx.rsa`
(plan 23 item 5.3) closes it.

### What the 10 DIRTY groups contain (scanner `kind`)

| class | groups | what |
|---|---|---|
| PRIVATE KEY | C02/c02tun | mesh key `nx.rsa` (above) |
| PASSWORD | C01 mkuser, mkuser2, nxadmin, pwecho | `nx` local-admin creation: SecureString literal + LocalUser password; pwecho echoed a 3-char value |
| RELAY IP | C01 svreach1, svbanner1, tun2; C02 c02tun | banned relay address |
| INDICATOR | C01 tun1, tun2, restart-tunnel; C02 c02tun | `relay.key` path, `fleet-tunnel` task name |

No VS Code / `code tunnel` group exists. `devtunnel` appears only in
C01 dtprobe1/dtcheck1/dtchk2 — read-only `Get-Command devtunnel` probes,
CLEAN, Succeeded.

## UPDATE 2026-09-29T18:40Z: delete + recreate empties the group list

Measured from c01 (`az devcenter dev customization-group list`, ODSP):

| box | groups in this dump (16:33Z) | groups after 18:27Z | state at 18:40Z |
|---|---|---|---|
| C02 | 8 (incl. `c02tun`, holds nx.rsa) | **0** | recreated, Provisioning |
| C03 | 41 | **0** | recreated, Provisioning |
| C07 | 4 | 4 | not touched (control) |
| C08 | 4 | 4 | not touched (control) |

The service no longer LISTS `c02tun`, so route (b) works for the API.
Untested: whether Dev Center keeps a copy on its side after deletion.
The key already leaked is still valid until nx.rsa is rotated (plan 23 item 5.3).

### Re-measured 18:45Z from c00 (its own `az login`); c01 recreated at 18:41Z

| box | before (dump) | now | state |
|---|---|---|---|
| C01 | 63 (9 dirty) | **0** | recreated 18:41Z, Provisioning |
| C02 | 8 (1 dirty: c02tun) | **0** | recreated 18:27Z, Provisioning |
| C03 | 41 | **0** | recreated 18:27Z, Provisioning |
| C04 | 13 | **0** | recreated 18:28Z, Provisioning |
| C05 | 11 | **0** | recreated 18:28Z, Provisioning |
| C06 | 15 | **0** | recreated 18:28Z, Provisioning |
| C07 | 4 | 4 | untouched (control) |
| C08 | 4 | 4 | untouched (control) |
| C00 | 0 | 0 | untouched |

After recreation, none of the 10 dirty groups (C01 x9, C02 x1) is listed.

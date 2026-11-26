# Dev Box customization config/scripts — full dump, 2026-09-22

What every box in this estate has ever **submitted** to the Dev Center
customization API, one file per group, bodies REDACTED. This is the
artifact class plan 23 goal **G5** is about: service-side state that
`git grep` cannot reach and that **cannot be deleted** (HTTP 405, no
cancel verb).

Produced by `bin/customization-dump.sh` (which now also runs
`bin/customization-scan-findings.py` on the **unredacted** body, so every
file carries its own verdict).

## Coverage

| box | groups | dirty | note                                  |
|-----|--------|-------|---------------------------------------|
| C01 |     63 |     9 | 5 relay + 4 cleartext-password groups |
| C02 |      8 |     1 | `c02tun` — PEM private key + relay IP |
| C03 |     41 |     0 |                                       |
| C04 |     13 |     0 |                                       |
| C05 |     11 |     0 |                                       |
| C06 |     15 |     0 |                                       |
| C07 |      4 |     0 |                                       |
| C08 |      4 |     0 |                                       |
| C00 |      0 |     — | no groups retained                    |
| C17 |      0 |     — | no groups retained                    |

**159 groups graded, 10 dirty on 2 boxes.**

Dirty groups, by name:

- `C01` (9): svreach1 · svbanner1 · tun1 · tun2 · restart-tunnel ·
  mkuser · mkuser2 · pwecho · nxadmin
- `C02` (1): c02tun

## Verified clean — all five leak classes are zero

Measured over all 161 files in this folder:

| class                       | files |
|-----------------------------|-------|
| cleartext account password  |     0 |
| relay IP address            |     0 |
| PEM private-key body        |     0 |
| long base64 blob            |     0 |
| JWT / JWE                   |     0 |

And the scanner provably **ran on every body**: per box, `dirty + clean
== total`, so a `0` is a measured zero and not a skipped file. The only
two files without a verdict are `C00/README.md` and `C17/README.md`, the
"no groups retained" placeholders, which have no body to grade.

## Three bugs this dump exists because of

All three produced a **false clean** — the worst output a security
analysis can give — and all three are fixed:

1. **The redactor was keyword-anchored.** It fired only when a keyword
   preceded the value, so a bare `$p='<literal>'` assignment passed
   through. The `nx` account password reached four archived files in
   cleartext.
2. **The scanner was never invoked.** `customization-dump.sh` had no
   reference to `customization-scan-findings.py` at all — every verdict
   in the previous archive came from a manual step, and a re-dump
   silently produced files with no verdict.
3. **The findings table reintroduced the relay IP.** The `RELAY IP` row
   printed the literal address, so a fully-redacted dump still shipped
   four copies of it — the scanner undoing the redactor. It now
   fingerprints the address instead, like the PEM rows always did.

Graded by `bin/customization-redact-test.sh` (13/13), whose mutation arm
asserts a no-op redactor **fails** the suite.

## Scope honesty

Ten boxes answered; the inventory carries **31**. The other 21 return no
groups *to this identity*, which is **UNMEASURED, not clean** (R-FLEET —
never read ten rows as a fleet verdict).

Nothing here was deleted from the service. Redaction applies to this
repo copy only; the unredacted bodies remain retained and readable to
any dataplane-token holder, which is exactly why plan 23 item 7.1 has to
choose between asking the service owners to expire them and replacing
the boxes.

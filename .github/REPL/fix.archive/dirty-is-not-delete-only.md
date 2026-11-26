# "Dirty" is not "delete-only" — the triage that decides which boxes die

MEASURED 2026-09-22 against the live customization API (all ten audited
boxes) and `fix.archive/devbox_config_20260922/`.

Plan 23's route (b) — replace the box — is irreversible and expensive.
The audit's `dirty` column is the input to that decision, and reading it
as the decision is how a fleet gets destroyed for nothing. **Dirty and
delete-only are different claims**, separated by two questions asked in
order.

## The two questions, in order

1. **Did the group PUBLISH A SECRET, or merely DESCRIBE A MECHANISM?**
   A retained log saying *"I enabled sshd"* is a record of something a
   teardown can remove. A log containing a private key is a disclosure
   that outlives the box.
2. **If it published a secret, is that secret ROTATABLE?**
   A rotated credential turns the retained log into a dead string.
   Deleting the box removes the *record*; rotation removes the
   *exposure*. Only an UNROTATABLE published secret makes deletion the
   only remedy.

Plan 23 already states half of this in item 7.1:
> deleting a box removes the LOG, not the LEAK.

## The fleet, triaged

| box | groups | dirty | published a secret | delete-only |
|-----|--------|-------|--------------------|-------------|
| C01 |     63 |    17 |                  9 | no — all rotatable |
| C02 |      8 |     3 |                  1 | no — all rotatable |
| C03 |     41 |    10 |                  0 | **no — mechanism only** |
| C04 |     13 |     1 |                  0 | **no — mechanism only** |
| C05 |     11 |     0 |                  0 | clean |
| C06 |     15 |     0 |                  0 | clean |
| C07 |      4 |     0 |                  0 | clean |
| C08 |      4 |     0 |                  0 | clean |
| C00 |      0 |     — |                  — | no groups retained |
| C17 |      0 |     — |                  — | no groups retained |

**31 dirty groups; 10 published a secret; 0 boxes are provably
delete-only.**

### C03 and C04 are dirty and NOT delete-only

Their 11 groups are mechanism records only — key installs
(`ik1789189637`, `kk1789189804`, `st1789189850`, `w1789189699`),
`cluster-instkey` registrations (`tk1789189903`, `t21789190025`,
`ck1789190211`), and base64 `provision.ps1` payloads invoked with
`-TunnelPort` (`base1789136775`, `base1789167309`, `base1789175106`,
`base1789199811`).

Phase 3's teardown removes the mechanism. The log then records something
that is no longer present — which is a defensible position, and the same
one 23-D1 already takes about the git history.

### The 10 that DID publish a secret — and why each is still rotatable

| material            | remedy                        | delete needed |
|---------------------|-------------------------------|---------------|
| cleartext password  | item **7.4** rotates it       | no            |
| RSA private key     | item **5.3** rotates `nx.rsa` | no            |
| relay IP            | host decommissioned (23-D1)   | no            |
| `relay.key` (path)  | nothing to rotate — a string  | no            |
| `fleet-tunnel` (name) | nothing to rotate — a string | no           |

- cleartext `nx` password — `mkuser` · `mkuser2` · `nxadmin` · `pwecho`
- RSA private key (+ relay IP + `relay.key`) — `c02tun`
- relay IP — `svbanner1` · `svreach1` · `tun2`
- `relay.key` path — `tun1` · `tun2`
- `fleet-tunnel` name — `restart-tunnel`

`relay.key` and `fleet-tunnel` are the easiest to misread: the scanner
flags them as INDICATORs, and they are — but an indicator is a *name*,
not a credential. There is no secret in the string `relay.key`.

## So what does deletion actually buy?

Removing the **record**, not the **exposure**. That is worth something
to the investigation's own scan, and nothing to the credential.

The ordering follows directly, and it is the reverse of the intuitive one:

1. **ROTATE FIRST** (items 7.4 then 5.3). Until they run, C01 and C02
   carry *live* credentials in logs readable to any dataplane-token
   holder. This is the urgent item and it is independent of any delete
   decision.
2. **THEN measure route (b)** (item 7.1b). It is **UNVERIFIED** that
   deleting a dev box voids its customization log at all. If it does
   not, deletion buys nothing for G5 and every box should be repaired
   in place.
3. **THEN, if ever, delete** — and never C01 first: it holds one of only
   two Windows `az` logins and is plan 24's live jump box. Deleting it
   before a replacement control plane is proven green ends the plan
   mid-Phase-7, with the credential still live on all 31 boxes.

## The trap this note exists to prevent

The audit table makes C01 (17 dirty) look like the obvious box to
destroy. It is simultaneously:

- the box whose dirt is **entirely rotatable**,
- one of two boxes holding an `az` login,
- plan 24's jump box.

Destroying it is the most expensive possible action and fixes the least.
Grade the *material*, not the count.

## Scope honesty

Ten boxes answered; the inventory carries **31**. The other 21 return no
groups *to this identity*, which is **UNMEASURED, not clean**.

## Evidence

- Fleet audit: 159 groups, 31 dirty on 4 boxes.
  [`fix.archive/customization-group-audit-2026-09-22-FLEET.md`]
- Secret-bearing groups carry a `### Scanner findings` table; mechanism-only
  groups do not. [`fix.archive/devbox_config_20260922/C03/tk1789189903.md`]
- "deleting a box removes the LOG, not the LEAK."
  [`.github/REPL/23.remove.relay.org.txt` item 7.1]
- Route (b) is unverified until 7.1b measures it.
  [`.github/REPL/23.remove.relay.org.txt` item 7.1b]
- C01 holds an `az` login and is plan 24's jump box.
  [`.github/REPL/23.remove.relay.org.txt` item 7.1 EXCLUDED column]

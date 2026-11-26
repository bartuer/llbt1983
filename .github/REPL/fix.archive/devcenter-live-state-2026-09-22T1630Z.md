# Dev Center LIVE state — REST API, 2026-09-22T16:30Z

Queried directly against the Dev Center **dataplane** as
`bazhou@microsoft.com` from `CPC-bazho-RP0DF` (WSL → Windows interop →
`az devcenter dev`). Project `ODSP`. This is the service's own view, not
the repo's copy of it.

## The estate as the API sees it

| box | power   | groups | Succeeded | Failed | NotStarted |
|-----|---------|--------|-----------|--------|------------|
| C01 | Running |     63 |        55 |      8 |          0 |
| C02 | Running |      8 |         7 |      1 |          0 |
| C03 | Running |     41 |        31 |     10 |          0 |
| C04 | Running |     13 |        11 |      2 |          0 |
| C05 | Running |     11 |        10 |      1 |          0 |
| C06 | Running |     15 |        13 |      1 |      **1** |
| C07 | Running |      4 |         3 |      1 |          0 |
| C08 | Running |      4 |         3 |      1 |          0 |
| C00 | Running |      0 |         — |      — |          — |
| C17 | Running |      0 |         — |      — |          — |

**10 boxes, all Running. 159 retained groups. 25 Failed. 1 NotStarted.**

## Three things this run establishes that the archive could not

### 1. "31 boxes" is an INVENTORY number, not a dataplane number

`az devcenter dev dev-box list` returns **10**. The other 21 in
`fix.archive/inventory.tsv` are not merely "clean" — they are **not
visible to this identity at all**, so no dataplane query can reach their
customization history. Every audit in this plan is scoped to these ten,
and the scope caveat is a hard limit, not politeness.

### 2. The 405 is structural, not a quirk of one call

`az devcenter dev customization-group --help` exposes exactly three
verbs:

```
create : Create a customization group.
list   : List customization groups on the dev box.
show   : Get a customization group.
```

There is **no `delete` and no `cancel`**. The plan's "DELETE returns HTTP
405, there is no cancel verb" is confirmed at the CLI surface: a submitted
group is append-only by design. Route (a) — asking the service owners to
expire them — is not a preference; it is the only API-shaped lever.

### 3. C00 is empty LIVE, which is what makes 23-D5 real

C00 is `Running` with **zero** retained groups, while C01 carries 63. A
box does not need a single submitted customization to be a working fleet
member. That is decision 23-D5 measured on the service rather than
inferred from a dump.

## The problem groups, confirmed live

All 31 dirty groups exist on the service with the status below. Nothing
here is stale-archive: every name was re-read from the API this run.

**C01 — 17 dirty of 63**

| group | status | why dirty |
|-------|--------|-----------|
| `mkuser` | Succeeded | cleartext `nx` password |
| `mkuser2` | Succeeded | cleartext `nx` password |
| `nxadmin` | Succeeded | cleartext `nx` password |
| `pwecho` | Succeeded | password echoed to the log |
| `c02tun`-class → `tun1` | Succeeded | `relay.key` path |
| `tun2` | Succeeded | relay IP + `relay.key` |
| `svreach1` | Succeeded | relay IP |
| `svbanner1` | Succeeded | relay IP |
| `restart-tunnel` | Succeeded | `fleet-tunnel` name |
| `key1` | Succeeded | fleet key → `administrators_authorized_keys` |
| `who1` | Succeeded | reads that key store |
| `sshdlog2` | Succeeded | reads that key store |
| `winssh2` | Succeeded | adds `OpenSSH.Server` capability |
| `min1` | **Failed** | enables + starts sshd |
| `min2` | Succeeded | enables + starts sshd |
| `prov1` | **Failed** | sshd + key |
| `prov2` | **Failed** | sshd + key |

**C02 — 3 dirty of 8**

| group | status | why dirty |
|-------|--------|-----------|
| `c02tun` | Succeeded | **RSA PRIVATE KEY** + relay IP + `relay.key` |
| `c02user` | Succeeded | creates `nx`, adds to Administrators |
| `c02cap` | Succeeded | adds `OpenSSH.Server` capability |

**C03 — 10 dirty of 41**

| group | status | why dirty |
|-------|--------|-----------|
| `base1789136775` | Succeeded | base64 `provision.ps1` `-TunnelPort 2303 -DoWsl` |
| `base1789167309` | Succeeded | same |
| `base1789175106` | Succeeded | same |
| `st1789189850` | Succeeded | writes `fleetkey.pub` |
| `tk1789189903` | Succeeded | registers `cluster-instkey` |
| `ik1789189637` | **Failed** | distro `authorized_keys` install |
| `kk1789189804` | **Failed** | distro `authorized_keys` install |
| `w1789189699` | **Failed** | reads distro `authorized_keys` |
| `t21789190025` | **Failed** | registers `cluster-instkey` |
| `ck1789190211` | **Failed** | probes the instkey residue |

**C04 — 1 dirty of 13**

| group | status | why dirty |
|-------|--------|-----------|
| `base1789199811` | Succeeded | base64 `provision.ps1` `-TunnelPort 2304 -DoWsl` |

## The live blocker: C06 `base1789893203`

```
name   = base1789893203
status = NotStarted
start  = never
tasks  = []
```

It has **never started** and is still queued. A stale queued group blocks
later work on that box
(`fix.archive/rest-run-silent-failure-and-poisoned-queues.md`), and it
cannot be cancelled — there is no verb. **C06 must not be re-provisioned
until this drains or the box is replaced.** It is the one item on this
page that blocks a *future* action rather than recording a past one.

## Failed is not clean, and not dirty either

**25 groups Failed across the fleet.** A Failed group still retains its
log, so it is graded on the same footing as a Succeeded one — six of the
31 dirty groups are Failed (`min1`, `prov1`, `prov2`, `ik…`, `kk…`,
`w…`, `t2…`, `ck…`). A failed run that *echoed a password before
failing* has published it just as completely as one that succeeded.

## What this does NOT change

Nothing was deleted, cancelled or modified. The API offers no verb that
could. The routing conclusion from
`fix.archive/dirty-is-not-delete-only.md` stands unchanged: **zero boxes
are provably delete-only**, because every published secret is rotatable
(items 7.4 and 5.3) and C03/C04 carry mechanism records only.

The order stays **rotate → measure (7.1b) → maybe delete**.

## Evidence

- 10 boxes, all Running, 159 groups. [`az devcenter dev dev-box list`, 2026-09-22T16:30Z]
- No delete/cancel verb exists. [`az devcenter dev customization-group --help`]
- C00 retains zero groups while C01 retains 63. [`customization-group list --dev-box C00`]
- `base1789893203` is NotStarted with no tasks. [`customization-group list --dev-box C06`]
- Per-box dirty counts match the audit exactly (63/8/41/13).
  [`fix.archive/customization-group-audit-2026-09-22-FLEET.md`]

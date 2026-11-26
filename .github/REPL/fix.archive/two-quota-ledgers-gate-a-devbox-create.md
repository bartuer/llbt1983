# Two independent ledgers gate a Dev Box create — and `usages` only reports one

MEASURED 2026-09-20, plan 20 Phase 2.

## The claim that was wrong

Plan 20 Phase 1 measured quota carefully, warned itself off the obvious
mistake, and still approved a create that could not succeed.

```
ODSP  southeastasia  general_i_v2  used=44048  limit=44312  free=264  boxes32=8
```

Eight 32-core boxes of room. The create was rejected anyway:

```
ERROR: (DevBoxUsageExceeded) Creating the Dev Box would exceed the
project-level limits for the user.  Delete some of the user's other Dev
Boxes within the project.  Current usage: 10. Limit: 10.
```

## Two ledgers, and only one is served by an API

| ledger | scope | source | value for ODSP |
|--------|-------|--------|----------------|
| vCPU, per SKU family | subscription + region | `.../locations/<region>/usages` | free = 264 (8 boxes) |
| **box COUNT** | **per user, per project** | **no endpoint — only the create rejection** | **10 / 10, free = 0** |

The second is a Dev Center *project setting*. It appears in no `usages`
response, so a quota checker built from that endpoint alone is
structurally incapable of seeing it. It surfaces only when a create is
attempted, or by counting `dev-box list`.

## The trap inside the trap

Phase 1 had already written a `:trap:` about this axis and got it
backwards in a way that reads as correct:

> `general_i_v2` IS A FAMILY, NOT A SKU. … Reading "1 box free" from a
> box COUNT is wrong; the unit is vCPU.

That warning is true *about the vCPU ledger* — and it actively steers you
away from the box count, which is the limit that actually binds. Both
statements are true at once:

- you cannot derive vCPU room from a box count;
- you cannot derive project room from vCPU at all.

## Count what EXISTS, not what RUNS

The limit counts boxes that exist. ODSP's 10 include CI01 and CI02, both
`Hibernated`. Grading on `powerState` reports 8 and re-approves the
failing create.

Consequence for transfers: **deallocate does not return a slot; only
delete does.** "Deallocate in one region, reregister in another" — the
natural framing — is therefore not a move. Deallocate frees compute,
delete frees count, and they are different operations with different
blast radii.

## Why this broke the plan's safety property, not just a step

Plan 20's whole design was create-before-delete, so a failed create costs
nothing. That property silently assumes **source and target draw on
different ledgers**. CI01 (source) and C17 (target) were both in project
ODSP, so the source had to be released before the target could exist —
the exact order the plan forbade.

A same-project transfer cannot be made safe by ordering. The rollback has
to come from somewhere else (a snapshot, a spare slot, or a different
target project).

## The fix

`fleet.py quota` now emits both ledgers, and the acceptance test is that
they **disagree**:

```
ODSP southeastasia general_i_v2  used=44048 limit=44312 free=264 boxes32=8
ODSP (per-user)    devbox_count  used=10    limit=10    free=0   boxes32=0
```

Agreement would prove nothing; the disagreement is the signal. Counted
from `v_live()` so hibernated boxes still consume slots.
`PROJECT_BOX_LIMIT` is a named constant carrying its provenance and is
overridable, since a project may be configured with a different value.

## Generalisation

When a create fails against a quota you "already checked", ask which
*scope* the limit lives at before re-reading the number. Azure Dev Box
has at least three: subscription+region vCPU, per-user-per-project box
count, and per-pool capacity. A number from the wrong scope is not a
close approximation — it is unrelated, and it is confident.

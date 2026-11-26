# `fleet-mesh-keys.sh` on the DRIVER deletes every non-fleet ssh block

**MEASURED 2026-09-24. This is a regression I caused and then found —
recorded because the script is the right tool, the loss is silent at the
moment it happens, and the next person to run it fleet-wide will hit it.**

## What happened

`fleet-mesh-keys.sh` ships each box the private mesh key plus a peer
config **generated from `fleet-ips.json`**. That generation is the whole
point: a hand-written peer list goes stale the first time a box is
rebuilt, and it goes stale silently.

But `fleet-ips.json` contains **only fleet boxes**. So when the script's
box list includes the driver itself, the driver's `~/.ssh/config` is
replaced by a file that can only describe fleet boxes — and every block
that is *not* one vanishes:

```
sea     the jump host — the ONLY route to two regions
helix   eastasia, reachable only via sea
cj00    japaneast, reachable only via sea
c17 / c17wsl        the user-supplied C17 spelling
m5-72 / m5-73 / m5-75   the bare stems `-b` and recipes use
```

`ssh helix` then fails with `Could not resolve hostname helix` — which
reads like the tunnel died, not like a config was overwritten.

## Why it was not obvious

The script **does** warn and **does** back up:

```
c02 CFG_WILL_DROP 55 aliases: C01 C01u C01win ... devcontainer helix helixwin helixwsl host
```

Two reasons that warning did not land:

1. It scrolled past inside a 10-box fan-out, one line among many, and
   every box printed a reassuring `key=600 cfg=600 ... writers=1`
   **after** it.
2. The dropped names on the BOXES were mostly junk worth dropping
   (`C01u`, `helixwin`, stale uppercase duplicates). The same warning on
   the **driver** meant something completely different, and the line
   looks identical.

:trap: **A WARNING THAT IS USUALLY BENIGN IS A WARNING THAT WILL BE
IGNORED WHEN IT IS NOT.** `CFG_WILL_DROP` is correct and useful on a
box; on the driver it is a data-loss notice. Same text, different
severity, no distinction in the output.

## How it was found — and how nearly it was not

Not by a failing gate. Every stage gate stayed green, because the gates
append `wsl`/`win` to the box name and those blocks were regenerated
fine. The fleet was healthy and fully reachable throughout.

It surfaced only when a claim was being *verified*: "helix could reach
the Dev Center dataplane" (for the box-numbering question, `26-I1`).
Testing that claim ran `ssh helix` — which failed to resolve.

:trap: **THE LOSS IS INVISIBLE TO EVERY CHECK THAT ONLY TOUCHES THE
FLEET.** `fleet-ssh.sh`, `box-ready.sh`, `service-ready.sh`,
`harness-ready.sh` and `matrix` were all green with `sea`, `helix` and
`cj00` gone. Nothing in the regular sweep dials a jump host, so nothing
noticed the estate had lost two whole regions.

## Recovery

The backup is written before the overwrite:

```
/root/.ssh/config.pre-mesh
```

Restore by **appending** the missing blocks — never by copying the
backup over the new file, which would throw away the freshly generated
peer map:

```bash
for h in sea helix cj00; do
  awk -v h="$h" '$1=="Host" && $0 ~ ("(^| )" h "( |$)"){f=1} f&&NF{print} f&&!NF{exit}' \
      ~/.ssh/config.pre-mesh
done >> ~/.ssh/config
```

Bare stems are cheaper to re-add as extra names on the generated block
than as new blocks:

```
Host m5-72wsl m5-72
Host m17wsl m17 c17 c17wsl
```

Verify by **connecting**, not by resolving — `ssh -G` succeeds on a
block that points nowhere:

```
sea    iZt4n80hlir7niq0fded6tZ
helix  CPC-bazho-DOABL
cj00   CPC-bazho-P6KXE
```

## The durable fix (not yet applied)

Either of these would remove the hazard:

1. **Do not include the driver in `FLEET_MESH_BOXES`.** The driver does
   not need a generated peer map — it already has one, hand-curated,
   with the jump blocks in it. This is the one-line answer.
2. **Make the script merge rather than replace on the driver** —
   preserve any block whose name is not in `fleet-ips.json`.

Option 1 is the `kiss` choice and needs no code change; option 2 is
safer for someone who does not know the rule. Until one lands, the rule
is: **`~/.ssh/config` on the driver is hand-curated state; run the mesh
generator against BOXES, not against the box you are sitting on.**

## Related

- `ssh-config-is-shared-mutable-state.md` — the same file, a different
  way to lose it (two sessions writing concurrently)
- `sea-jump-client-config.md` — the durable copy of the jump blocks; it
  already says "this file is the durable copy, `~/.ssh/config` is not",
  and this is exactly the failure that sentence was written for

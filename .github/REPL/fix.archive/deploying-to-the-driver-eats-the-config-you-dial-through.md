# Deploying a config to the driver eats the file every later hop reads

**2026-09-25.** A single failed write turned into **five healthy boxes
reported as dark**, in one table, with the boxes named as the culprit.

## The table that lied

    BOX    RESULT     DETAIL
    c00    FAILED     append failed
    c01    dark       no ssh -- cannot deploy
    c02    dark       no ssh -- cannot deploy
    c03    dark       no ssh -- cannot deploy
    c04    dark       no ssh -- cannot deploy
    c05    dark       no ssh -- cannot deploy
    c17    ok         c09wsl -> 10.30.5.155

Read straight, that is a region falling over mid-run. It is not.

## What actually happened

`ssh-config-deploy.sh` strips its generated region, then appends a fresh
one. Target `c00` **is the driver**. So the strip removed the region from
the file the script itself dials through, the append then failed, and
every subsequent target was resolved against a config that no longer had
`cNNwsl` blocks in it.

The control that settles it — the boxes answered the whole time:

    ssh -G c03wsl        ->  hostname c03wsl     <- UNRESOLVED
    10.30.5.71:2200      ->  OPEN                <- the box is FINE

**Only the alias was gone.** `c17` succeeded because it happened to be
ordered after the failure but was dialled by an address still cached in
that shell's already-open connection.

## Why it is worse than an ordinary bug

A self-write failure is **self-concealing**: the mechanism that would
report it correctly is the thing that broke. And its symptom —
`no ssh -- cannot deploy` — points at the network and the remote box,
which is where an operator will spend the next hour.

This is the same shape as `mesh-keys-regen-drops-the-jump-blocks.md`,
where a regen against the driver destroyed `sea`, `helix` and `cj00` and
`ssh helix` then failed with "Could not resolve hostname" — reading like
a dead tunnel rather than a lost config.

## The fix, and why "skip self" is not enough on its own

    SELF_IPS=$(ip -4 -o addr show | ...)
    _bip=$(_fleet_ip_lookup.py fleet-ips.json "$b")
    if [ -n "$_bip" ] && printf '%s\n' $SELF_IPS | grep -qxF "$_bip"; then
        printf '%-6s %-10s %s\n' "$b" "self" "use ssh-config-render.sh --apply"
        continue
    fi

Two properties matter:

1. **Identify self by ADDRESS, not by name.** The driver answers to `c00`
   *and* `m00`, and its hostname is neither. A name check misses.
2. **Say `self` in the row.** A silent skip is how a box gets left
   behind — the same reason the renderer emits a named comment for
   C14-C16 rather than omitting them.

The driver's own config is maintained by `ssh-config-render.sh --apply`,
which is idempotent, writes the identical region, and involves no ssh at
all. So deploying to self over ssh buys nothing and risks the run.

## The rule

**A tool that rewrites its own transport must never target the host it
is running on.** Before shipping any fan-out that writes config, ask:
*is the file I am replacing the one my next hop reads?* If yes, that
host is not a target — it is the caller, and it gets the local path.

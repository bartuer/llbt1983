# The bootstrap scripts re-add the exact key the teardown removes

**2026-09-23.** Asked what `box-bootstrap.sh` would do if run on helix
mid-remediation. The answer is mostly "no-op" — and one thing that is
not, which would silently undo part of the cleanup.

## `bin/fleet.pub` IS the key under removal

```
$ ssh-keygen -lf bin/fleet.pub | awk '{print $2}'
SHA256:tfMXq7EYMjsoZuOB5++chGKcWlwD32SwG6kC8yG0bfA

$ grep FleetKeyFingerprintB64 bin/relay-teardown.ps1
  'tfMXq7EYMjsoZuOB5++chGKcWlwD32SwG6kC8yG0bfA'
```

Byte-identical. The checked-in public key that `box-bootstrap.sh`
installs by default is the **same shared fleet key** the teardown deletes
from `administrators_authorized_keys`, and the same one named in the
2026-09-21 security ruling ("remove the shared `nx` local admin **and the
fleet key**").

## Five scripts can put it back

| script | re-imports Windows store | adds `fleet.pub` |
|---|---|---|
| `bin/box-bootstrap.sh` | yes | **yes** |
| `bin/provision-wsl.sh` | yes | — |
| `bin/fleet-wsl-init.sh` | yes | — |
| `bin/fleet-mesh-keys.sh` | yes | — |
| `bin/provision.ps1` | writes it | — |

`box-bootstrap.sh:212` is the one to know:

```bash
[ -f "$AKWIN" ] && tr -d '\r' < "$AKWIN"      # AKWIN = the WINDOWS store
... | sort -u > /root/.ssh/authorized_keys.new
```

So it copies the **Windows** key store into the **distro** store. That is
the two-store problem plan 23 item 3.7 records from the other direction:
cleaning one leaves the other logging in, and here a routine bootstrap
re-links them.

## :trap: the "already provisioned" guard does NOT catch this

```bash
systemctl list-unit-files | grep -qE '^(lserver|container-up|wwwrootsdx-mcp)'
  -> "this box already carries stage-2 services -- it is NOT bare."  exit 3
```

MEASURED on helix: **the guard does not trip.** helix runs none of those
three units, so it is classified *bare* and the script runs in full — no
`BOX_BOOTSTRAP_FORCE` required. The guard tests for *stage-2 services*,
which is a proxy for "is this box live", and helix is a live box that
happens not to run them. A proxy that is wrong on the one box you are
standing on is worth knowing about before you lean on it.

## What it would actually change on helix (measured, not predicted)

| step | state here | effect |
|---|---|---|
| merge `authorized_keys` | 9 keys, fleet key present **×2** | no-op *today* |
| sshd on 2200 | already LISTEN | no-op |
| `bazhou` user + sudoers | uid 1001 exists | no-op / rewrites drop-in |
| `wsl-keepalive` unit | `not-found` | **writes + enables** a new unit |
| `/etc/wsl.conf` | — | may append `[boot] systemd=true` |
| every `systemctl` call | PID 1 is `init(Ubuntu)` | **fails silently** (`2>/dev/null \|\| true`) |

## The ordering rule this produces

The hazard is not "today", it is **after**:

- run it **before** the teardown → harmless, the key is already there
- run it **after** the teardown → **re-adds `tfMXq7EY…`** and re-imports
  whatever the Windows store still holds

**So: no bootstrap/provision script may be run on a box after that box
has been torn down, until `fleet.pub` is rotated.** The teardown is not
idempotent against its own provisioner.

The clean fix is to rotate the key (plan 23 item 5.3 owns this) so that
`fleet.pub` is no longer the credential under review. Until then the
ordering rule above is the whole mitigation, and it is a human rule
rather than an enforced one — which is exactly the shape this repo's
own R-rules say to distrust.

## One more caveat specific to helix

`/proc/1/comm` is `init(Ubuntu)`, not systemd. The script would append
`systemd=true` to `/etc/wsl.conf` and report *"needs `wsl --shutdown` to
take effect"*. On helix that shutdown kills the distro the operator is
working inside — including any agent session. Not destructive to data,
but it ends the session that issued it.

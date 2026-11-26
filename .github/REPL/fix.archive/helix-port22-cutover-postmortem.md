# helix port-22 cutover: how I took helix's WSL sshd down

Measured 2026-09-09. Written because **both** failures here are structural
and will recur: one is a rebuild-hostile secret, the other is a port whose
identity nobody had checked.

## What was asked

> "we find c01win and c02win connection pretty stable, let's make helix ssh
> connect same way"

Correct diagnosis, and the mechanism was already documented in
`reverse-ssh-tunnel-lifecycle.md`:

| | supervisor | survives reboot? |
|---|---|---|
| C01 / C02 | Task Scheduler, `fleet-tunnel`, SYSTEM, at boot | yes |
| helix | `emacs --daemon -> bash -> bash -> autossh` | **no** |

Verified live before touching anything — helix's autossh had a parent chain
ending at `emacs --daemon`, and had restarted minutes earlier.

## What worked

Registering `fleet-tunnel` on helix, matching C01's task definition exactly
(SYSTEM / boot trigger / `PT1M` restart / 999 / `IgnoreNew` / `PT0S`). Once
the emacs-child autossh was stopped, the task carried traffic:

```
relay 2323 -> hostname  = CPC-bazho-DOABL
relay 11434 -> /v1/models = 200, catalog served
owner       = NT AUTHORITY\SYSTEM
```

## Failure 1 — the ACL that reads as a rejected key

I granted the relay key `SYSTEM:F` only. ssh then reported:

```
Load key "C:\ProgramData\ssh\fleet\relay2.key": Permission denied
root@47.77.236.244: Permission denied (publickey,password)
```

That reads as **"the server rejected my key"**. It is not — the *client*
could not read the file. The measured C01 reference is:

```
BUILTIN\Administrators:(F)
NT AUTHORITY\SYSTEM:(F)
```

**Copy the reference ACL; do not invent a tighter one.** Too tight fails in
a way that points at the wrong end of the connection.

## Failure 2 — `:22` was not the Windows sshd (this is the one that broke it)

`ssh nx@helix` returned a password prompt. The cause was **not** the account
(though `nx` was genuinely absent and had to be created, `provision.ps1`
stage 3a). It was the port:

```
sshd_config                 Port 2200          <- the WINDOWS daemon
Get-NetTCPConnection :22    PID=wslrelay       <- WSL localhost-forwarding
ssh -p 22 root@127.0.0.1 'uname -s'  -> Linux  <- it is the DISTRO
```

So the tunnel published `2323 -> 127.0.0.1:22`, which reached **WSL**, where
the local account `nx` does not exist — hence the password fallback.

**Both ports being open proves nothing about which OS answers. Ask `uname`.**
A `Test-NetConnection` success is a TCP fact, not an identity.

### Why helix differs from C01 at all

| | helix (before) | C01 |
|---|---|---|
| `.wslconfig` | **absent** -> NAT mode | `networkingMode=mirrored` |
| `:22` owner | `wslrelay` | Windows `sshd` |
| Windows sshd | `Port 2200` | `Port 22` |
| WSL sshd | `:22` | `:2222` |

In NAT mode WSL claims 22 via localhost forwarding. That is the whole
divergence.

### The break

The cutover ran as SYSTEM through Task Scheduler, and hit the wall this repo
already documents:

```
wsl --shutdown  ->  Wsl/WSL_E_LOCAL_SYSTEM_NOT_SUPPORTED
```

**SYSTEM cannot run `wsl` — for any verb.** So `wslrelay` never released
`:22`, the distro never came back under mirrored networking, and its sshd
never restarted. Net result: helix's WSL sshd down, reachable on no port.

`wsl --shutdown` must run as a **real user with a profile** (the same S4U
split that forces `fleet-tunnel` and `wsl-fleet-anchor` to be two tasks with
two principals).

## Failure 3 — the container rebuild that erased the way back in

While diagnosing, this devcontainer was recreated. Its `~/.ssh` reverted to
the image default:

```
relay2                  GONE     (generated in-container 2026-09-08, never
                                  committed -- correctly, it is a secret)
nx.rsa                  Sep 23 2025 image key, no longer authorized
config                  a July version, mode 777 -> "Bad owner or permissions"
cm-* control sockets    gone
```

So every path to helix AND to the fleet died at once, and the relay key
cannot be regenerated from here — `sv` only accepts the key already
installed on it.

**This is the real design gap.** The rotation write-up in plan-01 3.9 notes
"I broke my own access doing this" and added two controls. Those controls do
not cover a *host rebuild*, because they assume the container survives.

### Consequence for the plan

A secret that exists **only** inside a rebuildable container is a
single-rebuild outage for the whole fleet. The fix is not to commit it — it
is to keep the private half where the box's own lifecycle protects it
(`C:\ProgramData\ssh\fleet\` already does this for the tunnel) and to have a
documented re-enrolment path that does not require prior access.

## Recovery, from a session that HAS a shell on helix's WSL

```bash
# 1. bring the distro's sshd back (it is configured, just not running)
sudo service ssh start || sudo /usr/sbin/sshd
ss -tln | grep -E ':(22|2222) '

# 2. finish the port swap as a USER, not SYSTEM
wsl.exe --shutdown            # from Windows, or via interop as the human
# then, on Windows: Restart-Service sshd   (sshd_config is already Port 22)
```

Backups left in place: `C:\ProgramData\ssh\sshd_config.bak-2200`.
Tasks registered: `fleet-tunnel` (keep), `fleet-rescue` and `cutover-once`
(both disposable — delete once helix is healthy).

## Rules earned

1. **Never move a live sshd's port from the session that depends on it.**
   Stage the change, verify a second independent path, then cut over.
2. **`wsl` is unavailable to SYSTEM. Every verb.** Anything touching the
   distro needs a user principal.
3. **Ask a port what OS it is.** `uname`, not a TCP probe.
4. **Copy a working reference ACL**; a tighter one fails misleadingly.
5. **A secret that lives only in a container dies with the container.**

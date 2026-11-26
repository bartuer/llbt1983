# Fleet transport performance — what actually costs time

Every number here was measured on C01/C02 (10.30.0.0/17, southeastasia)
on 2026-09-08, with repeats. Where I state a cause, I A-B tested it.

## The headline

| path                                | cold    | reused    |
|-------------------------------------|---------|-----------|
| container → C01 (3 hops, via relay) | 7206 ms | 811 ms    |
| C01 → C02 (direct, same subnet)     | 115 ms  | **13 ms** |

Box-to-box is **550× faster** than going out and back through the relay.
Any tool that fans out ACROSS boxes must use the mesh; only the jump-in
path may touch `sv`.

## 1. `UsePAM no` — the single biggest server-side win (253 → 114 ms)

A-B-A tested, so this is causation and not a coincidence of ordering:

|                        | 10 cold connects, avg |
|------------------------|-----------------------|
| `UsePAM no`            | 118 ms                |
| `UsePAM yes`           | 288 ms                |
| `UsePAM no` (restored) | 114 ms                |

~170 ms per connection. Where it goes:

- **`pam_systemd.so`** — a synchronous **D-Bus round-trip to
  `systemd-logind`** on every connect, creating a session object, cgroup
  and scope unit. A bare `loginctl` call alone measures ~11 ms.
- **`pam_motd.so`, called twice** — regenerates the Ubuntu banner
  ("System load… Usage of /…") per login by running
  `/etc/update-motd.d/`: **383 ms cold**, ~103 ms warm.
- plus `pam_loginuid`, `pam_limits`, two `pam_env`, `pam_selinux`.

None of it earns its place here: single-user WSL boxes on a private
subnet, reached only through a restricted relay. We are not tracking
login sessions or printing a welcome banner to a script.

## 2. Ciphers do NOT affect handshake latency

| kex/cipher                       | connect |
|----------------------------------|---------|
| default (`mlkem768x25519`)       | 260 ms  |
| `aes128-gcm`                     | 251 ms  |
| `chacha20-poly1305`              | 253 ms  |
| `curve25519` (drop post-quantum) | 246 ms  |

All within noise (~5%). **Ciphers govern bulk throughput, not session
setup.** Tune them for rsync, not for fan-out.

## 3. Bulk throughput — 512 MB over the mesh, best of 3

| cipher                   | MB/s    |
|--------------------------|---------|
| `aes128-gcm@openssh.com` | **429** |
| `aes256-gcm@openssh.com` | 398     |
| `aes128-ctr`             | 388     |
| `chacha20-poly1305`      | 317     |

`aes128-gcm` wins: AES-NI accelerated on these x86 cores, and still
authenticated encryption — speed without a broken cipher.

**Take best-of-N, not a single run.** A first pass ranked `aes256-gcm`
(366) above `aes128-gcm` (256), which is backwards. Single runs on a
shared VM measure noise.

## 4. Multiplexing is the whole jump-in optimisation

The relay path is three stacked handshakes. Raw TCP to `sv` is 328 ms,
but a full ssh is 2214 ms — the rest is handshake, paid per hop:

```
-> sv only     2214 ms
-> C01win      4737 ms   (+2.5 s Windows sshd)
-> C01 (WSL)   7069 ms   (+2.3 s WSL hop)
```

`ControlMaster auto` + `ControlPersist 10m` pays that **once**: 7206 ms
cold → 811 ms reused. We cannot tune `sv` (forwarding-only key, no
shell), so not re-handshaking is the only lever there.

## 5. The Windows hop costs ~560 ms per command, and cannot be removed

Even fully multiplexed:

|                   | per exec |
|-------------------|----------|
| `sv` (1 hop)      | 327 ms   |
| `C01win` (2 hops) | 890 ms   |
| `C01` (3 hops)    | 811 ms   |

The mux socket itself answers in **17 ms**, so this is not network — it
is **Windows process creation**. `DefaultShell` is unset, so sshd spawns
`cmd.exe` per command, measured at **~206 ms per spawn**.

There is no PAM-style switch for this. The conclusion is architectural:
**do Windows work in batches, not in loops.** One script over
`fleet ssh --box <b>win` beats twenty small commands.

## 6. A claim I had to retract

I recorded that `UserKnownHostsFile /dev/null` cost +50 ms/connect
(315 vs 263 ms) and set the mesh config to avoid it. **That was wrong.**
The two readings came from either side of the `UsePAM` change, so I
credited PAM's saving to known_hosts. Re-measured A-B-A-B with PAM held
constant:

```
cached 115ms | devnull 114ms | cached 114ms | devnull 115ms
```

No difference. `StrictHostKeyChecking no` likewise changes nothing
(113–116 ms across four variants).

A per-fleet `known_hosts` file is still worth keeping, for an
**operational** reason rather than a performance one: reprovisioned boxes
change host keys, and a dedicated file absorbs that churn without
polluting the real `known_hosts` or disabling verification forever.

**The lesson, again: never compare two runs across a config change.**
Hold everything else constant and A-B-A.

## 7. How I locked myself out (and recovered)

Setting `Ciphers`/`KexAlgorithms` in `10-fleet.conf` broke ssh to both
WSL daemons: `no matching cipher found`. The error was misleading — both
ends supported the ciphers. The real cause was that my heredoc
**overwrote the file and dropped `Port 2222`**, so sshd fell back to 22
and collided with the Windows daemon.

Recovered through `C01win` → `wsl -d Ubuntu` → restore the config. That
is precisely why the Windows layer keeps a name: it is the out-of-band
path when the WSL daemon is misconfigured.

**Never rewrite a live sshd config wholesale — append, and always
`sshd -t` before restart.**

## 8. Geography is a hard block — for the jump-in path only

The estate spans Tokyo (jump host) → San Francisco (`sv` relay) →
Singapore (boxes). That WAN round trip is physics and cannot be tuned
away. Crucially, we cannot skip the relay: nothing outside the subnet can
dial a box directly.

**I misread this once.** A first probe showed 63 ms "direct" to C01 and I
took it as reachability. Re-tested with a negative control:

```
10.30.2.154:2222  ->  (nothing)  [5265 ms]   C01, real IP
10.30.99.99:2222  ->  (nothing)  [5282 ms]   nonexistent host
47.77.236.244:22  ->  SSH-2.0-…  [ 327 ms]   relay
```

C01 and a **nonexistent host are indistinguishable**. The fast reading
was a connection failing quickly. Same trap as `Test-NetConnection`:
a probe that has never returned False is not a probe.

So the relay is the only door, and the WAN cost is real — but it binds
only the jump-in. Box-to-box stays local (811 ms vs 13 ms, 62×). Pay the
WAN **once** to start a fan-out; never 31 times.

## 9. Windows shells are all equally slow — it is not cmd.exe

Hypothesis: `pwsh` would beat `cmd.exe` as sshd's `DefaultShell`.
Measured, 5 spawns each:

| shell                  | per spawn |
|------------------------|-----------|
| `cmd.exe`              | 206 ms    |
| `powershell.exe` (5.1) | 203 ms    |
| `pwsh.exe` (7)         | 203 ms    |

**Identical.** The cost is Windows *process creation*, which every shell
pays. Changing `DefaultShell` buys nothing.

The fix is not a faster shell but **fewer spawns**: batch Windows work
into one script per box (`fleet ssh --box <b>win --script f.ps1`) instead
of looping small commands.

## 10. The ssh session on Windows IS elevated

Worth confirming rather than assuming, since UAC filters admin tokens and
a filtered token breaks installers in confusing ways. Verified by *doing*,
not by reading group membership:

```
WHOAMI=CPC-bazho-RP0DF\nx
ELEVATED=True
INTEGRITY=Mandatory Label\High Mandatory Level
WRITE_SYSTEM32=True     <- actually wrote + deleted a file
WRITE_HKLM=True         <- actually created + deleted a key
SVC_CONTROL=True
```

**High Mandatory Level** means a non-filtered admin token. Windows
OpenSSH does not UAC-filter key-based logins for members listed in
`administrators_authorized_keys` — which is why that file has its own
special path. Installers, HKLM edits and service control all work
unattended.

## 11. The honest limit: `-W` cannot be multiplexed

After all tuning, container -> C01 warm is ~800 ms and will not go lower
without a different topology. The decomposition, all masters warm:

|                                      |          |
|--------------------------------------|----------|
| pure mux round-trip (`ssh -O check`) | **9 ms** |
| `sv` (1 hop)                         | 330 ms   |
| `C01win` (2 hops)                    | 878 ms   |
| `C01` (3 hops)                       | 806 ms   |
| bare `ssh -W` through `C01win`       | 769 ms   |

The 9 ms proves the socket itself is free, so the ~800 ms is far-side
work on the Windows hop. Two costs stack there:

1. **Windows process creation, ~206 ms/command.** Every exec spawns a
   shell, and all shells cost the same (§9).
2. **`ssh -W` cannot use the master.** Each `ssh C01` opens a *new*
   forwarding channel through `C01win`, paying fresh setup even when the
   master is warm. ControlMaster speeds up the hops; it cannot collapse
   the ProxyCommand.

**Consequence for the fan-out:** for 31 boxes that is 25 s of pure
transport from here versus 0.4 s box-to-box. Pay the WAN **once** to
launch work, then let boxes talk to each other. Never loop from the
jump host.

Ways to go below ~800 ms, none taken yet:
- run the orchestrator ON a box (13 ms to every peer, one WAN hop total);
- a persistent agent per box, so no per-command ssh at all;
- WSL sshd reachable through the relay directly, removing the Windows hop
  from the data path (it would still be needed for bootstrap/repair).

## 12. `DefaultShell` did NOT take effect — and it does not matter

User asked for pwsh as sshd's shell on the Windows layer. Set it, and it
is provably NOT honoured on this build (Windows OpenSSH 9.5, Win11 26200):

```
reg query HKLM\SOFTWARE\OpenSSH
    DefaultShell               REG_SZ  C:\Program Files\PowerShell\7\pwsh.exe
    DefaultShellCommandOption  REG_SZ  -NoLogo -NoProfile -Command
```

Verified on BOTH boxes, with the service listener confirmed restarted
*after* the registry write (C01 16:19:42, C02 16:18:35 — the write was
~16:05), and with no `ForceCommand` or shell directive in `sshd_config`:

```
ssh C01win 'Write-Output PWSH_OK'
  -> 'Write-Output' is not recognized as an internal or external command
ssh C01win                    (bare)
  -> Microsoft Windows [Version 10.0.26200.9168]
```

pwsh itself is fine when invoked explicitly (`7.4.19`), so this is the
registry key being ignored, not a broken pwsh.

**It costs nothing.** §9 measured cmd 206 ms, powershell 203 ms, pwsh
203 ms per spawn — identical, because the cost is Windows process
creation, not the shell. `fleet ssh --box <b>win --script` already sends
`powershell -EncodedCommand`, which is explicit and unaffected.

A diagnostic trap worth keeping: I twice read the listener as "never
restarted" because
`Get-Process sshd | Sort-Object StartTime | Select -First 1` returns the
**oldest** process, and per-connection children coexist with the
listener. Ask the service for its own PID instead:

```powershell
(Get-CimInstance Win32_Service -Filter "Name='sshd'").ProcessId
```

## 13. WSL can drive Windows directly — use it as the out-of-band path

`WSLInterop` is **enabled**, `/mnt/c` is mounted, so from the Linux side:

```bash
ssh C01 'cd /mnt/c && "/mnt/c/Program Files/PowerShell/7/pwsh.exe" \
         -NoProfile -Command "Restart-Service sshd -Force"'
```

This restarts the *Windows* sshd from the *WSL* session — which survives,
because the WSL hop uses `ssh -W` forwarding and never spawns a Windows
shell. It is the natural repair path when the Windows layer is
misconfigured, and the mirror image of using `C01win` to repair WSL.

Two requirements, both learned the hard way: use the **full path**
(bare `powershell.exe` is not on the WSL PATH), and `cd /mnt/c` first
(cmd.exe refuses a UNC working directory and silently falls back).

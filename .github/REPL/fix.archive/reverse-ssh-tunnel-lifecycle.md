# Reverse SSH tunnel lifecycle: autossh, Task Scheduler, and port ownership

Measured on 2026-09-09 across helix, C01, C02, and `sv`.

## Conclusion

C01 and C02 do not need `autossh`, a heartbeat script, or a WSL service.
Their reverse tunnels are ordinary Windows OpenSSH clients supervised by a
Windows Scheduled Task named `fleet-tunnel`.

Helix currently uses a different and weaker lifecycle:

```text
Windows starts WSL/emacs
  -> emacs daemon
    -> interactive bash on a pseudo-terminal
      -> autossh
        -> ssh
          -> reverse ports on sv
```

That process can carry traffic, but it is still an Emacs child. It has no
independent boot lifecycle, and starting another copy deterministically
collides with the existing fixed reverse ports.

`/tmp/sshconfig` does not create or maintain any tunnel. It is consumer-side
routing generated from fleet inventory. The producer and consumer must not be
confused:

| Role       | Mechanism                                               | Responsibility                                       |
|------------|---------------------------------------------------------|------------------------------------------------------|
| Producer   | `ssh -R` on C01/C02/helix                               | Own a fixed listening port on `sv`                   |
| Supervisor | Windows Task Scheduler or `autossh` plus a real service | Start and restart the producer                       |
| Consumer   | `/tmp/sshconfig`, `ProxyJump`, `ProxyCommand`           | Connect through an already existing reverse port     |
| Relay      | `sv` sshd                                               | Bind loopback listeners and carry forwarded channels |

## Proven C01/C02 design

The live C01 and C02 tunnels originate from Windows `ssh.exe`, not from their
WSL distributions:

```text
C01 Windows --ssh.exe--> sv --127.0.0.1:2301--> C01 Windows sshd:22
C02 Windows --ssh.exe--> sv --127.0.0.1:2302--> C02 Windows sshd:22
```

Each Windows host has a `fleet-tunnel` Scheduled Task with these measured
properties:

| Setting                | Value                                 | Why it matters                                      |
|------------------------|---------------------------------------|-----------------------------------------------------|
| Trigger                | At Windows startup                    | Recreates the tunnel after a reboot                 |
| Principal              | `SYSTEM`                              | Does not require an interactive login               |
| Program                | Windows `ssh.exe`                     | OpenSSH itself provides the forwarding              |
| Task restart           | Every 1 minute, up to 999 times       | Replaces `autossh` process supervision              |
| Execution time limit   | None                                  | The tunnel is intended to run indefinitely          |
| Multiple instances     | `IgnoreNew`                           | Prevents two clients competing for one reverse port |
| `ServerAliveInterval`  | 15 seconds                            | Generates SSH protocol liveness probes              |
| `ServerAliveCountMax`  | 2                                     | Exits after roughly 30-45 seconds without a reply   |
| `ExitOnForwardFailure` | `yes`                                 | Exits if the requested relay port is not bound      |
| Identity               | `C:\ProgramData\ssh\fleet\relay2.key` | SYSTEM-readable restricted forwarding key           |

The two hosts therefore do not have or need `autossh`. Task Scheduler performs
the restart loop that `autossh` would otherwise perform.

The Windows OpenSSH Server is also required. The reverse side of
`-R 2301:localhost:22` or `-R 2302:localhost:22` terminates at the Windows
host's local port 22.

The WSL lifetime is a separate concern. A distinct `wsl-fleet-anchor` task,
running as the fleet user with S4U rather than SYSTEM, keeps the WSL distro
alive. The tunnel does not depend on that task because its producer and first
destination are both on Windows.

### Why the two lifecycles are structurally incompatible, not merely different

The table above contrasts them as engineering choices. They are not
interchangeable, and the reason is **identity, not supervision quality**:

| | runs as | can it own a WSL distro? |
|---|---|---|
| Task Scheduler, `fleet-tunnel` | `SYSTEM` | **No** — SYSTEM cannot run `wsl` at all |
| Task Scheduler, `wsl-fleet-anchor` | `nx` via S4U | Yes — a real user with a profile |
| helix `autossh` | whichever human's emacs started it | Yes, but only *that* human's |

**A WSL distro is registered PER USER** in
`HKCU\Software\Microsoft\Windows\CurrentVersion\Lxss`, with its own
`ext4.vhdx` inside that profile. There is **no machine-wide registration**.
Measured on C01 — one distro, one owner:

```
LOADED[S-1-5-21-...-1004] = Ubuntu @ C:\Users\nx\AppData\Local\wsl\{3d26108f-...}
```

So the split is forced, not chosen:

- the **tunnel** must run as `SYSTEM`, because it needs a boot lifecycle with
  no logged-on user — and SYSTEM is exactly the principal that *cannot* touch
  WSL;
- the **WSL anchor** must run as a real user with S4U, because only a user
  principal has an `HKCU` hive to register a distro in.

That is why helix's `autossh`-under-emacs cannot be ported to C01/C02 and the
Task Scheduler design cannot be ported back to helix. helix's tunnel inherits
a *human's* session, which is why it dies with that session and why a second
copy collides on fixed ports. The Scheduler design has no session to inherit —
which is its strength for the tunnel and precisely why it needs a **second,
differently-principaled** task for WSL.

**Corollary — a headless distro has no users.** `wsl --install` driven over
ssh creates root and nothing else, so `/home` is empty and a human ssh'ing in
lands nowhere. Create the Linux account explicitly; it is unrelated to the
Windows account of the same name (see `devbox-ssh-bringup.md`).

:trap: **`useradd -m` leaves the account LOCKED** (`!` in `/etc/shadow`), and
sshd refuses a locked account **even for key auth**:

```
sshd-session: User bazhou not allowed because account is locked
sshd-session: Connection closed by invalid user bazhou [preauth]
```

The client only says `Permission denied (publickey)`, which reads as a key
problem and is not. Unlock with `passwd -u` (or `usermod -p '*'`) so the
shadow field is `*` — no password, but not locked.

## What `/tmp/sshconfig` does

`bin/fleet.py sshconfig` allocates reverse ports beginning at 2301 and renders
the consumer routes. For C01, the effective path is:

```text
ssh C01
  -> ProxyCommand on the client: ssh -W 127.0.0.1:2222 C01win
    -> C01win uses ProxyJump sv
      -> sv:2301
        -> C01 Windows sshd:22
          -> Windows-local port 2222
            -> C01 WSL sshd
```

C02 is the same path through `sv:2302`.

The `win` alias is the Windows layer. The bare alias is deliberately the WSL
layer. `ProxyCommand`, rather than another `ProxyJump`, is used for the final
hop so that `127.0.0.1:2222` is resolved in the Windows host's namespace.

The relay has `GatewayPorts no`, so the reverse ports listen only on
`127.0.0.1` and `::1`. Consumers must enter through `sv`; they cannot dial the
reverse ports directly from the Internet.

Deleting or changing `/tmp/sshconfig` can break consumers, but it cannot stop
or repair a producer. Conversely, a healthy config cannot help when no process
owns the relay port.

## Why `autossh sv` reports that port 2323 is occupied

A fixed reverse port has one owner. If one live tunnel already requested:

```text
-R 2323:<target>
-R 11434:<target>
```

then a second client requesting the same port receives:

```text
Error: remote port forwarding failed for listen port 2323
```

This is expected and desirable. With `ExitOnForwardFailure=yes`, the duplicate
process exits instead of remaining alive while forwarding nothing.

The post-reboot measurement on 2026-09-09 demonstrated this exact case:

| Observation       | Result                                                     |
|-------------------|------------------------------------------------------------|
| WSL boot          | `2026-09-09 03:40:06 UTC`                                  |
| WSL PID 1         | `/init`, not systemd  (**helix only** — C01/C02 run systemd; see the 2026-09-09 correction below) |
| Current autossh   | PID 1505, started `03:49:15 UTC`                           |
| Current SSH child | PID 1508, started `03:49:15 UTC`                           |
| Parent chain      | `emacs --daemon` -> interactive bash on `pts/6` -> autossh |
| Local transport   | PID 1508 had an established TCP connection to `sv:22`      |
| Relay owner       | One sshd process owned both `2323` and `11434`             |
| Owner start time  | The same instant as the current local SSH process          |
| Duplicate probe   | Exited 255 with `remote port forwarding failed`            |

The existing relay owner was therefore the current Emacs-child autossh
connection, not a proven stale pre-reboot session.

The relay observed that established SSH flow through public address
`4.252.174.90`, while a later HTTPS request reported `4.252.174.92`.
Different public addresses for separate outbound flows are possible with
cloud SNAT and are not, by themselves, proof that the SSH flow is stale. The
matching process start times and live local socket are the stronger evidence.

## A stale owner is still possible

Although it was not the cause of the measured duplicate failure above, the
relay is currently slow to identify a client that disappears without closing
TCP cleanly:

```text
ClientAliveInterval 0
ClientAliveCountMax 3
TCPKeepAlive yes
net.ipv4.tcp_keepalive_time = 7200
```

With SSH server liveness probes disabled, the kernel may wait roughly two
hours before beginning TCP keepalive detection. A suspended WSL VM, broken
NAT mapping, or abrupt host loss can therefore leave an sshd process appearing
established and retaining its reverse listeners long after the producer can
no longer use the flow.

This produces the same visible port-bind error as a healthy duplicate. Before
killing anything, distinguish the two cases:

1. Find the relay listener owner with `ss -ltnp`.
2. Inspect that sshd process's established socket with `ss -tonp`.
3. Correlate its start time with the producer's local `ssh` process.
4. Test the existing route through the reverse port.
5. Kill the relay sshd only when the corresponding producer is confirmed
   absent or the route is confirmed dead.

Server-side `ClientAliveInterval` and `ClientAliveCountMax` would bound stale
ownership more tightly. That is useful hardening, but it is separate from
client supervision and should be changed deliberately for the relay as a
whole.

## The PTY error was not a connectivity failure

The relay key is intentionally restricted:

```text
restrict,port-forwarding,command="/bin/false"
```

It permits forwarding and rejects shells, arbitrary commands, and pseudo-
terminals. An interactive `ssh sv` can therefore authenticate successfully
and still print:

```text
PTY allocation request failed on channel 0
```

That is the security policy working. A forwarding-only connection should use:

```text
ssh -N -T sv
```

The helix `Host sv` configuration now also expresses that intent with:

```text
RequestTTY no
SessionType none
ExitOnForwardFailure yes
```

Do not loosen the relay key to make an interactive test look successful.
Validate forwarding rather than shell access.

## What `autossh -M 0 -N -T sv` means

| Option | Meaning                                                                         |
|--------|---------------------------------------------------------------------------------|
| `-M 0` | Disable autossh's separate monitor-port pair; rely on SSH/TCP failure detection |
| `-N`   | Do not execute a remote command; run forwarding only                            |
| `-T`   | Never request a pseudo-terminal                                                 |

`autossh` restarts an SSH child after that child exits. It does not make its
own parent durable. If autossh is launched under an Emacs terminal, closing
or killing that process tree still removes the supervisor.

With `-M 0`, SSH keepalive settings are load-bearing. The C01/C02 command
explicitly uses `ServerAliveInterval=15` and `ServerAliveCountMax=2`.
Helix should do the same rather than depending on the relay's approximately
two-hour TCP keepalive default.

## Why `heartbeat.sh` is unnecessary

The inspected `/root/heartbeat.sh` on `sv` only prints a timestamp every 300
seconds. It was not scheduled or running.

Even if scheduled, it would not keep another SSH connection alive:

- output in one shell session does not generate liveness traffic for a
  different SSH transport;
- it cannot restart the reverse-tunnel process;
- it cannot resolve a failed reverse-port bind;
- the restricted relay key correctly prevents using it as a remote command.

Use SSH protocol keepalives for failure detection and a real process
supervisor for restart. Do not add a heartbeat shell loop.

## Historical helix failure causes

The repeated helix failures came from several independent mechanisms that
looked similar from the client side:

| Symptom                                              | Root cause                                          | Durable correction                                                  |
|------------------------------------------------------|-----------------------------------------------------|---------------------------------------------------------------------|
| Tunnel vanished when Emacs/process tree ended        | `autossh` was an Emacs child                        | Give the producer an independent boot supervisor                    |
| `remote port forwarding failed for listen port 2323` | A live duplicate already owned the fixed port       | Enforce one owner and `IgnoreNew`/idempotent startup                |
| Same bind error after abrupt disconnect              | Potential stale relay sshd owner                    | Correlate both ends; add bounded server liveness if required        |
| `PTY allocation request failed`                      | Restricted forwarding-only key                      | Use `-N -T`; do not weaken the key                                  |
| Reconnect failed after key rotation                  | Long-lived session used the old key until reconnect | Rotate producer configuration before retiring the old key           |
| Forward target broke after WSL restart               | Hard-coded transient WSL address changed            | Use a stable Windows-side endpoint or mirrored networking           |
| Enabled systemd unit did not start                   | WSL booted with `/init`, not systemd                | Do not treat `systemctl enable` as proof; verify PID 1 after reboot |
| Timestamp loop appeared to help                      | Heartbeat ran in an unrelated session               | Replace with SSH keepalives and supervisor restart                  |

The old-key case is especially easy to miss: an already authenticated SSH
transport can survive after its public key is removed from
`authorized_keys`. The configuration defect becomes visible only at the next
reconnect.

## Mirrored WSL and the legacy L-server address

On 2026-09-09, helix was running WSL mirrored networking. The address
`10.18.2.161` appeared on both the Windows LAN adapter and WSL `eth0`; it was
not a stable private WSL endpoint. L-server listening on `0.0.0.0:11434`
already included that address, but `officeagent-dev` could not route to it.

The verified endpoints are namespace-specific:

| Caller | L-server endpoint |
|---|---|
| WSL itself | `127.0.0.1:11434` |
| Windows | `127.0.0.1:11434` |
| Docker Desktop container | `host.docker.internal:11434` |
| Legacy WSL/SSH consumers | `172.25.159.143:11434`, provided as a WSL `/32` alias |

Container `127.0.0.1` means the container itself, not Windows or WSL.
`officeagent-dev` therefore uses
`COPILOT_PROVIDER_BASE_URL=http://host.docker.internal:11434/v1`.

To preserve existing WSL and SSH configuration, helix adds
`172.25.159.143/32` to the active WSL interface when `L-server/dev.sh` starts.
The behavior is opt-in through:

```text
L_LEGACY_BIND_IP=172.25.159.143
```

Do not recreate the removed Windows rule
`10.18.2.161:11434 -> 172.25.159.143:11434`. Under mirrored networking it
reserves the same port that L-server needs and causes repeated
`EADDRINUSE`/`PORT_IN_USE` startup failures.

A Windows `portproxy` on `172.25.159.143:11434` is also not a valid
compatibility mechanism while WSL L-server holds wildcard port 11434:
mirrored networking reserves the Windows socket, so the proxy rule cannot
materialize a listener. Keep the legacy alias in WSL and use
`host.docker.internal` from Docker.

### ADDENDUM 2026-09-10 — two failure classes found making L-server a WSL boot service

helix now starts L-server automatically from Ubuntu's `/etc/wsl.conf`
`[boot] command`, which runs a root launcher that starts sshd, adds the
`172.25.159.143/32` alias, then drops to `bazhou` and creates the tmux
session `lserver`. Two lifecycle facts only appear on a real cold boot, so
neither is reproducible from a warm distro.

**F1 — a WSL `[boot] command` runs before anything creates `/run/sshd`, and
sshd will not start without it.** `/run` is a fresh `tmpfs` on every distro
start. Packaged sshd normally gets its privilege-separation directory from a
systemd unit or an init script; a `[boot] command` has neither. The first
cold boot logged:

```text
Missing privilege separation directory: /run/sshd
```

The damage was not sshd alone. The launcher ran under `set -e`, so the sshd
failure aborted the *rest* of the boot chain — no legacy address, no tmux
session, no L-server — and left a boot log that looked like the service had
simply never been reached. Fix is one idempotent line before starting sshd:

```bash
install -d -o root -g root -m 0755 /run/sshd
```

Generalisation for any WSL `[boot] command`: **it is not an init system.**
Assume no runtime directory, no unit ordering, and no dependency
resolution. Create every `/run` path you need, make each step idempotent,
and decide deliberately whether one failed prerequisite should abort the
whole chain under `set -e`.

Verify a boot service from the boot *itself*, never from a later manual
start. A hand-started sshd proves the binary works, not that boot works.
Compare `btime` and read the boot-window log:

```bash
awk '$1 == "btime" { print $2 }' /proc/stat
/usr/sbin/sshd -T | awk '$1 == "port" { print $2 }'   # effective port, not 22
```

**F2 — Docker containers are consumers of L-server, not part of it, and
they do not come back with the distro.** `officeagent-dev` has
`RestartPolicy=no`, so `wsl --shutdown` left it `Exited (255)` while the
L-server service itself recovered fully and automatically. A
`host.docker.internal:11434` probe therefore fails after every WSL restart
until someone runs `docker start officeagent-dev` — which is a container
lifecycle gap, not an L-server regression.

Keep the two lifecycles separate when reading a post-reboot verdict: the
service boundary ends at the WSL listener plus its alias. The Docker and
`sv:11434` endpoints test *reachability from another namespace* and each
carries its own independent restart policy. This mirrors the principal
argument above — `fleet-tunnel` publishes L-server but never launches it.

Second cold boot, after the `/run/sshd` fix, passed end to end:
`btime=1789029559`, one `bazhou` tmux session `lserver` on a real
`/dev/pts/1`, sshd listening on its configured port 2200, and identical
12-model catalogs from WSL loopback, the `172.25.159.143` alias, Windows
loopback, the container, and the `sv:11434` relay, with `fleet-tunnel`
still `Running`.

## Recommended canonical lifecycle

Use one canonical producer per host. For C01/C02, keep the proven Windows
Scheduled Task design.

For helix, the preferred end state is also a Windows `fleet-tunnel` task
running Windows `ssh.exe`, provided both WSL services have stable
Windows-reachable endpoints:

| Reverse port | Required stable Windows-side destination                       |
|--------------|----------------------------------------------------------------|
| `2323`       | A Windows local port that consistently reaches WSL sshd        |
| `11434`      | A Windows local port that consistently reaches L-server in WSL |

Do not copy the current hard-coded WSL address `172.25.159.143` into the
Windows task. That address can change when WSL restarts. First validate either
mirrored localhost behavior or explicit stable Windows-to-WSL forwarding.

The Windows task should use the same controls as C01/C02:

```text
AtStartup
SYSTEM
RestartInterval = 1 minute
RestartCount = 999
ExecutionTimeLimit = 0
MultipleInstances = IgnoreNew
ssh.exe -N -T
BatchMode=yes
ExitOnForwardFailure=yes
ServerAliveInterval=15
ServerAliveCountMax=2
restricted relay2 key
```

Once that task is proven across a Windows and WSL reboot:

1. Stop the Emacs-child autossh.
2. Disable the WSL `fleet-tunnel.service`.
3. Retire manual `/home/bazhou/autossh.sh` startup.
4. Leave `heartbeat.sh` unused.

Do not run the Windows task and WSL autossh concurrently. They request the
same fixed relay ports, so one must fail.

If the stable Windows-to-WSL endpoints are not ready, the temporary
alternative is one WSL autossh instance under a supervisor that demonstrably
starts at boot. The current enabled systemd unit is not such proof because
this Ubuntu instance booted with `/init` on 2026-09-09.

### CORRECTION 2026-09-09 — the `/init` finding is HELIX-SPECIFIC

The paragraph above (and the PID-1 row in the observation table) was
measured on **helix only**. Stated unscoped it reads as a WSL-wide fact,
which is wrong and would stop someone using systemd on a Dev Box that
supports it. Re-measured on all three:

| | PID 1 | `systemd=true` set | `ssh` autostarts at WSL boot |
|---|---|---|---|
| C01 | `systemd` | yes | **yes** — `active` + `enabled` |
| C02 | `systemd` | yes | **yes** — `active` + `enabled` |
| helix | `init(Ubuntu)` | yes | **no** |

So on C01/C02 there is **no barrier**: `ssh` already autostarts, and a
`fleet-tunnel` unit would too. The question "why can't fleet-tunnel start
like ssh does?" has the answer **it can — on these boxes**.

**helix is the anomaly, and its own config explains it:** `/etc/wsl.conf`
carries `systemd=true` while PID 1 is still `init(Ubuntu)`. The setting was
added and the distro was never restarted (`wsl --shutdown`) to apply it, so
systemd never took over. That is why its `enabled` unit is inert and why
autossh had to be hand-started under emacs — a symptom of an unapplied
config, not a WSL limitation.

**What the paragraph gets right, and is worth keeping:**
`systemctl is-enabled` returning `enabled` is **not** proof a unit will
start. helix reports `enabled` with PID 1 = `/init`. Always verify PID 1:

```bash
ps -p 1 -o comm=      # systemd -> units run;  init(Ubuntu) -> they do not
```

**Which supervisor to use is still decided by PRINCIPAL, not by systemd
availability** (see the incompatibility section above): the tunnel wants a
boot lifecycle with no logged-on user, and only a Windows Scheduled Task
running as `SYSTEM` provides that. A WSL systemd unit dies with its distro,
and a per-user distro dies with its session. systemd working on C01/C02
makes a WSL-side unit *possible*, not *correct*, for the tunnel.

## Verification runbook

Check the producer before starting another copy:

```bash
pgrep -af 'autossh|ssh .* -R'
ss -tonp | grep '47.77.236.244:22'
```

Check ownership on the relay:

```bash
ss -ltnp | grep -E ':(2301|2302|2323|11434)\b'
ss -tonp | grep ':22 '
```

Check the Windows supervisor:

```powershell
Get-ScheduledTask -TaskName fleet-tunnel |
    Select-Object TaskName, State
Get-ScheduledTaskInfo -TaskName fleet-tunnel
Get-CimInstance Win32_Process |
    Where-Object Name -eq 'ssh.exe' |
    Select-Object ProcessId, ParentProcessId, CommandLine
```

Check that generated config is consuming the expected port:

```bash
ssh -G C01win | grep -E '^(hostname|port|proxyjump) '
ssh -G C01 | grep -E '^(hostname|proxycommand) '
```

The final proof is behavioral:

1. Confirm the route works.
2. Terminate the producer process.
3. Confirm the supervisor recreates exactly one producer.
4. Confirm the relay listener returns.
5. Reboot the producer host and repeat.

Process presence alone is not enough. A tunnel process can remain alive after
a failed bind unless `ExitOnForwardFailure=yes` is present.

## Related sources

- `devbox-ssh-bringup.md`, especially sections 5-7, documents the Windows
  tunnel and separate WSL-anchor lifecycles.
- `fleet-transport-performance.md` documents the measured relay, Windows, and
  WSL hop costs.
- `../../../bin/fleet.py` owns relay-port allocation and consumer SSH config
  generation.
- `../../../bin/provision.ps1` contains the restricted-key ACL, OpenSSH
  arguments, idempotent startup checks, and WSL-anchor task. Its current
  tunnel block starts `ssh.exe`; the durable `fleet-tunnel` task registration
  remains separately documented and installed on the live boxes.
- `../01.devbox.fleet.org.txt` contains the execution history for relay-port
  allocation, restricted-key rotation, tunnel installation, and reboot
  validation.
- `/tmp/sshconfig` is a generated consumer artifact, not the source of truth.
- Helix machine-local state is in `/root/.ssh/config`,
  `/etc/systemd/system/fleet-tunnel.service`, and
  `/home/bazhou/autossh.sh`.

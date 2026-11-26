# Bringing a Dev Box under ssh — the traps, measured

Everything here was measured on C01 (`CPC-bazho-RP0DF`, westus,
`general_i_32c128gb2048ssd_v2`) on 2026-09-08. Nothing is quoted from
documentation. Where I state a failure, I hit it.

The end state this produces:

```
ssh C01     ->  c01wsl / root          (Linux  -- the destination)
ssh C01win  ->  cpc-bazho-rp0df\nx     (Windows -- the plumbing)
```

Both survive a reboot with no human logon.

---

## 1. There is no usable local account. This is the first blocker.

`sshd` will be running, the key will be installed correctly, permissions
will be right — and every login still fails:

```
sshd: Invalid user bazhou from ::1 port 61658
```

Read that message carefully. It is not "wrong key", it is **invalid
user**. On a Dev Box:

| probe                                 | result                                                  |
|---------------------------------------|---------------------------------------------------------|
| `Get-LocalUser`                       | **empty**                                               |
| `Get-LocalGroupMember Administrators` | `<BOX>\BuiltInAdmin`, `FAREAST\<human>`, a bare AAD SID |

The human's account is a *domain/AAD* identity. It does not resolve
locally, so **no `authorized_keys` file can ever match it.** I spent an
hour tuning a lock with no door before reading the log.

**Fix — and it is also the right fleet answer:** create one local admin,
same name on every box, decoupled from whichever human owns a box.

### Why not just use the human's account?

Because it is not a *local* account. The three views together tell the
whole story:

```
LOCALUSERS = BuiltInAdmin | DefaultAccount | Guest | nx | WDAGUtilityAccount
ADMINS     = <BOX>\BuiltInAdmin | <BOX>\nx | FAREAST\bazhou | S-1-12-1-...
PROFILES   = bazhou | DefaultAppPool | nx | Public
```

- `FAREAST\bazhou` is a **domain** account and `S-1-12-1-…` an **Entra
  ID** one. Both sit in Administrators.
- `LOCALUSERS` contains **no `bazhou`** — the SAM database does not hold it.
- `C:\Users\bazhou` exists and is **misleading**: that is a cached
  profile from an interactive logon, not evidence of a local account.

Windows OpenSSH resolves the username against the local SAM first, so
every form fails *before* any key is considered:

```
sshd: Invalid user bazhou from ::1
sshd: Invalid user bazhou@microsoft.com from ::1
sshd: Accepted publickey for nx from ::1
```

`Invalid user`, **not** "authentication failed". No `authorized_keys`
entry could ever have matched.

Even if domain login were wired up (Kerberos/GSSAPI, plus a reachable
DC), a fleet credential should not be a person:

|                                           | `nx` | `FAREAST\bazhou` |
|-------------------------------------------|------|------------------|
| same name on all 31 boxes                 | yes  | yes              |
| resolves with no domain controller        | yes  | **no**           |
| survives a password/role change           | yes  | **no**           |
| unattended, no human identity in the loop | yes  | **no**           |

Tying the fleet to a human account means one password rotation, or one
unreachable DC, breaks all 31 boxes at once.

It costs nothing in capability: the `nx` ssh session is **High Mandatory
Level** — a non-UAC-filtered admin token, verified by actually writing to
`System32` and `HKLM` rather than by reading group membership.

```powershell
New-LocalUser -Name 'nx' -NoPassword -FullName 'fleet ssh' -AccountNeverExpires
Add-LocalGroupMember -Group 'Administrators' -Member 'nx'
```

`-NoPassword` is deliberate. `New-LocalUser -Password` and
`Set-LocalUser -Password` both throw `InvalidPasswordException` even
though `net accounts` reports **min-length 0 and no complexity**. Do not
spend time on it: the password is irrelevant, since the key in
`administrators_authorized_keys` carries pubkey auth.

## 2. Admin keys live in ONE file, and permissions are load-bearing

Windows sshd ignores `~/.ssh/authorized_keys` for administrators:

```
%ProgramData%\ssh\administrators_authorized_keys
```

It also **silently refuses** the file if it is group/world writable —
reported as `Permission denied`, never as a permissions complaint.

```powershell
icacls $adminKeys /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F'
```

Correct end state: `OWNER=BUILTIN\Administrators`,
`ACL=NT AUTHORITY\SYSTEM+BUILTIN\Administrators`.

## 3. LOCAL SYSTEM cannot run `wsl`. Ever.

`runAs: Admin` in a Dev Center customization task means **LOCAL SYSTEM**,
not "an administrator". All four `wsl` verbs are blocked there.

This is why the bootstrap order is what it is:

> **REST installs ssh. ssh does everything else.**

`Add-WindowsCapability -Name OpenSSH.Server*` *does* work as SYSTEM
(~40 min), and `sshd` runs `Automatic` with no session. So Windows
OpenSSH is the only daemon REST can reach — and once it is up, every
`wsl` verb works over that ssh session:

```
wsl --status              -> Default Version: 2
wsl --install -d Ubuntu   -> Distribution successfully installed
wsl -d Ubuntu -u root -- uname -a -> Linux ... WSL2
```

## 4. Mirrored networking works, and moves the port

Requires Win11 22H2+. C01 reports `10.0.26200` / DisplayVersion `25H2`
(the `windows-10-10.0.x` prefix seen elsewhere is a legacy .NET version
string — **not** Windows 10; do not fall back to portproxy for nothing).

```
%USERPROFILE%\.wslconfig
[wsl2]
networkingMode=mirrored
```

WSL's `eth0` then becomes `10.30.2.154/17` — the **same address as the
Windows host**. No `netsh interface portproxy` rule needed.

**Consequence:** WSL shares the host NIC, and the Windows sshd already
owns 22. Two daemons cannot both have it, so the **WSL sshd must move**:

```
/etc/ssh/sshd_config.d/10-fleet.conf
Port 2222
PermitRootLogin prohibit-password
PasswordAuthentication no
```

The inbound Hyper-V rule must name **2222**, not 22:

```powershell
New-NetFirewallHyperVRule -Name 'wsl-ssh-fleet-2222' -Direction Inbound `
  -Protocol TCP -LocalPorts 2222 -Action Allow
```

## 5. THE BIG ONE — a WSL distro is a VM that exits when you stop looking

`systemd=true` is necessary and **not sufficient**. The distro terminates
when its last command exits, taking sshd with it. The observed sequence:

| probe | result |
|---|---|
| `ss -ltn` inside WSL | `LISTEN 0.0.0.0:2222` — looks done |
| probe 2222 from Windows | **actively refused** |
| `wsl -l -v` | `Ubuntu  Stopped` |

A box in this state answers Windows ssh, reports `systemctl is-enabled
ssh` = `enabled`, and is **useless**. It looks provisioned.

**Fix — an anchor process, held open by a scheduled task:**

```powershell
$act = New-ScheduledTaskAction -Execute 'wsl.exe' `
        -Argument '-d Ubuntu -u root -- /bin/sh -c "exec sleep infinity"'
$pri = New-ScheduledTaskPrincipal -UserId 'nx' -LogonType S4U -RunLevel Highest
```

**The principal is the whole trick.** Registered as
`SYSTEM/ServiceAccount` the task reports `State=Running` while the distro
stays `Stopped`, and `LastTaskResult` is `4294967295` (`0xFFFFFFFF`) —
section 3 again. `S4U` needs no stored password (so no secret in the
provisioner) and no interactive session (so no waiting for a human).

**Assert on a real SSH banner, not on the task state.** `Running` was
true in the case that did not work.

## 6. Make the tunnel durable BEFORE you reboot

The reverse tunnel starts life as a bare process with nothing behind it.
Rebooting in that state strands the box with no way back in.

```powershell
Register-ScheduledTask -TaskName 'fleet-tunnel' -Trigger (AtStartup) `
  -Principal (SYSTEM/ServiceAccount) -Settings (RestartCount 999)
```

SYSTEM **is** correct here — unlike the WSL anchor — because `ssh.exe` is
not `wsl`, and the key under `ProgramData` is SYSTEM-readable. Note the
key path is `C:\ProgramData\ssh\fleet\relay.key`.

Prove it before trusting it: kill the running tunnel, `Start-ScheduledTask`,
and confirm the relay shows `LISTEN 127.0.0.1:2301` again.

Reference counter-example: helix's `autossh` is a child of an **emacs
daemon** — no unit, no boot story. Do not copy that lifecycle.

## 7. Verify with a reboot, and check the boot TIME

```
pre-reboot  WSL boot = 04:39:48
Restart-Computer -Force at 04:53:14
Windows back 04:54:33     ssh C01  -> cpc-bazho-rp0df\nx
WSL back, first probe     ssh C01 -> c01wsl
post-reboot WSL boot = 04:54:20   <- AFTER the reboot
```

The post-reboot boot time is the load-bearing number. It proves a **new**
instance came up from the AtStartup anchor, rather than an old one having
merely never died.

---

## Payload quoting — three layers that each corrupt your script

Every path into these boxes mangles the payload, and each produces a
command that **runs and reports success while doing something else**.

| layer | what it eats |
|---|---|
| Dev Center REST task | strips double quotes (`"SVC="` arrives as bare `SVC=`) |
| `cmd.exe` behind ssh | `;`, `%`, `&` |
| PowerShell parser | its own quoting rules on top |

Also: `printf` eats `\U` in `C:\Users\`; `$x = if(){}` is invalid;
`--tasks` wants a bare list, not `{"tasks":[…]}`.

**Solution — `fleet.py ssh`**, which base64-encodes UTF-16LE so the
payload crosses all three layers as one opaque token:

```bash
./bin/fleet.py ssh --box C01 --script probe.ps1        # PowerShell
./bin/fleet.py ssh --box C01 --wsl Ubuntu --script s.sh # bash on stdin
```

Measured: the same `Get-Volume` script failed with `An empty pipe element
is not allowed` inline, and returned three clean rows encoded.

## `ProxyJump` resolves in the JUMP host's namespace

This is wrong, and fails as `Connection closed by UNKNOWN port 65535`:

```
Host C01w
     Hostname 127.0.0.1     # <- means the RELAY's loopback, not C01's
     ProxyJump C01
```

It dials `sv` and authenticates back to `sv`. Use `ProxyCommand`, whose
`-W` runs **on C01**:

```
Host C01w
     User root
     ProxyCommand ssh -q -W 127.0.0.1:2222 C01
```

## Cross-region: outbound relay yes, inbound no

From helix (East Asia) to C01 (West US), with controls:

| probe | result |
|---|---|
| `10.99.99.99:22` (known-bad) | TimeoutError — must fail ✓ |
| `127.0.0.1:22` (known-good) | `SSH-2.0-OpenSSH_9.6p1` — must pass ✓ |
| `10.30.2.154:22` | TimeoutError |
| `10.30.2.154:2222` | TimeoutError |

Both controls behaved, so the reading holds: **no direct cross-region
TCP**, to a host definitely listening on both ports.

The failure mode matters — **TimeoutError, not ConnectionRefused**.
Refused means a host said no; timeout means the packet was dropped in
transit (no route or a filtering gateway).

This does **not** argue for buying a consolidated gateway. The relay path
already carries this traffic today over **outbound-only** connections that
no inbound firewall must permit.

## Always run three controls

`Test-NetConnection` returns `True` for `10.99.99.99` on this estate. It
is unusable. Only a protocol handshake (SSH banner, X.224 RDP)
distinguishes a real listener.

1. known-bad — **must fail**
2. known-good — **must succeed**
3. then the question

And a negative control must fail *for the reason you are testing*: my
`wsl --import C:\nonexistent.tar` probe failed on **file validation**,
which runs before the context check, and I misread it as evidence about
permissions.

> A probe that has never been shown to return False is not a probe.

## Appending to an ssh config: the one-byte, whole-file failure

ssh config files routinely end **without a trailing newline**. Helix's
ended `Port 22`; the Windows host's ended with a bare space. Append a
fragment to either and the first line fuses onto the last:

```
Port 22# fleet boxes -- generated by fleet.py sshconfig
```

ssh then rejects the **entire file** — `terminating, 1 bad configuration
options` — so every *pre-existing* host on that machine stops resolving,
not just the new ones. A one-byte mistake with a whole-file blast radius.

`fleet.py sshconfig` now emits a leading blank line for exactly this
reason. Find the offender with `ssh -G <host>`, which names the line:

```
/root/.ssh/config line 57: Bad port '22#'
```

Three rules when adding fleet entries to an existing machine:

1. **Back up first** (`cp config config.bak.$(date +%s)`).
2. **Drop blocks the target already owns.** helix *is* `host`, and its own
   `Host sv` block carries the `remoteForward 2323/11434` lines that keep
   its tunnel alive — regenerating it would have cut the tunnel.
3. **Verify the OLD hosts afterwards**, not just the new ones:
   `ssh -G alcli`, `ssh -G onegrid`, … They are what a bad append breaks.

## The bare name is Linux; Windows gets a `win` suffix

The eval workload runs in the distro, so the short name every command,
script and doc reaches for must land there:

| alias | lands on | why it exists |
|---|---|---|
| `C01` | `c01wsl` (Linux) | the destination |
| `C01win` | `CPC-bazho-RP0DF` (Windows) | the plumbing — and pwsh |

Windows keeps a name because it is **not optional**: it is the only
daemon the Dev Center REST API can reach (LOCAL SYSTEM cannot run `wsl`),
so it bootstraps and repairs the distro, and it is where `pwsh` runs.

**Renaming is a DELETE, not an append.** ssh takes the *first* matching
`Host` block, so leaving the old `C01` (Windows) above the new `C01`
(Linux) silently shadows it — every alias still lands on Windows and
nothing errors. Diagnose with `ssh -G C01`: if it prints `user nx`, the
stale block is still winning.

## Where the config has to live

Three separate stores, and they do not share files:

| machine | path | notes |
|---|---|---|
| container | `~/.ssh/config` | unversioned, lost on recreation — regenerate |
| helix (WSL) | `~/.ssh/config` | keep its own `Host sv` block |
| Windows host | `C:\Users\<user>\.ssh\config` | needs its own key copy |

On Windows the key must also have a **restricted ACL** — a `-rwxrwxrwx`
key copied in from WSL is world-writable and Windows OpenSSH silently
refuses it:

```
icacls C:\Users\<user>\.ssh\relay2 /inheritance:r /grant:r <user>:F
```

## WSL distros are registered PER USER — the desktop will look empty

A distro installed over ssh as `nx` is **invisible** to a human who signs
in with their own account. Windows Terminal shows no Ubuntu entry and
`wsl` offers to install one — both correct, neither a fault.

Measured on C02, where exactly one SID owns a distro:

```
SID[S-1-5-21-...-1002] = Ubuntu @ C:\Users\nx\AppData\Local\wsl\{1b01fe63-...}
SID[nx]                = S-1-5-21-...-1002        <- same SID
SID[FAREAST\bazhou]    = S-1-12-1-...-34871647    <- different, no distro
SID[bazhou]            = unresolved               <- not a local account
```

Registration lives in `HKCU\Software\Microsoft\Windows\CurrentVersion\Lxss`,
so each user has a separate hive and a separate `ext4.vhdx`. Enumerate all
of them from `HKEY_USERS` rather than `HKCU`, or you will only ever see
your own.

That last line is the same finding as `Invalid user bazhou` from sshd: the
human's account is domain/Entra, not local.

**Do not "fix" this by installing a second distro.** Under mirrored
networking both share the host NIC, so a second sshd on 2222 collides with
the fleet's and one of them fails to bind. To get a terminal on the box the
fleet actually drives, reach the existing distro instead:

```powershell
wsl -d Ubuntu --user root     # only works when signed in AS nx
ssh nx@localhost              # from Windows Terminal — lands where the fleet is
```

## The container is ephemeral — regenerate, do not panic

After a container recreation `~/.ssh/` keeps only what was baked in.
Measured 2026-09-09: `nx.rsa` survived, `config` and **`relay2` did
not** — and `relay2` is the jump key, so the whole fleet reads as
unreachable:

```
no such identity: /root/.ssh/relay2: No such file or directory
root@47.77.236.244: Permission denied (publickey,password).
```

That is not a lockout. Two commands restore it:

```bash
scp host:/root/.ssh/relay2 ~/.ssh/relay2 && chmod 600 ~/.ssh/relay2
fleet sshconfig --boxes C01,C02 > ~/.ssh/config && chmod 600 ~/.ssh/config
```

helix holds the durable copy — which is exactly why `relay2` was copied
there when it was created. Keep it that way: the container is scratch,
helix is the keyring.

## helix and the Dev Boxes run DIFFERENT Ubuntu releases

Measured 2026-09-09, because a rootfs tar and a copied binary both cross
this boundary:

| | Ubuntu | kernel | glibc |
|---|---|---|---|
| helix | 24.04.3 LTS | 6.6.87.2-microsoft-standard-WSL2 | **2.39** |
| C01 / C02 | 26.04 LTS | 6.18.33.2-microsoft-standard-WSL2 | **2.43** |

Two LTS releases apart. This matters in one direction and not the other:

**Safe** — `wsl --import` of a Dev Box rootfs onto another Dev Box. Both
are 26.04, and the tar carries its own userland; the WSL kernel is supplied
by Windows and is identical across boxes.

**Not safe as a habit** — copying a binary from helix to a Dev Box. A
24.04 build links against glibc 2.39; running it on 2.43 usually works
(glibc is backward compatible) but the reverse never does, and nothing
warns you until it fails at load.

This retroactively justifies rejecting the "just scp the copilot binary
from helix" shortcut in favour of the real installer. The installed binary
links `GLIBC_2.28`:

```
objdump -T $(command -v copilot) | grep -oE 'GLIBC_[0-9.]+' | sort -V | tail -1
  -> GLIBC_2.28
```

It is built against an old floor precisely so it runs anywhere — which the
*installer* guarantees per-platform and a hand-copy does not.

**Rule:** move *artifacts* (rootfs tars between like boxes, config, tokens)
freely; install *binaries* from their installer. A binary is only portable
within its glibc floor, and that floor is invisible until it breaks.

## `C:\Windows\Temp` is WRITE-ONLY for non-admins — never stage a human's file there

A file scp'd to `C:\Windows\Temp` is invisible to the signed-in human, and
**no file-level ACL fix helps**. The directory itself is the problem:

```
C:\Windows\Temp   BUILTIN\Users:(CI)(S,WD,AD,X)
```

Users get **W**rite-**D**ata, **A**ppend-**D**ata and e**X**ecute (traverse) —
but **not RD (read-data)**, which is what enumeration needs. So:

| operation | works for a non-admin? |
|---|---|
| `ls *.ps1` | **no** — cannot enumerate |
| open a *known* path | yes — traverse is enough |

Measured after the user reported "there is no ps1 in Windows/Temp" twice: the
file was there (8102 bytes) and correctly unlistable. I had spent two rounds
fixing the FILE's ACL, which could never have worked.

**Stage anything a human must run into their own profile:**

```powershell
Copy-Item $src "C:\Users\<u>\<name>.ps1"
icacls "C:\Users\<u>\<name>.ps1" /inheritance:e /grant '<DOMAIN>\<u>:(F)'
```

Large read-only payloads (a rootfs tar) may stay in `C:\Windows\Temp` — the
script opens them by known path — but grant the user `(RX)` on the file.

:trap: **`Get-Acl` run as an admin does not tell you what a user sees.**
Check the DIRECTORY with `icacls`, and read the permission letters: `X`
without `RD` is traverse-without-list, which presents as "file does not
exist".

:trap: **Do NOT tell the user to elevate to work around this.** Verified no
elevation is needed — `wsl.exe` grants `BUILTIN\Users:(RX)` and
`wsl --import` writes only into the caller's own profile. Elevating is
actively harmful: an elevated shell can register the distro under a
different token, producing the silent "looks like success, achieves nothing"
failure.

## ADO git auth on a Dev Box: GCM over WSL interop, one approval

ADO clone/push works from a Dev Box WSL distro **without a PAT file**. The
mechanism is the one helix already uses, found by reading its config rather
than inventing a new one:

```bash
GCM='/mnt/c/Program Files/Git/mingw64/bin/git-credential-manager.exe'
git config --global credential.helper "!\"$GCM\""
git config --global credential.useHttpPath true
```

WSL calls the **Windows** Git Credential Manager over interop; GCM holds the
Entra-backed token in the Windows credential store. `.git-credentials` stays
**empty** — nothing is written to disk on the Linux side.

`useHttpPath true` is not optional for `dev.azure.com`. Without it:

```
fatal: Cannot determine the organization name for this 'dev.azure.com'
remote URL. Ensure the `credential.useHttpPath` configuration value is set
```

**It requires ONE interactive approval.** The first call raises a consent
dialog in the human's session; until they click it, the command **hangs**
(not fails — `git credential fill` returns nothing and exits 0, which reads
as "no credential configured"). After approval it is cached and silent:

```
$ printf 'protocol=https\nhost=<org>.visualstudio.com\n\n' | git credential fill
protocol=https
host=<org>.visualstudio.com
username=bazhou@microsoft.com
password=<token>
```

This is the R-IDENTITY split working as designed: `nx` cannot hold an Entra
identity, but the **human-owned distro** can, because GCM authenticates the
*person* through their Windows session.

**Verify with a clone, not with `credential fill`.** The fill can succeed
while the clone still fails on scope. Measured on C02e:

```
git clone --depth 1 <ado-url>   -> RC=0
git log --oneline -1            -> 13e1f2a (matches origin)
git ls-files | wc -l            -> 182
git ls-remote origin HEAD       -> RC=0, no prompt
```

:trap: **Set the commit identity in the fresh clone.** A new clone inherits
the machine default, not the repo-local identity, so commits land under the
wrong author until you set it:

```bash
git config user.name 'Bartuer Zhou'; git config user.email 'bazhou@microsoft.com'
```

## Running a pty-requiring service (L-server) so a HUMAN can watch it

`wam/L-server/dev.sh` refuses to start without a real terminal:

```bash
if [[ "$LOOP_TTY" != pts/* ]]; then
  echo "Refusing to supervise L-server without a real pts (found: ${LOOP_TTY:-none})." >&2
  exit 1
fi
```

That is deliberate — it supervises and hot-restarts the server against a
terminal. Three ways to satisfy it, and only the last one is right:

| approach | starts? | human can watch? | survives disconnect? |
|---|---|---|---|
| `nohup ... &` over ssh | **no** — `found: ?` | — | — |
| `ssh -tt` | yes | **no** — the pty is the agent's | **no** |
| `tmux` as **root** | yes | **no** — socket is `/tmp/tmux-0`, mode 700 | yes |
| `tmux` as **the human** | yes | **yes** | yes |

The correct invocation:

```bash
su -l <human> -c "cd <dir> && setsid tmux new-session -d -s lserver './dev.sh'"
```

Both parts are load-bearing:

- **`su -l <human>`** puts the socket in `/tmp/tmux-1000` owned by them, so
  `tmux attach -t lserver` works from their editor with no sudo. A
  root-owned session is mode 700 — invisible and unattachable, which
  defeats the whole reason to use tmux.
- **`setsid`** detaches the tmux *server* from the ssh session. Without it
  tmux is reaped when the connection closes and the "durable" pty is not.

Verify from the human's account, not root's:

```bash
tmux ls                                  # lserver: 1 windows
tmux capture-pane -p -t lserver | tail   # live log without attaching
curl -fsS localhost:11434/health         # {"status":"ok","port":11434}
```

:trap: **`pgrep -f <pattern>` matches its own command line.** Chasing "2
stale tsx processes" through several kill rounds found nothing was there —
`pgrep -f tsx` was counting itself. Use
`ps -eo pid,args --no-headers | grep -F "server.ts" | grep -vF grep`, or
`pgrep -f` a pattern that cannot appear in the pgrep invocation.

:trap: **`dev.sh` kills whatever holds port 11434 on startup.** Under
mirrored networking both distros share the NIC, so check the port is free
in *both* before starting, or one distro silently kills the other's server.

## L-server reachability: `127.0.0.1` is right, the WSL IP is not

`~/.bashrc` sets `COPILOT_PROVIDER_BASE_URL=http://127.0.0.1:11434/v1`.
That looks wrong for anything outside the distro — helix hardcodes a WSL IP
for exactly this reason. **Measured on C02, it is correct**, and the WSL IP
is worse:

| caller | `127.0.0.1` | NAT IP (`172.31.x`) | mirrored IP (`10.30.x`) |
|---|---|---|---|
| the distro itself | yes | yes | — |
| **Windows host** (chat pane) | **yes** | yes | — |
| the *other* distro on the box | **yes** | no | no |
| another box | no | no | no |

WSL2 localhost-forwards `127.0.0.1`, so it works from **everywhere on the
box** — including the Windows chat pane, verified with a real HTTP call
(`Invoke-RestMethod .../v1/models` → 12 models), not just a TCP connect.

The NAT IP is strictly worse: it works only from Windows, and it is
DHCP-assigned, so it changes on restart. Hardcoding it recreates the exact
bug that broke `h` when helix's `.bashrc` was copied to another box.

:trap: **A HUMAN-imported distro does NOT inherit mirrored networking.**
The fleet distro has `eth0 = 10.30.2.x` (the host's own LAN address);
`UbuntuFleet` imported into a user profile came up on `172.31.197.22/20`,
a NAT address — because `.wslconfig` is **per-user** and lives in the
fleet user's profile. Copy `.wslconfig` into the human's profile if the
imported distro needs LAN identity.

### The real limit: L-server is box-local

Another box cannot reach it on any address (C01 → C02: refused on both).
That is not a bug to fix by binding differently — the server binds
`0.0.0.0` already; the boxes simply have no inbound path to each other's
WSL. If a fleet-wide L-server is ever needed, it must be published the
same way ssh is: a reverse tunnel to the relay, not a direct dial.

## "Waiting for file changes before restarting" — read the line ABOVE it

`dev.sh` runs `tsx --watch`. When the server exits, the watcher parks with:

```
Failed running 'src/server.ts'. Waiting for file changes before restarting...
```

That message says **nothing** about why. It appears identically whether the
code threw, the port was taken, or someone killed the process. The cause is
always on the preceding lines, and `capture-pane -S -200` is how you get
them — the default capture shows only the visible pane, which is usually
just request logging.

Two causes seen here, and I misread both before reading the scrollback:

1. **`PORT_IN_USE port=11434 retrying=false`** — a previous instance still
   held the port. `dev.sh` kills holders at *startup*, but an orphan spawned
   *after* that check survives. Find it with `lsof -ti:11434`; note the PID
   will NOT be one of the tmux-managed ones.
2. **`5694 Killed`** — my own `pkill -9 -f "tsx.*server"` from a diagnostic
   round. Every "crash" after that point was self-inflicted.

:hard-rule: **The server is fine until proven otherwise — check by running
it directly.**

```bash
su -l <human> -c "cd <dir> && timeout 25 npx tsx src/server.ts"
```

That returned a clean startup and `SHUTDOWN signal=SIGTERM` (rc=124 is just
the timeout), which proved the code was healthy and the fault was in how I
was supervising it. Do this **before** touching the source.

:trap: **`tmux send-keys C-c` kills the SESSION when the command IS the
session process.** Starting tmux as `new-session -d -s x "./dev.sh"` makes
`dev.sh` PID 1 of that pane, so Ctrl-C ends the pane and the session with
it — a restart becomes a teardown. Start a SHELL instead and send the
command into it:

```bash
su -l <human> -c "setsid tmux new-session -d -s lserver"
su -l <human> -c "tmux send-keys -t lserver 'cd <dir> && ./dev.sh' Enter"
```

Then Ctrl-C stops only the server and leaves a prompt to restart from.

:trap: `su -l` starts in the home dir, so combining it with tmux's
`-c <dir>` silently produced no session at all. Use `cd <dir> &&` inside the
sent keys instead.

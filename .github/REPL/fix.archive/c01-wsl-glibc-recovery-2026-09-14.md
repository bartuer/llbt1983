# C01 WSL glibc recovery: clean reprovision, data salvage, and service restore

Measured and completed on 2026-09-14.

This is the operational companion to
`glibc-private-symbol-wsl26-vs-container24.md`. That note explains the ABI
failure. This one records what was actually done to recover C01, the false
turns that must not be repeated, the exact cutover receipts, and what remains
outside the recovered service stage.

## Final result

C01 now has one production WSL distro named `Ubuntu`:

| property | measured result |
|---|---|
| hostname | `c01wsl` |
| OS | Ubuntu 26.04 LTS |
| glibc | `2.43-2ubuntu2.4` |
| WSL SSH | port 2200, real OpenSSH banner |
| Docker | 29.8.0, daemon active |
| Node | 24.20.0 |
| Copilot CLI | 1.0.84-2 |
| recovered dot-emacs HEAD | `353ad0578a11906854e1380b7fe2cc15b2df0d24` |
| recovered dot-emacs status entries | 107 |
| recovered dot-emacs files | 5,643 |
| recovered root Copilot session-state files | 70 |
| L-server | supervised, real completion returns `ok` |
| wwwrootsdx MCP | supervised, TCP 47390, 6 tools |

The damaged `Ubuntu` registration and temporary `UbuntuClean` registration
were removed only after the replacement passed validation. A clean rollback
export remains on Windows.

## Original failure

Every dynamically linked program in the old Ubuntu distro failed before
`main`:

```text
sed: symbol lookup error: /usr/lib/x86_64-linux-gnu/libc.so.6:
undefined symbol: __nptl_change_stack_perm, version GLIBC_PRIVATE

env: /usr/lib/x86_64-linux-gnu/libm.so.6:
version `GLIBC_2.43' not found
```

The Windows tier still answered and WSL could report the distro as Running,
but no useful Linux program could execute. SSH port 2200 was consequently
dark because `sshd` could not start.

The verdict token was:

```text
GLIBC_PRIVATE loader/libc mismatch
```

`STATE=Running` was not evidence of a functioning userspace.

## The dangerous false turn: the stale alias reached the container

The first donor probe used a stale `C01wsl`/`C02wsl` SSH configuration that
targeted port 2222. Port 2222 is the Azure Linux container tier; Ubuntu WSL is
port 2200.

That made C02 appear to be Azure Linux 3 with glibc 2.38 and led to temporarily
copying Azure Linux runtime files into the damaged Ubuntu 26.04 distro.
Those files recovered enough commands to inspect the old filesystem, but they
were never a valid final repair.

The tier map is:

| port | tier |
|---|---|
| 22 | Windows sshd |
| 2200 | Ubuntu WSL sshd |
| 2222 | `officeagent-dev` container sshd |

:hard-rule: **Never use an Azure Linux container filesystem as an Ubuntu WSL
rootfs donor.** The package manager, loader, libc, and library set are from a
different distribution and glibc release.

:hard-rule: **Identify the endpoint before diagnosing it.** Run `hostname`,
`/etc/os-release`, and `ldd --version` through the intended port. A familiar
SSH banner or fleet key proves software and credentials, not the tier.

## Decision: replace the distro instead of repairing glibc in place

The old root contained a mixed and incomplete runtime after the original
damage and emergency donor copy. Repairing individual loader files could not
establish that the whole dpkg-owned runtime was coherent.

The safe choice was:

1. import a known-good Ubuntu 26.04 fleet image under a temporary name;
2. provision and validate it independently;
3. mount the damaged VHD read-only and salvage only user/workspace state;
4. export the clean distro;
5. replace the production `Ubuntu` registration;
6. restore the service stage;
7. remove the temporary registration only after final validation.

## Clean source image

The replacement came from the smaller nx fleet export:

```text
C:\Users\nx\fleet.tar
bytes=2939381760
sha256=EDD9EC437BF34454FCF04072B05B4C0A29072A29ABFA04E998980E90A73FA8EB
```

It was first imported non-destructively:

```powershell
wsl --import UbuntuClean C:\WSL\UbuntuClean C:\Users\nx\fleet.tar --version 2
```

Before any production-name cutover, `UbuntuClean` measured:

```text
PRETTY_NAME="Ubuntu 26.04 LTS"
ldd (Ubuntu GLIBC 2.43-2ubuntu2.4) 2.43
```

## Bootstrap applied to UbuntuClean

`bin/provision-wsl.sh` and the package conformance scripts were run inside
the clean distro. The resulting baseline included:

```text
Git 2.53.0
Git LFS 3.7.1
Docker 29.8.0
Node 24.20.0
Copilot CLI 1.0.84-2
rg, jq, rsync, pip, tmux, parallel, libicu-dev
```

The package manifest finished with:

```text
c01wsl PKG_OK all=11
```

The recurring warning:

```text
Failed to start the systemd user session for 'root'
```

did not prevent PID 1 systemd, package installation, Docker, SSH, or service
startup. It was not used as a health verdict.

## Read-only salvage from the damaged VHD

The damaged VHD was:

```text
C:\Users\nx\AppData\Local\wsl\
  {3d26108f-d9d2-42b5-b849-35a7ba5ee829}\ext4.vhdx
bytes=63303581696
```

Starting the damaged registered distro for an archive failed with
`Wsl/Service/E_UNEXPECTED`. The safe alternative was:

1. `wsl --shutdown`;
2. mount the VHD read-only;
3. copy the required data in the same transaction;
4. unmount before restarting normal WSL use.

The read-only mount appeared at:

```text
/mnt/wsl/UbuntuDamaged
```

with `ro,relatime`.

### Recovered dot-emacs

The old working tree was copied with rsync while preserving ownership, modes,
hard links, xattrs, `.git`, untracked files, and local modifications.

The bootstrap clone was retained rather than overwritten:

```text
/workspace/dot-emacs.bootstrap-20260914
```

The recovered current tree became:

```text
/workspace/dot-emacs
HEAD=353ad0578a11906854e1380b7fe2cc15b2df0d24
STATUS_LINES=107
FILES=5643
```

Source and recovered HEAD/status receipts were stored under:

```text
/workspace/recovery/c01-ubuntu-20260914
```

### Recovered Copilot session state

Only session-state was copied. Credential and configuration files were
intentionally not copied from the damaged filesystem.

```text
/workspace/recovery/c01-ubuntu-20260914/session-state/root
ROOT_SESSION_FILES=70
```

No bazhou session-state files were found in the damaged root.

## SSH repair on Ubuntu 26.04

Ubuntu 26.04 used socket-activated OpenSSH. Merely writing `Port 2200` to an
`sshd_config.d` file and restarting `ssh.service` left the generated
`ssh.socket` listener on the old port 2222.

The robust recovery path was:

1. normalize all fleet SSH drop-ins to port 2200;
2. remove the temporary `/usr/sbin/sshd` WSL boot command;
3. create `/run/sshd` after tar import;
4. disable `ssh.socket`;
5. enable and restart `ssh.service`;
6. verify the real listener with `ss`, not only `sshd -T`.

The final proof was:

```text
port 2200
active
LISTEN 0 128 0.0.0.0:2200 0.0.0.0:* users:(("sshd",...))
SSH-2.0-OpenSSH_10.2p1 Ubuntu-2ubuntu3.6
```

:trap: after importing a tar, `/run` is a new tmpfs. `/run/sshd` is not part
of the archive and must be recreated before starting `sshd`.

## Persistent WSL anchor

A WSL distro exits when its final command exits. A healthy service observed
inside a one-shot `wsl.exe` command is not evidence that port 2200 remains
reachable afterward.

The standard `wsl-fleet-anchor` scheduled task was registered as `nx` with:

- S4U logon;
- highest run level;
- startup trigger;
- one-minute repeat trigger;
- `StartWhenAvailable`;
- unlimited execution time;
- action:

```text
wsl.exe -d Ubuntu -u root -- /bin/sh -c "exec sleep infinity"
```

The task and a real SSH banner were verified before the temporary distro was
removed.

## Production-name cutover

The validated clean distro was exported first:

```text
C:\Temp\UbuntuClean-final-20260914.tar
bytes=3942082560
sha256=A67ADB4EF4CA1E223A0F5F4464705E7DB26994DA2F0EC15AADC425252FF35619
```

Then:

1. the damaged production `Ubuntu` registration was unregistered;
2. the clean export was imported as `Ubuntu` at `C:\WSL\Ubuntu`;
3. the full baseline validation was rerun;
4. the anchor was retargeted to `Ubuntu`;
5. an external SSH round trip through `C01win` port 2200 was verified;
6. `UbuntuClean` was unregistered.

The export was retained as the clean rollback point. It should not be deleted
until the recovered working session and subsequent bundle work no longer need
that safety net.

## Post-import WSL interop failure

The first restored L-server completion returned HTTP 502:

```text
TOKEN_WSL_WAM_BOOTSTRAP_FAILED -
/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe:
Invalid argument
```

This was below WAM and below L-server. Both `cmd.exe` and `powershell.exe`
failed at exec even though:

- `/mnt/c` was mounted;
- `WSLInterop` was registered in `binfmt_misc`;
- the interpreter was `/init`.

The socket inventory exposed the mismatch:

```text
/run/WSL/1_interop -> /run/WSL/2_interop
/run/WSL/2_interop                 # stale: EINVAL
/run/WSL/1182_interop              # active: cmd.exe succeeds
```

Setting:

```bash
WSL_INTEROP=/run/WSL/1182_interop
```

made Windows executables work immediately. The runtime default was repaired
with:

```text
/run/WSL/1_interop -> /run/WSL/1182_interop
```

`bin/service-up.sh` was updated locally to detect this exact condition by
executing `cmd.exe` against candidate sockets, rather than trusting filenames
or binfmt registration.

:trap: when `service-up.sh` arrives on stdin, the Windows probe must use
`</dev/null`. Without that redirect, `cmd.exe` can consume the remaining
script and produce an empty false-success run.

## Stage-2 service restoration

The current service bundles delivered to `/tmp` were:

```text
lserver.tar.gz
bytes=72154344
sha256=b216208133bcd3cc7c551a86c2949bcaa0da61863a05f69048491eddb3176eb2

wwwrootsdx.tar.gz
bytes=16450560
sha256=88deef76a4459476bd4d331f0540cfee77edf08995f35e358c76208009f09b2f
```

The service stage was applied with the authoritative single-box path:

```bash
python3 bin/fleet.py provision --boxes C01 --stage service
```

The local stage driver was tightened so the caller explicitly enables the
approved MCP TCP port:

```text
MCP_TCP_PORT=47390
```

and so success requires all of:

- L-server `/health`;
- L-server supervisor `STATE HEALTHY`;
- a real Substrate completion;
- healthy wwwrootsdx MCP status;
- the requested TCP listener.

Independent validation returned:

```text
LSERVER_COMPLETION=ok
MCP_TOOLS=6:
  close_all_sessions,close_session,execute_script,
  list_sessions,session_status,start_session
MCP_EXCEL=workbookPath
C01_SERVICE_STAGE_VALID
```

The `workbookPath` result is deliberate: calling `start_session` with empty
parameters reached the Excel-session validation layer. It is stronger than a
bare port or `tools/list` check while avoiding creation of a workbook session.

The supervised state was:

```text
SERVICE_USER=bazhou
WORKDIR=/workspace/lserver/L-server
L-server pane alive on bazhou's tmux socket
wwwrootsdx-mcp HEALTHY on bazhou's private launcher/socket
11434 LISTEN
47390 LISTEN on 127.0.0.1
```

## What was not restored

The clean distro's Docker daemon is healthy but initially contains no
`officeagent:devlatest` image and no `officeagent-dev` container. Port 2222 is
therefore not part of this completed recovery.

That is stage 3, the harness/container stage:

- OfficeAgent repository and dependencies;
- `officeagent:devlatest` image;
- `officeagent-dev`;
- container SSH on 2222;
- api-server tmux and health;
- Excel/WebView2 harness finish lines.

Do not call the entire C01 harness recovered from the stage-2 result. The WSL
base and service stage are recovered; the container/harness stage must be
rebuilt through its own scripts.

## Ubuntu 26.04 Emacs follow-up

Build findings were copied to:

```text
/workspace/dot-emacs/.github/REPL/fix.archive/
```

The new builder lives at:

```text
/workspace/dot-emacs/build/emacs-30.1-treesitter-ubuntu-26.04
```

Measured compiler adaptation:

```text
gcc-14             14.3.0-14ubuntu1
libgccjit0         14.3.0-14ubuntu1
libgccjit-14-dev   14.3.0-14ubuntu1
```

The Docker image `caapi/amd64.emacs30.1:26.04` built successfully and its
builder smoke test loaded Emacs 30.1 and vterm. The final manifest/package
rebuild was stopped at the user's request because an active dot-emacs session
was using C01.

No final 26.04 tarball is claimed yet.

The 26.04 artifact must not contain core target glibc files:

```text
libc.so.6
libm.so.6
ld-linux-x86-64.so.2
```

It must be extracted and smoke-tested in a separate fresh `ubuntu:26.04`
container before any fleet deployment.

## Repeatable recovery checklist

1. Identify the actual tier and port before selecting a donor.
2. If the loader is mixed, stop repairing individual files.
3. Import a clean same-release distro under a temporary name.
4. Provision and validate it before touching the production registration.
5. Shut WSL down and mount the damaged VHD read-only.
6. Recover workspace/session data, not system libraries or credentials.
7. Export and hash the clean distro before unregistering the damaged one.
8. Import the clean export under the production name.
9. Recreate `/run/sshd`, disable stale socket activation, and verify port 2200.
10. Register the persistent WSL anchor and test SSH after the one-shot command
    has exited.
11. Execute a Windows program from WSL; if it returns EINVAL, test the actual
    `/run/WSL/*_interop` sockets.
12. Deliver and hash service bundles.
13. Require real L-server completion and functional MCP validation.
14. Treat stage 3 as separate; an empty Docker daemon is not a recovered
    container tier.

## Local repository state

This recovery intentionally leaves local, uncommitted cluster changes in:

```text
bin/service-up.sh
bin/fleet.py
```

There was already an unrelated modification in:

```text
bin/harness-images.sh
```

No commit is part of this write-up request.

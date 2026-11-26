# The provisioning path — WSL is the center

User ruling 2026-09-09, verbatim:

> "now it is clear, WSL provide 1. fast ext4 /workspace 2. Windows auth:
> ADO,FEED, 3. LLM, the L-server 4. remote exec the Windows host App, like
> oagent-mcp, 5. docker container management, so it is the center of
> provision, let's make that clear, stable and fast"

And, from the turn before:

> "first setup Windows ssh on nx account, and keep sv relay on Windows
> layer, c02win then prepare a oneline ps1 copy to C:\Users\bazhou, I will
> bring up UbuntuFleet WSL (entra bazhou related) with git, ghcp, GCM,
> L-server, microsoft seed NPM and PIP works, from c02 -> c02e ... from the
> c02e we can run another one line ps1 to provision the Windows: VSO,
> docker, webview2, Excel (innerring)"

## Why WSL is the center and not a client

The instinct is that Windows is the machine and WSL is a guest on it.  On a
Dev Box that is backwards.  Every one of the five capabilities the work
actually needs is *better* on the Linux side, and two of them exist **only**
there:

| # | Capability            | Why WSL and not Windows                                  |
|---|-----------------------|----------------------------------------------------------|
| 1 | `/workspace`          | ext4 on the VHDX.  `/mnt/c` is 9p and is an order slower. |
| 2 | Windows auth: ADO, feeds | GCM + the WAM bridge reach *through* interop to the signed-in Windows identity.  Linux alone cannot; Windows alone has no unix toolchain. |
| 3 | LLM — L-server        | Node/tsx.  Serves `127.0.0.1:11434` to Windows *and* to the sibling distro. |
| 4 | Remote exec of Windows apps (oagent-mcp) | Interop is one-way-callable: WSL can launch `.exe`; a Windows process cannot as easily drive a Linux tree (see the GCM CWD trap). |
| 5 | Docker                | The engine is Linux.  Docker Desktop is a shim around exactly this. |

So the Windows layer's whole job shrinks to: **be reachable, and host the
apps WSL drives.**  That is the shape the path below encodes.

## The path

```
  helix
    │  (1) REST, once per box — the ONLY REST in steady state
    ▼
  c02win ── Windows sshd on `nx` (local SAM) ── sv relay stays HERE
    │
    │  (2) stage a one-line ps1 into C:\Users\bazhou
    ▼
  human runs it → imports UbuntuFleet → c02e (Entra, port 2223)
    │
    │  (3) c02e is now the center: git, ghcp, GCM, L-server, npm/pip seed
    ▼
  (4) from c02e, ONE line back over interop provisions Windows:
      VS Code, docker, WebView2, Excel (innerring)
```

Step 1 is `nx` because **Windows OpenSSH cannot authenticate an Entra-only
account** — it mints an S4U token and Windows will not produce one for a
cloud-only principal.  See `windows-ssh-entra-impossible.md`.  That is not a
configuration we failed to find; it is a wall.

Step 2 exists **because** of step 1's wall.  We cannot ssh in as `bazhou`,
so we hand `bazhou` an artifact and they run it.  This is R-IDENTITY:
*bridge the two namespaces with artifacts, never with identity.*

Stage the file in `C:\Users\bazhou`, **not** `C:\Windows\Temp`.  Windows
Temp grants `Users:(WD,AD,X)` — write and traverse, **no read-data** — so
the human's `ls *.ps1` returns empty and the file looks like it was never
copied.  It was.  They just cannot see it.

## Can we go c02win → c02e directly, skipping the fleet distro? (`/kiss`)

Measured, both distros:

```
FLEET (c02)   user=root node=v24.20.0 gcm=yes
HUMAN (c02e)  user=root node=v24.20.0 gcm=yes  L-server serving
```

Functionally identical.  The fleet distro provides **nothing** the human one
lacks, so as a *provisioning* hop it is removable — the second ps1 can and
should run from c02e.

But they are not interchangeable, and the difference is **lifetime**, not
capability:

```
ANCHOR = Running, runs_as = nx      # keeps the FLEET distro alive
SESSION = bazhou  Active            # the HUMAN distro's only reason to exist
```

WSL is per-user (`HKCU\...\Lxss`); there is no machine-wide form.  The fleet
distro is held up by the `wsl-fleet-anchor` scheduled task running as `nx`
via S4U.  The human distro has no anchor and **cannot** have one — S4U is
the very thing Entra accounts cannot do.  It lives while `bazhou` is signed
in and dies with the session.

So the ruling is a split by *role*, not by preference:

- **c02e (human)** — the center.  Interactive work, L-server, anything
  needing the Entra identity.  Requires a signed-in human.
- **c02 (fleet)** — the unattended arm.  Survives logoff, reboots back,
  answers to the fleet.  This is what makes 31 boxes a cluster rather than
  31 desktops.

Dropping the fleet distro would buy simplicity and cost unattended
operation, which is the entire point of the fleet.  Keep both; stop treating
the fleet distro as a *step on the way to* the human one.

## Traps, all paid for in this session

**`winget` is a per-user Appx.**  I recorded "winget PRESENT" after
measuring as `bazhou`.  As `nx`:

```
WINGET_CMD = NOT_FOUND
APPX       = none-for-this-user
```

It failed *silently* — no output, no exit code, `$LASTEXITCODE` empty.  Any
provisioning that shells out to winget from the ssh account is a no-op that
reports success.  Install machine-wide MSIs by direct download instead.

**The L-server "sign-in" is not an auth bug.**  Real cause:

```
TOKEN_WSL_WAM_BRIDGE_FAILED  error=spawn /mnt/c/wam/.venv/Scripts/python.exe ENOENT
```

`acquire-token.ts` shells out to a **Windows** Python that uses the MSAL WAM
broker to borrow the identity already signed into Windows.  With the venv
missing it falls back to device code — which is what the human sees, and
which looks exactly like broken auth.  The fix is a venv, not a credential:

```bash
# as bazhou, so WAM sees the right identity
cd /mnt/c/wam && /mnt/c/Python/Python312/python.exe -m venv .venv
./.venv/Scripts/python.exe -m pip install -r requirement.txt   # note: singular
```

It must be a **Windows** venv at `/mnt/c/wam/.venv` — a Linux venv there
satisfies the path check and still cannot reach WAM.

**Python 3.9 is preinstalled and too old.**  `C:\Python\Python39` ships on
the image; `substrate.py` uses `X | None`, which needs 3.10+:

```
TypeError: unsupported operand type(s) for |: 'type' and 'NoneType'
```

Installed 3.12.8 machine-wide to `C:\Python\Python312`.

**CRLF hides real diffs.**  `git diff` on `config.ts` showed the whole file
rewritten; `git diff --ignore-all-space --stat` showed the truth: 5 added
lines mapping `gpt-55-reasoning` → `dev-gpt-55-reasoning`.  When a Windows
editor has touched a file, always read the diff with `--ignore-all-space`
before concluding anything about what changed.

**Windows GCM cannot read a Linux CWD.**  It crashes enumerating config from
`//wsl.localhost/...`.  Run git from `/mnt/c/...`.

## Stable and fast — what "clear, stable, fast" means here

- **Clear** — one center (c02e), one unattended arm (c02), one reachable
  shell (c02win on `nx`).  Three roles, no overlap.
- **Stable** — every capability asserts a *postcondition on the value*, not
  on an exit code.  Silent success is the failure mode of this whole estate:
  winget, the ACL, the CRLF diff, `ls *.ps1` all reported fine while doing
  nothing.
- **Fast** — keep work on ext4.  ssh, never REST: measured 279,990 ms for a
  REST customization group vs ~800 ms for `ssh C01win 'hostname'` and 13 ms
  box-to-box on the mesh.

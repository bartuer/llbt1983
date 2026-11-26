# The Windows tier was measuring WSL — and a convenience config broke the next box

MEASURED 2026-09-13/14 across c01–c04. Two independent findings that
share one shape: **a check that looked green on the boxes it was tested
on, and wrong on the boxes it was not.**

## 1. `-t win` was answering from Linux

```
fleet-ssh.sh -t win os='uname -s'     ->  Linux    on 4/4
fleet-ssh.sh -t win node='node -v'    ->  v24.21.0
ssh c03win 'where node && node -v'    ->  v18.20.6
```

On a `cNNwin` host, sshd hands `bash -s` to whatever `bash` resolves to
on the **Windows** PATH — which on these boxes is **WSL's bash**. So the
probe hopped straight back into the distro and answered as the distro,
under a column header saying Windows.

Every "Windows tier" table produced this session was WSL. That includes
one I published: `winbuild` reported node v24.21.0 as the Windows
toolchain when Windows really had v18.20.6.

**Fix:** on `-t win`, each command is hoisted into
`powershell.exe -NoProfile -NonInteractive -Command "<cmd>"`. A probe
that already names `powershell.exe`/`cmd.exe` is left alone. The
transport, the stdin delivery and the CRLF strip are unchanged — only
the interpreter differs. Now reports `Win32NT` 4/4; WSL tier unaffected;
parse bench still 9/9.

:trap: **the failure was SILENT and UNIFORM.** All four boxes agreed, and
agreement reads as corroboration — the same trap as the earlier
`grep -c '.git'` = 54. Uniformity across a fleet is evidence about the
PROBE at least as often as about the fleet.

### What it hid: Windows node drift

```
BOX  WINDOWS NODE   after provisioning
c01  v24.14.0       v24.14.0
c02  v24.14.0       v24.14.0
c03  v18.20.6       v24.14.0
c04  v18.20.6       v24.14.0
```

This matters because **Windows node is a STAGE-2 (service) dependency,
not a build one**: L-server's WAM bridge shells out to a Windows node to
run native MSAL. A stale one fails AUTH with
`TOKEN_WSL_WAM_BRIDGE_FAILED` — a message that never mentions node.

Shipped as `bin/win-node.ps1` + `fleet.py --stage winnode`:

- the official **win-x64 zip**, because there is no winget on these boxes
  (measured ABSENT on c03/c04) and the MSI wants an interactive install;
- unpacked **beside** the existing install and prepended to the MACHINE
  PATH — overwriting `C:\Program Files\nodejs` in place would break the
  running api-server and WAM bridge, both of which hold node open;
- MACHINE scope, not User: the service runs as a different principal than
  whoever provisions the box.

## 2. `base-index 1` broke c03 — a config that could not break its test box

The fleet tmux config was added for one reason: **no box could scroll a
pane.** `~/.tmux.conf` was ABSENT on c01–c04 *and* helix, so reading the
WAM stack trace (≈10 lines × 5 retries) showed only the last screenful.

Along with `mouse on` I added `base-index 1` as an operator convenience.
On c03 that produced:

```
can't find window: 0
STATE BROKEN ... listeners=0        # pane shows a bare root prompt
```

The L-server supervisor hardcodes
`tmux send-keys -t "$SESSION:0.0"` (`wam-lserver-tmux:291`). With
`base-index 1` the first window is `1`, so the session was **created**
and the service was never typed into it.

:hard-rule: **a scrollback convenience must never renumber windows a
service addresses by index.** A supervisor that hardcodes `:0.0` is
entitled to window 0.

### The part worth keeping: why testing on c02 proved nothing

c01 and c02 were unaffected — **only because their panes had started
before the config existed.** A running tmux server does not re-read its
config, so the boxes I verified on were immune by accident.

The config broke the **next** box, not the one under test. Any check of
the form "I applied it here and here is still fine" is blind to this
whole class: the damage lands on the first box provisioned *after* the
change.

The honest test is the one that was eventually run — a box that never saw
the debugging (c04) and a **recreated pane** on an already-provisioned
box:

```
kill-session -> start -> STATE HEALTHY, mouse=on
```

That second one matters because it distinguishes "source-filed once into
a live server" from "read at server start" — only the latter survives.

## The three-principal loop is not optional

`tmux-conf.sh` installs for the human, for root, and for root inside the
container, then `source-file`s into each running server. Measured proof
that one home is not enough:

```
c02   root=on  container=on  bazhou=no-server
c03   bazhou=on              root=no-server
```

Different principals own the live server on different boxes — c01/c02 run
L-server under the bundle's supervisor (`SERVICE_USER=root`), c03/c04 ran
the older human-owned launcher. Installing into `$HOME` alone would have
looked fixed and left the pane that matters unscrollable.

## Result

```
BOX  :11434  :47390  LAYOUT  SUPERVISOR     MOUSE  WIN_NODE
c01  ok      LISTEN  NEW     STATE HEALTHY  on     v24.14.0
c02  ok      LISTEN  NEW     STATE HEALTHY  on     v24.14.0
c03  ok      LISTEN  NEW     STATE HEALTHY  on     v24.14.0
c04  ok      LISTEN  NEW     STATE HEALTHY  on     v24.14.0
```

Both fixes are wired into `fleet.py` as stages (`--stage tmuxconf`,
`--stage winnode`) running BEFORE service, so a new box never has either
gap — R-REPEATABLE's second half, not a one-off repair of the boxes that
happened to have it.

---

## Two more win-tier false readings (2026-09-18)

Same family as the one above — the Windows tier answered, but what the
reader concluded was wrong. Both were caught only by a control.

### 1. `-Command "a; b; c"` OVER SSH KEEPS ONLY THE LAST STATEMENT

```bash
ssh c05win 'powershell -NoProfile -Command "whoami; (Get-Command Restart-Computer).Name; (Get-CimInstance Win32_OperatingSystem).LastBootUpTime"'
  ->  Friday, September 11, 2026 10:57:48 AM        # ONLY the third
```

Three shells of quoting (bash → ssh → Windows `powershell.exe`) eat the
separators. **The failure is silent and reads as "the earlier statements
returned nothing"** — which invites the conclusion that the cmdlet is
missing or the identity is wrong. It is neither.

Stage a `.ps1` and run it with `-File`. Same box, same minute:

```bash
scp probe.ps1 c05win:'C:/Users/nx/probe.ps1'
ssh c05win 'powershell -NoProfile -ExecutionPolicy Bypass -File C:\Users\nx\probe.ps1'
  cpc-bazho-zlp0k\nx
  RESTART_CMD=available
  LASTBOOT=09/11/2026 10:57:48
  UPTIME_DAYS=6.9                                    # all four lines
```

:hard-rule: **NEVER put a multi-statement PowerShell program inside
`-Command` over ssh.** Stage the file. This is the same lesson as the
`bash -s` stdin rule for the WSL tier — do not let an intermediate shell
reinterpret the program.

### 2. A ROUTE FAILURE REPORTED AS A TIER FAILURE

A plan item recorded *"THE WINDOWS TIER IS DOWN FLEET-WIDE — sshd on :22
refuses on 5/5"* and, on that basis, declared a reboot test impossible
and needing an Azure-side change. **The tier was up the whole time.**

```
c03  mesh 10.30.5.71:22  refused   ·  relay c03win  OK
c05  mesh 10.30.5.74:22  refused   ·  relay c05win  OK
```

Same tier, same minute, two routes. The mesh `:22` refusal is the
**expected** state (peer-to-peer TCP is denied by an NSG below the WSL
layer); the relay is how every `*win` probe in this repo already reaches
Windows.

:hard-rule: **"5/5 refused" IS A ROUTE FACT UNTIL A SECOND ROUTE SAYS
OTHERWISE.** Uniformity reads as corroboration and is the most persuasive
form of a wrong answer. Before writing "the tier is down", dial it the
other way.

The cost of not doing so: one item carried a fabricated blocker
("no transport exists, needs Azure") for hours, when the real constraint
was merely that every box was busy.

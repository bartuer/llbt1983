# SERVICE (stage 2) — the readiness checklist

MEASURED 2026-09-18. Gate: `bin/service-ready.sh`. Plan: `06.service.stage.org.txt`.
Execution plans: **13.service.provision** / **14.service.repair**.

**What stage 2 owns**: THREE long-running WSL services, each on its own
socket, each supervised, each coming back after a crash with nobody
watching. Stage 1 must be green first — `service-ready.sh` exits **3**
("cannot tell") rather than red when it is not.

## The gate as shipped

```
BOX  RG  JQ  PARALLEL  LSERVER  P11434  MCP  P47390  GHCP  EMACS  VERDICT
```
exit **0** ready · **1** a gap · **2** bad args · **3** stage 1 not green.

:trap: **exit-code doc drift** — plan `06:199` says 2 = CANNOT TELL; the
script uses **3**. Match the sibling gates, not the prose.

## The three services

| service | port | tier / socket | supervisor | enabled? |
|---------|------|---------------|------------|----------|
| lserver | :11434 | ROOT's tmux socket | `lserver-supervise.{service,timer}` | must be |
| wwwrootsdx-mcp | :47390 | the HUMAN, explicit `-S ~/.local/state/wwwrootsdx/tmux.sock` | `wwwrootsdx-mcp.{service,timer}` | must be |
| fleet-token | :11435 | systemd, `/opt/fleet-token` | `fleet-token.service` | **active AND enabled 5/5** |

:trap: **three services, three DIFFERENT tmux servers.** A tmux server is
per-user (`/tmp/tmux-<uid>/`), `cNNwsl` logs in as ROOT and `cNNu` is the
human, and the MCP socket is not a default socket at all. `ssh cNNwsl &&
tmux ls` shows **one session of three**.

:trap: **capturing lserver's pane as ROOT lies UNIFORMLY** — a bare
`tmux capture-pane -t lserver` over `-t wsl` returned **0 lines on 5/5**,
a clean, consistent, entirely false "every proxy is dead".

## The facts

**11 facts.**  Same four columns as stage 1, with SURVIVES carrying BOTH
events this tier must withstand — a reboot and a WSL crash.  They are not
the same test: the seven-hour divergence was green on reboot-survival and
red on crash-recovery.

| # | fact | SCRIPT (provisions) | QUERY (one fleet_ssh line) | SURVIVES | REPAIR |
|---|------|---------------------|---------------------------|----------|--------|
| S1 | toolchain: rg · jq · parallel (`dpkg -s`, never `command -v`) | `service-provision.sh:73-96` | yes | reboot yes · crash yes | none⁵ |
| S2 | node at the pinned major | `service-up.sh:85` | yes | reboot yes · crash yes | same |
| S3 | lserver `/health` answers on :11434 | `service-provision.sh:125-145` | yes | reboot yes · crash yes | `lserver-supervise.timer` |
| S4 | lserver returns a real **completion**, not just a bound socket | `service-up.sh:370-408` | **not in the gate**¹ | reboot — · crash — | — |
| S5 | lserver tmux session attachable on ROOT's socket | `service-up.sh:428-456` | yes | reboot yes · crash yes | supervise unit |
| S6 | wwwrootsdx-mcp socket exists + :47390 LISTEN | `service-provision.sh:148-160` | yes | reboot yes² · crash yes | `wwwrootsdx-mcp.timer` |
| S7 | **fleet-token :11435 mints a real token** | `service-provision.sh:162-195` | **not in the gate**³ | reboot yes · crash yes | `fleet-token.service` |
| S8 | GHCP CLI installed + logged in | `service-provision.sh` | yes | reboot yes · crash yes | none⁵ |
| S9 | emacs 30.1 in the distro | `service-provision.sh` | yes | reboot yes · crash yes | none⁵ |
| S10 | `loginctl enable-linger` for the human | `service-up.sh:120` | yes | reboot yes · crash **drift**⁴ | — |
| S11 | every unit **`is-enabled`**, not merely `is-active` | per-unit | `defend` only | reboot — · crash — | — |

¹ the strongest G1 signal lives in the **provisioner**, so it is never
re-asserted after provisioning. `P11434` only asserts a bound socket.
² gained a `.timer` only after a real VM restart brought :47390 back as 0
with nothing on the box to start it.
³ `grep -n 11435 bin/service-ready.sh` → **0**. A box with a dark :11435
prints `READY` exit 0 while every git/npm/pip on it is dead.
⁴ enabled on c04/c05 only; `service-provision.sh` never calls
`service-up.sh`, so two provisioners have divergent coverage.
⁵ reboot-durable, so low risk — but a wipe is silent until the gate runs.

## The probes — copy-pasteable, per unit (plan 13 item 4.1/4.2)

The `QUERY` column above says *whether* a fact is queryable. These are the
lines that query it, so a reader never has to open a provisioner to learn
what healthy looks like.

**SIX units, not five.** The five supervision units plus
`fleet-token.service`, which `service-provision.sh` step 6 also installs.

:trap: **probe the unit's REAL name.** `fleet-token-server` returns
`not-found` on 5/5 — a clean, uniform, entirely FALSE "nothing supervises
this". The names are read off a box, never guessed:

```bash
systemctl list-units --all "lserver*" "wwwrootsdx*" "tmux-sock*" "fleet-token*"
```

```bash
# active and enabled are DIFFERENT questions -- ask both.
.github/skills/fleet_ssh/fleet-ssh.sh   lstmr='systemctl is-active  lserver-supervise.timer'   lstmr_en='systemctl is-enabled lserver-supervise.timer'   mcptmr='systemctl is-active  wwwrootsdx-mcp.timer'   mcptmr_en='systemctl is-enabled wwwrootsdx-mcp.timer'   sock='systemctl is-active  tmux-sock-watch.service'   sock_en='systemctl is-enabled tmux-sock-watch.service'

.github/skills/fleet_ssh/fleet-ssh.sh   tok='systemctl is-active  fleet-token.service'   tok_en='systemctl is-enabled fleet-token.service'   lssvc_en='systemctl is-enabled lserver-supervise.service'   mcpsvc_en='systemctl is-enabled wwwrootsdx-mcp.service'   mint='timeout 90 curl -s --max-time 80 http://127.0.0.1:11435/token/ado | wc -c'
```

MEASURED 2026-09-18, identical on 5/5:

| column | healthy value | note |
|---|---|---|
| `LSTMR` / `LSTMR_EN` | `active` / `enabled` | |
| `MCPTMR` / `MCPTMR_EN` | `active` / `enabled` | |
| `SOCK` / `SOCK_EN` | `active` / `enabled` | |
| `TOK` / `TOK_EN` | `active` / `enabled` | |
| `LSSVC_EN` | **`static`** | correct — no `[Install]` section |
| `MCPSVC_EN` | **`disabled`** | correct — its **timer** owns boot |
| `MINT` | **2511–2516** | a real token, not a bound port |

:hard-rule: **GRADE PER UNIT, NEVER AS A SET.** Two of the six cannot be
`enabled` and are right that way. A blanket `is-enabled=enabled` check
REDS a correctly provisioned box on 5/5 — and a check that cries wolf gets
deleted. Print `static`/`disabled` as VALUES, not as failures.

:trap: **grade the MINT, not the port.** `/token` (without `/ado`) returns
a 200-shaped `{"error":"not found","endpoints":[...]}` that scores as "server
up" if matched loosely. ~2.5k of token is the only proof the mint works.

## Red cell → one repair (plan 14 item 3.3)

Every column the gate renders, with the command that fixes it. **No cell
says "investigate"** — a verdict that cannot name its own repair makes the
reader re-derive it at 03:00, which is when this table gets read.

Run as root on the box unless noted. Every command is **idempotent**: safe
to re-run on a box already in the target state, so nobody has to decide
whether it is safe to try.

| column | red value | repair |
|--------|-----------|--------|
| `RG` `JQ` `PARALLEL` | `NO` | `bash bin/service-provision.sh <box>` (step 1-2) |
| `LSERVER` | `BROKEN` | `runuser -u bazhou -- tmux kill-session -t =lserver` then let the timer re-run — plan 13 **2c.1** |
| `LSERVER` | `ABSENT` | `sudo /usr/local/sbin/wam-lserver-tmux` (the supervisor handles this shape) |
| `P11434` | `NO` | `sudo systemctl start lserver-supervise.service` |
| `COMPL` | `NOSTOP` / `NOCONT` | `sudo /usr/local/sbin/wam-lserver-tmux` — a bound port is not a completion |
| `MCP` | `NO` | `sudo systemctl start wwwrootsdx-mcp.service` |
| `P47390` | `NO` | `sudo systemctl start wwwrootsdx-mcp.service` |
| `TOKEN` | `DOWN` / `SHORT<n>` / `ERR` | `sudo systemctl restart fleet-token.service` |
| `FTOKEN` | `NOACT` | `sudo systemctl start fleet-token.service` |
| `FTOKEN` | `NOENA` | `sudo systemctl enable --now fleet-token.service` |
| `FTOKEN` | `NOUNIT` | `bash bin/service-provision.sh <box>` (step 6) |
| `LSUPT` | `NOACT`/`NOENA` | `sudo systemctl enable --now lserver-supervise.timer` |
| `MCPT` | `NOACT`/`NOENA` | `sudo systemctl enable --now wwwrootsdx-mcp.timer` |
| `GHCP` | `NO` | `bash bin/service-provision.sh <box>` — then ONE human `copilot login`, distributed per the GHCP-auth rule |
| `EMACS` | `NO` | `bash bin/service-provision.sh <box>` |
| **whole row** | `(unreachable — stage 1 not green)` | **not a service fault.** `bin/box-ready.sh <box>` — exit 3 means CANNOT TELL |

:trap: **`LSERVER` has two red words and they take OPPOSITE repairs.**
`ABSENT` the supervisor fixes itself; `BROKEN` it *refuses* to fix, and
re-running the supervisor re-derives the refusal forever. Read the word,
not the colour.

:trap: **six of these commands are `service-provision.sh`**, and that is
the point: a toolchain or unit gap is a PROVISIONING defect, not something
to patch by hand on one box. Hand-patching is what left the GOAL-2 defence
hand-placed on 5/5 with `grep -c` = 0 in the provisioner.

## `service` ≠ `defend` — the seven-hour lesson

```
service   is it up RIGHT NOW?
defend    when it dies, does it come BACK — with nobody watching?
```

Those two diverged for **seven hours** on 2026-09-16: every port green on
5/5 while the lserver session was unreachable on 5/5, because the
boot-time supervisor had hit an unrecoverable state and *nothing on the
box re-ran it*.

:hard-rule: **A GREEN `service` TABLE IS NOT EVIDENCE OF DEFENCE.** Both
questions must be asked, and `is-active` is not `is-enabled` — a guard
that is active but not enabled is armed *until the next reboot* and
silently absent after it.

## The gaps this checklist exists to close

1. **The entire GOAL-2 defence has NO PROVISIONER.**
   `lserver-supervise.{service,timer}`, `wwwrootsdx-mcp.{service,timer}`
   and `tmux-sock-watch.service` were installed **by hand** on c01–c05.
   `grep -c lserver-supervise` → **0** in every provisioner. A sixth box
   provisioned today gets the three services and **none** of the
   retry/boot machinery — exactly the half-recovery Phase 7 spent itself
   closing, and it violates the plan's own Main Loop (E).
2. **:11435 is not graded by the stage-2 gate** — the `service` *recipe*
   grades it, so the fleet recipe is ahead of the gate.
3. **Neither `is-enabled` nor the timers are graded** by the gate at all.
4. **`MCP` hardcodes `/home/bazhou`** (`service-ready.sh:111`); the probe
   runs as root, so the `-o` fallback is doing the real work.
5. **`linger` drift** — two provisioners, divergent coverage.
6. **repo/running skew on the token server** — `/opt/fleet-token` runs
   `CACHE_MARGIN_MS` while three checkouts still carry the `60_000` bug.
   The *obvious* repair (install from the box's own clone) silently
   regresses it.
7. **No logrotate for `/var/log/fleet-token.log`** — `copytruncate` is
   required because `append:` holds the fd.

## Still open upstream (plan 06)

- **G6 CRASH** — two mechanisms found (root-owned sockdir at boot; a
  *spontaneous* delete on unbroken uptime), neither the whole account.
  The inotify trap is armed 5/5 and **fired for real** 2026-09-17T02:35Z
  without naming a culprit. Closable by evidence or by a written
  "unexplained".
- **7.3 socket out of `/tmp`** — DEFERRED on purpose: it would blind the
  trap, and the blast radius is wider than the item assumed.

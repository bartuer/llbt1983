# What WSL provides the container: five things, and how each is reached

Measured on helix 2026-09-09 from **inside** `officeagent-dev`
(`c3944b87cd15`). Every number below was run, not recalled.

The container is not self-sufficient. Four services come from the WSL
distro underneath it, and a fifth (`oagent-mcp`) runs beside it in the
container — **each arriving by a different mechanism**. Confusing them is
what made a day of ssh debugging hard: one is a filesystem, one is a
file, one is a TCP endpoint, one is not reachable from the container at
all, and the last owes nothing to WSL.

| # | what | mechanism | address / path |
|---|------|-----------|----------------|
| 1 | ext4 I/O | bind mount | `/workspace`, `/agent`, `/root/.copilot` |
| 2 | repo / seed auth | bind-mounted **files** | `/root/.copilot/config.json`, `*.tar.gz` |
| 3 | LLM endpoint | TCP | `host.docker.internal:11434` |
| 4 | Windows process | **not direct** — ssh or CDP | `helixwin`, `host.docker.internal:9222` |
| 5 | `oagent-mcp` → Excel | in-container HTTP bridge | `localhost:6011/api/execute-officejs` |

## 1. The ext4 I/O

Not a network filesystem and not a copy — the distro's own ext4 volume,
bind-mounted into the container:

```
/dev/sdd -> /workspace                    ext4
/dev/sdd -> /agent                        ext4
/dev/sdd -> /root/.copilot                ext4
/dev/sdd -> /agent/logs/ws-capture        ext4
/dev/sdd -> /home/jovyan/.claude/projects ext4
/dev/sdf -> /etc/resolv.conf, /etc/hostname, /etc/hosts
```

`df` shows **1007 GB, 216 GB used, 740 GB free**, and the throughput is
local-disk, not virtualised-share:

```
write 512 MB, conv=fdatasync   ->  135 MB/s
read  512 MB (page cache warm) ->  5.4 GB/s
```

**This is also a control channel.** `/workspace` is the *only* path that
reaches the distro without ssh, so when ssh is broken it is how a script
gets in and how its output comes back. That mattered on 2026-09-09: the
distro's sshd was down and `/workspace/fix-wsl-ssh.sh` was the way to
repair it.

**Do not confuse it with a fleet share.** It is one box's disk. Nothing
written here is visible to C01/C02 — that is what the mesh is for.

## 2. The auth to repo / seed

Files, not a service. They arrive over the same bind mount, which is why
the container needs no credential of its own:

```
/root/.copilot/config.json                          1370 B   GHCP CLI auth
/root/.copilot/amd64.arcadia.dev.base.azl3.0.tar.gz   78 MB
/root/.copilot/amd64.arcadia.dev.rs.azl3.0.tar.gz    291 MB
/root/.copilot/amd64.arcadia.emacs30.1_azl3.0.tar.gz 275 MB
```

`/root/.copilot` in the container **is** `~/.officeagent/copilot` in the
distro. That is the whole mechanism: the human authenticates once on the
host, and the container inherits the credential by mount.

Measured absences, stated so nobody hunts for them:

- **no `~/.npmrc`** in the container
- **no git credential helper** — `git config --get credential.helper` is
  empty, which is why pushes go `ssh host` and run on the distro, where
  Git Credential Manager lives.

**The consequence for the eval:** a container started *without* the
`~/.officeagent/copilot` mount is unauthenticated, and the failure shows
up deep inside a leg as a model call failing — not as a startup error.

## 3. The LLM endpoint (L-server)

TCP, and the address is specific:

```
host.docker.internal:11434   -> HTTP 200 on /v1/models
172.17.0.1:11434             -> fails
10.18.2.161:11434            -> fails
127.0.0.1:11434              -> fails
```

The container's own environment agrees:

```
COPILOT_PROVIDER_BASE_URL=http://host.docker.internal:11434/v1
```

**`host.docker.internal`, not the docker gateway.** This is the single
most counter-intuitive line in this document, and getting it wrong cost
hours. `172.17.0.1` answers for *published container ports* only; the
**host's own daemons** — L-server, the distro's sshd — live on
`host.docker.internal`. Two different roles, two different addresses.

Use the **name**, never its current literal (`192.168.65.254`): docker
rewrites `/etc/hosts` on restart, so the name survives what the IP does
not.

## 4. The Windows process

**This is the one WSL does *not* hand the container directly.**

```
/mnt/c                     absent in the container
/proc/sys/fs/binfmt_misc/WSLInterop   empty
```

There is no interop and no drive mount, so the container cannot launch
`powershell.exe` the way the distro can. Two indirect routes exist:

- **ssh** — `ssh helixwin` returns `CPC-bazho-DOABL`. Three hops
  (`sv` → Windows → ...), and it is how provisioning scripts run.
- **CDP** — `host.docker.internal:9222`, which is how the eval drives
  Excel's WebView2. Measured **down** at the time of writing (000),
  because Edge had not been launched; `eval/host/start-edge-cdp.ps1`
  starts it.

**Why this matters for the eval:** the workload is *split*. The
api-server and the harness run in the container; Excel, WebView2 and the
pane run as **Windows** processes. The join between them is CDP on 9222
plus the pane's websocket to `:6010`. Neither side can do the other's
half, and the container's half of that bridge is not a WSL feature at
all — it is a published port and an ssh path.

## 5. `oagent-mcp` — how Excel actually gets driven

This is the fifth service and the one that closes the loop, because it is
what turns "a container with an api-server" into "something that can
change a spreadsheet".

**It does NOT talk to CDP.** That is the correction worth writing down,
because the natural assumption is that anything driving Excel must speak
to the browser. MEASURED in `ea_mcp/bridge_client.py`:

```
DEFAULT_BRIDGE_URL = "http://localhost:6011/api/execute-officejs"
```

with the contract:

```
POST {"script": "<Office.js snippet>", "timeoutMs": <int>}
  -> {"success": true,  "result": "<return value>", "consoleOutput": [...]}
  -> {"success": false, "error":  "<message>",      "consoleOutput": [...]}
```

served by `modules/api/src/websocket/handlers/officejs-bridge-handler.ts`.
So the path is:

```
oagent-mcp  --HTTP-->  :6011 bridge  --ws-->  the pane  --Office.js-->  Excel
```

Measured in this container:

```
localhost:6010  -> 200   the external API / pane websocket
localhost:6011  -> 404 on /health   (expected: it serves only the
                                     bridge POST path, not /health)
```

Both are **in-container localhost**. `oagent-mcp` therefore needs nothing
from WSL directly — it is a client of the api-server that already runs
beside it. Launched with `python3 -m ea_mcp`.

**Where CDP fits, and who owns it.** CDP on 9222 belongs to the EVAL
HARNESS, not to the MCP. Measured — the consumers are
`eval/host/api/src/capture/browser-trace.mjs`, `eval/dc_bench/preflight.py`
and `smoke_llm.py`. It is used to *observe and attach to* the WebView2
browser (tapes, per-leg CDP ports, trust-dialog handling), while
`oagent-mcp` *drives the workbook* through Office.js.

Two different jobs on two different transports:

| | transport | job |
|---|---|---|
| `oagent-mcp` | `:6011` HTTP → ws → Office.js | change the workbook |
| eval harness | `:9222` CDP → WebView2 | attach, trace, capture |

`host.docker.internal:9222` measured **000/down** at the time of writing —
Edge had not been launched. `eval/host/start-edge-cdp.ps1` starts it, and
it must run on the WINDOWS side (item 4 above: the container has no
`/mnt/c` and no interop).

**Why the distinction earns its place here:** a broken workbook edit and a
broken trace look similar from a failed leg, and they are not the same
fault. If Office.js snippets fail, look at `:6011` and the pane. If tapes
or attaches fail, look at 9222 and whether Edge is up. Reaching for CDP
when the bridge is the problem is the mistake this section exists to
prevent.

## The one rule worth carrying

**Ask which mechanism a thing arrives by before debugging it.**

A missing `/workspace` file is a mount problem. A failing model call is a
*file* problem (`config.json` not mounted). A dead L-server is a *TCP*
problem, and the address that works is `host.docker.internal`. A Windows
process that will not start is *neither* — it is ssh or CDP, and the
container has no direct path to it.

And `oagent-mcp` is a *fifth* mechanism again — in-container HTTP, owing
nothing to WSL, and NOT the CDP path that sits next to it.

Five things, five mechanisms. Treating them as one "WSL gives us stuff"
is what produces a plausible-but-wrong diagnosis.

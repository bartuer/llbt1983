# Talking to Dev Center from the container — token on Windows, REST here

**Measured 2026-09-07.** This is the working control-plane path for
plan 01 (item 1.3), and it is materially faster than round-tripping
PowerShell through `ssh host` for every call.

## The split, and why it is forced

| where                | what                          | why                                                               |
|----------------------|-------------------------------|-------------------------------------------------------------------|
| Windows (`ssh host`) | `az account get-access-token` | the CLI is installed and **authenticated** there; WSL has no `az` |
| container            | `curl` the REST API           | one process, no cmd.exe quoting, no PS startup per call           |

Each PowerShell round trip costs several seconds and three layers of
quoting (bash → ssh → cmd.exe). Fetch the token **once**, then stay in
the container.

## Get the tokens (two different audiences — this matters)

`.cmd` files must run under `cmd.exe`, and nested quoting through
ssh defeats one-liners. Write a batch file once:

```bash
# ARM token — resource discovery, Resource Graph
ssh host 'printf "@echo off\r\ncall az account get-access-token \
  --resource https://management.azure.com --query accessToken -o tsv\r\n" \
  > /mnt/c/Users/bazhou/azarm.cmd && cd /mnt/c && \
  /mnt/c/Windows/System32/cmd.exe /c "C:\\Users\\bazhou\\azarm.cmd" \
  | tr -d "\r" | grep -E "^ey"' > /tmp/armtok
chmod 600 /tmp/armtok
```

Swap `--resource` to `https://devcenter.azure.com` for the **dataplane**
token. They are NOT interchangeable: ARM manages resources, the
dataplane manages dev boxes.

## THE TRAP: the dataplane endpoint does not resolve in the container

```
curl https://<dc>.westus3.devcenter.azure.com/projects?api-version=2025-02-01
  → 000 (exit 6, DNS failure)

getent hosts <dc>.westus3.devcenter.azure.com   → nothing
curl https://management.azure.com/              → 400 (reachable)
```

So **ARM is reachable from the container and the Dev Center dataplane is
not.** Do not read `000` as an auth problem — it is DNS, and it changes
which API you can drive from where:

- **ARM / Resource Graph → from the container.** Inventory, projects,
  pools, SKUs, anything `Microsoft.DevCenter/*` as a *resource*.
- **Dataplane (`/projects/*/users/me/devboxes/*`, customization groups)
  → from the Windows host**, which resolves it.

That split is worth designing around rather than fighting: the read-only
fleet inventory (`fleet ls`, item 3.6a) is ARM work and runs fast here;
per-box actions are dataplane work and run on the host.

## What that long hostname actually is

```
https://72f988bf-86f1-41af-91ab-2d7cd011db47-devcenter-sgimoplppxaka-dc.westus3.devcenter.azure.com/
       └──────────── tenant GUID ────────────┘└──── dev center name ────┘ └region┘ └── service ──┘
```

| part | value | meaning |
|---|---|---|
| tenant GUID | `72f988bf-86f1-41af-91ab-2d7cd011db47` | the **Microsoft** tenant — same on every one of our endpoints |
| dev center | `devcenter-sgimoplppxaka-dc` | the Dev Center resource (the random middle is Azure-generated, not meaningful) |
| region | `westus3` | where the **Dev Center control plane** lives — **not** where the boxes run |
| service | `devcenter.azure.com` | the Dev Box **dataplane** |

This is the **dataplane** endpoint: the one that answers about *dev
boxes* (list, power state, customization groups). ARM
(`management.azure.com`) answers about *resources* (projects, pools,
SKUs). They are different APIs with different tokens, and only ARM
resolves from inside this container.

**`westus3` is a red herring.** Every one of our three Dev Centers is
`westus3` while the boxes themselves are in southeastasia / centralindia
/ eastasia. The control plane's region says nothing about where a box
runs.

### There are three of these, one per Dev Center

| projects | dev center host prefix |
|---|---|
| ODSP | `…-devcenter-sgimoplppxaka-dc` |
| OfficeAIPlatform, OMRPremium, OMRBasicDevBox, OfficialBranchCachedBuildsOMR, BasicDevBox | `…-devcenter-xybbybwujkpwy-dc` |
| Sydney | `…-devcenter-u5nv74ijfj6cw-dc` |

Our nine projects sit in **nine subscriptions** but only **three Dev
Centers**, which is why `fleet.py live` makes three dataplane calls, not
nine.

:hard-rule: **never assemble this hostname by hand.** A constructed
`<tenant>-devcenter-sg.<region>.devcenter.azure.com` fails
`getaddrinfo`. Read `properties.devCenterUri` off the project via ARM —
that is what `_dc_endpoint()` in `fleet.py` does.

### It is NOT the dev-tunnel endpoint

Easy to conflate, because both are Microsoft services reached over
HTTPS and both show up when wiring remote access. They are unrelated:

| | host | what it does |
|---|---|---|
| **Dev Box dataplane** | `…-dc.westus3.devcenter.azure.com` | manage boxes: list, power, customization groups |
| **Dev tunnels** | `global.rel.tunnels.api.visualstudio.com` → `tunnels-prod-rel-*.cloudapp.azure.com` | relay a TCP port off a machine |

Measured: the tunnels endpoint resolves to a *completely different*
service (`4.190.51.35`, japaneast relay cluster) — a different domain,
a different traffic-manager pool, a different auth surface.

**Nothing this plan does through `devcenter.azure.com` opens a tunnel**,
and creating a tunnel does not go through the Dev Center API at all.
`fleet.py run` uses the dataplane to execute PowerShell on a box; a dev
tunnel would be established *by* that box, outbound, to the tunnels
service.

## Resource Graph is the fast way to enumerate

One call, all subscriptions (195 on this account), no per-endpoint
guessing:

```bash
A=$(cat /tmp/armtok)
curl -s -X POST -H "Authorization: Bearer $A" -H "Content-Type: application/json" \
  -d '{"query":"resources | where type =~ \"microsoft.devcenter/projects\" | project name, location, subscriptionId, resourceGroup | order by name asc"}' \
  "https://management.azure.com/providers/Microsoft.ResourceGraph/resources?api-version=2021-03-01"
```

Measured result: **9 projects**, all in `westus3` — including all six
this fleet uses. Use `microsoft.devcenter/devcenters` or
`.../projects/pools` for the other levels.

:trap: **`az devcenter dev project list` needs the dataplane URI**, and
guessing it fails: a constructed
`<tenant>-devcenter-sg.eastasia.devcenter.azure.com` returned
`getaddrinfo failed`. Read the real endpoint from ARM
(`properties.devCenterUri`) — never assemble it by hand.

:trap: **the projects live in NINE different subscriptions.** Querying
one subscription's `Microsoft.DevCenter/devcenters` returned `200` with
an empty list, which reads exactly like "no access". Resource Graph
searches them all at once and avoids that false negative.

## Result — item 1.3 acceptance

```
inventory projects: 6
API projects      : 9
in inventory but NOT in API: NONE
API-only (other teams): BasicDevBox, EnterpriseSydney, InsightsServicesDev
```

All six fleet projects are visible to the control plane; the three extras
belong to other teams and are correctly out of scope.

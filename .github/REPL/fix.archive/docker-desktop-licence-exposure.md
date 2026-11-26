# Docker Desktop on the fleet — the licence exposure is 3 boxes, not 31

Handover report for whoever owns the Dev Box pool definitions.
Measured 2026-09-09 (plan 01, item 3.2b). Every number below is a command
and its output, not an estimate.

## Verdict

**Docker Desktop is NOT image-baked fleet-wide.** The earlier "~31 seats"
figure was extrapolated from 2 boxes that happen to share one image
definition. Widening the census to one box per image definition shows
Desktop on **3 of 8 boxes measured, from 2 of 7 image definitions**.

| box | image definition | Desktop | version | service | GUI procs |
|---|---|---|---|---|---|
| C01 | `Prod_ODSP_Image-AMD-SKU-32` | **yes** | 4.51.0 | Running | 0 |
| C02 | `Prod_ODSP_Image-AMD-SKU-32` | **yes** | 4.51.0 | Running | 0 |
| C10 | `AugLoopWorkflows-AMD-SKU-1ES` | **yes** | 4.89.0 | **Stopped** | 0 |
| helix | `AugLoopWorkflows-AMD-SKU-1ES` | **yes** | 4.73.0 | Stopped | **4** |
| CI04 | `EngtoolsPrecoggedImage` | no | — | ABSENT | 0 |
| CI07 | `BaseImage16core2Tb-INT-SKU-1ES` | no | — | ABSENT | 0 |
| CI11 | `BaseImage1Tb-INT-SKU-1ES` | no | — | ABSENT | 0 |
| C14 | `1ES_Sydney_Daily` | no | — | ABSENT | 0 |

The fleet spans **7 distinct image definitions**, not one:

```
SPO_southeastasia          Prod_ODSP_Image-AMD-SKU-32      8  C01..C08
AugLoopWorkFlowsSouthEastAsia AugLoopWorkflows-AMD-SKU-1ES 5  C09..C13
OMRBasicDevBox-...         BaseImage1Tb-INT-SKU-1ES        4  CI11..CI14
OMRPremium-...             BaseImage16core2Tb-INT-SKU-1ES  4  CI07..CI10
Engtools-Precogged-...     EngtoolsPrecoggedImage          4  CI03..CI06
1ESSydney_SouthEastAsia    1ES_Sydney_Daily                3  C14..C16
SPO_centralindia           Prod_ODSP_Image-INT-SKU-1ES     2  CI01,CI02
AugLoopWorkflowsAsia       AugLoopWorkflows-AMD-SKU-1ES    1  helix
```

**Upper bound on the exposure is 14 boxes** (the 8 ODSP + 6 AugLoop),
not 31 — and only if every box in those two definitions matches its
sampled sibling. The other 4 definitions (17 boxes) sampled clean.

## helix is a DIFFERENT case: user-installed, not image-baked

The image-baked argument rests on files predating the OS install. On
C01/C02 that holds. **On helix it is inverted:**

| box | Desktop binary created | OS installed | reading |
|---|---|---|---|
| C01 | 20260906-1002 | 20260906-1530 | 5.5 h **before** the OS -> in the image |
| C02 | 20260906-1002 | 20260906-1530 | identical to C01, to the minute -> one source |
| C10 | 20260906-0955 | 20260906-1543 | before the OS -> in the image |
| **helix** | **20260311-1356** | **20251022-0526** | **5 months AFTER the OS -> installed by a human** |

So helix must not be swept up in a pool-definition change: removing
Desktop from an image would not have removed helix's, and uninstalling
helix's is a decision about **someone's workstation** (R-IDENTITY, and
3.2b's own `:must_not:`). helix is also the only box showing **4 GUI
processes** — the one box where Desktop is actually in use by a human.

## Both controls are GREEN before any removal

Proving a control works while the thing is still installed is the right
order; a green control measured after removal proves nothing.

Control 1 — the CE path does not depend on Desktop:

```
C01       docker run --rm hello-world   -> "Hello from Docker" (1 match)
C02       docker run --rm hello-world   -> "Hello from Docker" (1 match)
helixwsl  docker run --rm hello-world   -> "Hello from Docker" (1 match)
```

Control 2 — `host.docker.internal` must not resolve to Desktop's VM net:

```
C01  docker run --rm alpine getent hosts host.docker.internal -> NOT RESOLVED  OK
C02  docker run --rm alpine getent hosts host.docker.internal -> NOT RESOLVED  OK
helix devcontainer  /etc/hosts -> 192.168.65.254  *** STILL THE DESKTOP VM ***
```

C01/C02 are clean because they genuinely run **CE**; ask for the platform
name, which is the reading that distinguishes them:

| box | `Server.Platform.Name` | context | root dir | docker0 |
|---|---|---|---|---|
| C01 | Docker Engine - Community | default | /var/lib/docker | 172.17.0.1/16 |
| C02 | Docker Engine - Community | default | /var/lib/docker | 172.17.0.1/16 |
| helix | **Docker Desktop 4.73.0** | default | /var/lib/docker | **none** |

`context` and `DockerRootDir` are **identical across all three** and so
cannot tell them apart — that is exactly how helix was misread as CE.
`Platform.Name` and the presence of `docker0` are the discriminating reads.

## What to hand over

- Docker Desktop is installed on **C01, C02 (4.51.0) and C10 (4.89.0)**
  with `com.docker.service` present and **zero GUI processes** — nobody
  is using it; every container runs on CE in WSL.
- It arrives **in two image definitions** (`Prod_ODSP_Image-AMD-SKU-32`,
  `AugLoopWorkflows-AMD-SKU-1ES`), so the fix is a **pool/image change
  for those two**, not 31 uninstalls and not a fleet-wide sweep.
- Licence binds the **install**, not the usage (>250-employee rule), so
  dormant installs are still billable. Exposure is **<= 14 seats**.
- **Exclude helix.** Its copy is user-installed and in active use.
- Do not uninstall on any box a human may be using interactively.

## The bug this item uncovered (worth more than the licence)

The first widened census used `fleet prun` and returned **five identical
rows** — all `CPC-bazho-9WYH0`, all `exe=False`, all `ok`, rc=0. Every
one was wrong. Run serially, C10 answers `CPC-bazho-2OH85 exe=True`, the
**opposite** verdict.

Cause: `v_run` wrote **fixed remote filenames** (`cg.json`, `cgc.cmd`,
`cgs.cmd`, `dt.cmd`). `prun` fans out with `asyncio` inside **one
process**, so all N boxes shared one `getpid()` and one set of files;
last writer won and every box then polled *that* box's group. This is the
same fixed-remote-batch-file race `copilot-instructions.md` records
against the old shell `fleet.sh` — **the Python rewrite inherited it**.

Fixed by tagging every remote artifact with `getpid()+box`, plus a
wrong-box assertion in the poll loop and per-tag (not glob) cleanup.
Verified: 5 requested boxes -> **5 distinct hosts**, C10 matching the
serial ground truth.

A second, independent trap sat in the *harness*:
`contextlib.redirect_stdout` is **process-global**, so gathering
coroutines that each capture stdout leaves only one row alive — 5 boxes
reported 1. `bin/dd-census.py` therefore uses **one subprocess per box**.

Both failures share a shape: **rc=0, a full-looking table, plausible
numbers, wrong answers.** A fan-out result whose rows are identical
should be treated as a suspected mis-map until a serial run agrees.

Reproduce: `./bin/dd-census.py C10,CI11,CI07,CI04,C14` — it prints
`REQ=` beside each box's own `HOST=`, so a mis-map is visible in the row
rather than having to be inferred, and it asserts distinct-host count.

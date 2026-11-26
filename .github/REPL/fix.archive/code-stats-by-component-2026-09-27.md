# Code-line stats by component, 2026-09-07..09-27 (devcenter dump removed)

Question (`/prg`): count code lines with the devcenter dump removed, split into
provision (3 stages), ssh/mesh/fleet_ssh and cli/room, by date and by component.

## Method
- Source: `git log --no-merges --numstat` for 09-07..09-27. One row per (commit, path),
  3,101 rows. Paths are normalized: `a/{ => test}/x` becomes the new path.
- Kind:
  - **code**: sh/py/ps1/js and similar.
  - **doc**: `*.org.txt`, `fix.archive/*` and `*.md`.
  - **data**: json/jsonl/tsv.
  - **blob**: `archive/*.tar.gz`.
  - **dump**: `devbox_config_*` and `fix.archive/devbox_custimzation/*`.
- **Exclusions:** dump rows are dropped (devcenter dump 4ff3c8f8 plus 2 follow-up
  redaction commits: +5,652/−234). Blob rows are dropped. The skills import
  a4a7fd74 (09-07, +22k code) is shown on its own line so it does not swamp the
  other totals.
- **Component**, by filename regex, first match wins:
  - cli/room: room*, cli-*, orch-*, fleet-top/status, plan-route, and plan
    34–42 tests.
  - ssh/mesh: ssh*, fleet_ssh skill, fleet-connect*, mesh, tunnel, selfdial.
  - audit: rules-audit, customization, scan-surface, nokeys.
  - provision: everything else under provision/box/service/harness/container,
    plus fleet.py.
- **Provision stage**, per `01.devbox.fleet.org.txt:54-80`:
  - bootstrap: box-*, provision-wsl, EntraID.
  - service: service-* and lserver/mcp.
  - harness: harness-*, container-*, arcadia, Excel.
  - cross: the shared drivers `bin/fleet.py` and `bin/provision.ps1`.
- **Doc attribution:** plan org.txt files are assigned to a component by plan
  number. Provision covers plans 1, 3, 4, 6–19, 21, 29–31 and 38; ssh/mesh
  covers 5, 20, 23–26, 32 and 33; cli/room covers 34–42.
- **Commits** = distinct shas per bucket. A commit can touch several components,
  so the commit column does not sum to the total.

## Totals by kind (dump excluded from all but its own row)
| kind | commits | + | − |
|---|---|---|---|
| code | 556 | 64,453 | 4,883 |
| doc | 1,070 | 103,103 | 14,309 |
| data | 59 | 11,457 | 1,529 |
| dump (removed) | 3 | 5,652 | 234 |
| blob (removed) | 24 | 178 | 49 |

## Code by component
| component | commits | + | − | net |
|---|---|---|---|---|
| **provision** | 350 | 22,756 | 2,955 | 19,801 |
| ├ bootstrap | 137 | 7,593 | 1,141 | 6,452 |
| ├ service | 68 | 3,680 | 274 | 3,406 |
| ├ harness | 84 | 5,818 | 358 | 5,460 |
| └ cross (fleet.py, provision.ps1) | 116 | 5,665 | 1,182 | 4,483 |
| **ssh / mesh / fleet_ssh** | 122 | 9,109 | 1,129 | 7,980 |
| **cli / room** | 103 | 7,774 | 609 | 7,165 |
| ├ cli + room proper | 86 | 5,823 | 478 | 5,345 |
| └ orch / fleet-top / plan-route | 25 | 1,951 | 131 | 1,820 |
| audit (rules/customization) | 37 | 2,082 | 79 | 2,003 |
| skills import a4a7fd74 | 1 | 22,094 | 0 | 22,094 |
| plan-tooling / other | 13 | 638 | 111 | 527 |

Not counted as code in this table:
- The ssh/mesh **data** files `bin/fleet-connection.json` and `fleet-ips.json`
  add +4,138/−1,516.
- Plan and doc text is much larger than the code: provision docs +42,100,
  ssh/mesh docs +22,849, cli/room docs +5,088.

## Code "+" lines by date × component
| day | provision | ssh/mesh | cli/room | audit | skills | tooling/other | code total | all commits |
|---|---|---|---|---|---|---|---|---|
| 09-07 | 690 | 0 | 0 | 0 | 22094 | 4 | 22788 | 38 |
| 09-08 | 976 | 0 | 0 | 0 | 0 | 0 | 976 | 34 |
| 09-09 | 1771 | 528 | 0 | 44 | 0 | 0 | 2343 | 129 |
| 09-10 | 781 | 44 | 0 | 0 | 0 | 0 | 825 | 39 |
| 09-11 | 1171 | 16 | 0 | 0 | 0 | 197 | 1384 | 82 |
| 09-12 | 1286 | 13 | 0 | 49 | 0 | 21 | 1369 | 44 |
| 09-13 | 1348 | 933 | 0 | 0 | 0 | 0 | 2281 | 88 |
| 09-14 | 1745 | 55 | 0 | 0 | 0 | 0 | 1800 | 56 |
| 09-15 | 480 | 3 | 0 | 0 | 0 | 6 | 489 | 28 |
| 09-16 | 2062 | 509 | 0 | 393 | 0 | 408 | 3372 | 92 |
| 09-17 | 1934 | 893 | 0 | 303 | 0 | 0 | 3130 | 53 |
| 09-18 | 2454 | 612 | 0 | 0 | 0 | 0 | 3066 | 83 |
| 09-19 | 874 | 1185 | 0 | 142 | 0 | 0 | 2201 | 48 |
| 09-20 | 215 | 0 | 0 | 0 | 0 | 0 | 215 | 7 |
| 09-21 | 0 | 410 | 0 | 0 | 0 | 0 | 410 | 5 |
| 09-22 | 1246 | 722 | 0 | 825 | 0 | 0 | 2793 | 72 |
| 09-23 | 817 | 432 | 0 | 14 | 0 | 0 | 1263 | 41 |
| 09-24 | 1195 | 688 | 727 | 189 | 0 | 0 | 2799 | 75 |
| 09-25 | 545 | 1437 | 1 | 104 | 0 | 0 | 2087 | 68 |
| 09-26 | 974 | 393 | 3510 | 17 | 0 | 2 | 4896 | 112 |
| 09-27 | 192 | 236 | 3536 | 2 | 0 | 0 | 3966 | 139 |

Reading it:
- **Phase 1, 09-07..09-20: provision.** This is steady work at about
  0.5–2.5k code lines/day, peaking 09-16..09-18 at +2.0–2.5k/day as the
  stage-2/3 scripts landed.
- **ssh/mesh: two bursts.** The first is 09-13..09-19, when fleet_ssh recipes
  and mesh keys landed. The second is 09-22..09-25, with islands, sea-tunnel and
  host-alias fixes. The peak is 09-25 at +1,437.
- **cli/room: effectively zero before 09-24, then about 3.5k/day.** On 09-26 and
  09-27 cli/room is 72% and 89% of the day's code (plans 39–41). It is the
  fastest-growing component: 7.8k lines in 4 days, against provision's 22.8k in
  21 days.
- **audit spike on 09-22 (+825).** It follows the devcenter dump: redaction and
  customization audit.

## Top code files
- **provision:**
  - bin/fleet.py 4,164
  - service-provision.sh 1,130
  - provision.ps1 1,050
  - container-up.sh 1,012
  - provision-wsl.sh 970
  - box-bootstrap.sh 919
  - box-ready.sh 794
- **ssh/mesh:**
  - fleet_ssh/recipes.sh 2,282
  - fleet-ssh.sh 675
  - fleet-connect.py 447
  - fleet-mesh-keys.sh 360
  - ssh-config-islands.sh 358
- **cli/room:**
  - room.py 1,119
  - room-dispatch.py 1,024
  - cli-sessions.sh 730
  - orch-collect.py 684
  - plan-route.sh 456

## Caveats
- Classification is by filename regex, not by content. For example,
  `bin/fleet.py` is shared across stages and is reported as "cross".
- numstat counts changed lines, so a rewrite counts as both + and −. Net is the
  better measure of size.
- The classifier and its rows are regenerable in `/tmp/prgstat/`; they are not
  committed.

## Evidence
- Devcenter dump is 163 `devbox_config_*` files, +2,751, one commit. [`4ff3c8f8`]
- Dump plus redaction follow-ups total +5,652/−234. [`4ff3c8f8`] [`55ee37ab`] [`e95e6172`]
- The skills import is the 09-07 outlier, +22,094 code. [`a4a7fd74`]
- The 3-stage provision definition (bootstrap / service / harness). [`.github/REPL/01.devbox.fleet.org.txt:54`]
- cli/room code goes from 0 before 09-24 to +3,510 on 09-26 and +3,536 on 09-27. [`git log --numstat 2026-09-24..09-27`]

# WSL memory cap: raise from the 50% default to 75% of host RAM

## Symptom (cj02, 2026-10-25)

Four OOM kills inside WSL in one evening, swap 8G/8G used, while the
Windows host still had 30G+ free:

| UTC   | killed            | anon-rss |
|-------|-------------------|----------|
| 18:56 | python3           | 0.55G    |
| 20:13 | python3           | 0.46G    |
| 21:11 | python (EAEval)   | 9.7G     |
| 23:51 | python (cer pool) | 0.9G     |

At 21:11 the VM held: about 40 copilot CLI sessions (`MainThread`, 11.0G), one EAEval
`.venv/bin/python` (9.7G, an uncommitted draft of the plan 04 C3 whole-bench grade_index
test), 31 python3 (0.5G). At 23:51 `bin/cer std3` died with `BrokenProcessPool`: 16
ProcessPool workers at about 1G each (`store.py` / `fan.py` default `jobs = cpu_count`).

## Cause

There is no `memory=` in `%USERPROFILE%\.wslconfig`, so WSL caps the VM at **50% of host
RAM** (64G host -> 31G VM). The Windows side was never short: the
Resource-Exhaustion-Detector logged nothing, and Excel (outside the VM) is not counted
against the cap. The Excel VCRUNTIME140 crashes at 15:03 and 00:08 are unrelated.

The 2026-10-26 08:52 cj02 outage was **not** this: the Windows System log shows event
1074 at 08:52:28 (`StartMenuExperienceHost.exe`, user restart, "Other (Unplanned)"), a
clean shutdown, and no OOM in the 8 h before it.

## Fix (user ruling 2026-10-26: "75% is okay")

`.wslconfig` `[wsl2]` gets `memory=<floor(0.75 x host GB)>GB` and `swap=16GB`.

- Live boxes: `bin/wslcfg-mem.sh` (`--dry-run` to preview). It only raises values,
  keeps every other line, writes CRLF, and is idempotent:
  exit 0 = already ok, 1 = set, 2 = failure.
- New boxes: `bin/provision.ps1` step 6b writes the same keys, and `bin/box-bootstrap.sh`
  calls `wslcfg-mem.sh` (line `WSLMEM`).
- Fleet roll: `fleet-ssh.sh -b all 'M=cd /workspace/cluster && git pull -q --ff-only && bin/wslcfg-mem.sh'`.

:trap: **Writing is not applying.** WSL re-reads `.wslconfig` only on VM restart
(`wsl --shutdown` by the owner, or a host reboot), and that drops every session on the
box. So the roll only CONFIGURES; each box picks up the new cap at its next planned
restart. Post a `room maint` first. Check with `free -g` (total about 0.75 x host).

## Also worth doing (not part of this fix)

Cap the CER pools by available memory (`jobs = min(cpu, MemAvailable / 1.5G)` or
`CER_JOBS`), and reap idle copilot sessions (`recipes.sh clean --idle`).

## Fleet roll result (2026-10-26, cj09_w3g8_orch)

`fleet-ssh.sh -b all M='... && bin/wslcfg-mem.sh'`, 31 rows:

| boxes | host | result |
|---|---|---|
| c00-c08, c17 | 128G | `WSLMEM SET memory:0->96GB swap:0->16GB` |
| c09-c16, cj00, cj01, cj03-cj11 | 64G | `WSLMEM SET memory:0->48GB swap:0->16GB` |
| cj02 | 64G | `WSLMEM ok` (48GB/16GB, set by 567de987; VM still 31G, not yet restarted) |
| helix | - | `(unreachable)`, not configured; re-run when it is back |

No FAIL.

**Applied: none. Every box records "applies at next reboot".** Before any restart,
a live-session probe was taken (live copilot `inuse` locks with the pid checked, tmux
sessions on all sockets, container locks). Every box had live sessions:
LIVE copilot 1-13 per box on 28 boxes, TMUX 4-15 on all 30. c11 and c16 had 0 live
copilot, but c11 runs 6 `c11_*` worker/monitor tmux sessions and c16 runs
`sydney_repair_orch` and `m50build`. A `wsl --shutdown` would kill those, so neither
box counts as idle. So no `room maint` was posted and no box was shut down. Verify with `free -g`
after each box's next planned reboot (expect total ~94G on 128G hosts, ~47G on 64G hosts).

## Workspace standalone installer (plan 05.standalone.install.fix) -- 2026-10-26

The workspace repo (`MSRADKI/Excel/_git/workspace`, cloned on c17; ardincubation has no
`workspace` repo -- checked Succinct + Excel via the ADO API) writes `.wslconfig` in
`bootstrap/bootstrap.ps1` (`$DevWslCfg` -> `WslCfgSet`, CLEAN mode). Ported this fix there:

- `$DevWslCfg` gains `memory = floor(hostGB * 75/100)GB` (host from `Win32_ComputerSystem.TotalPhysicalMemory`)
  and `swap = 16GB`; raise-only (a larger existing `memory=`/`swap=` is kept); `WSLMEM_PCT` / `WSLMEM_SWAP_GB` override.
- Applies on the next WSL start, same as the NAT setting; no forced shutdown.
- MEASURED c17 (128G host), `bootstrap.ps1 -DryRun`: PS parse 0 errors;
  `WSLNET=ok net; WOULD set .wslconfig [wsl2] networkingMode=nat vmIdleTimeout=-1 memory=96GB swap=16GB`, RESULT=PLAN, .wslconfig untouched.
- `test/bootstrap.test.sh` (b) asserts `memory=NNGB swap=NNGB` on the WSLNET line.
- workspace commits: `1f53a61` (port) + `5383604` (test message).

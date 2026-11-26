# Retro 100-142: cj09_w3g8_orch share (108 120 127 128 129)
No new bench was run.  Evidence comes from plan MEASURED/:verified: lines, git, and one fleet-ssh probe at
2026-10-31T21:30Z (fleet-rebootstrap, journal, remount-ro, host C: free on 31 boxes).
Tests re-run on cluster HEAD (cj09): ask-log 15/0, silo-cache 63/0, wu-restart.test.py 0 failures,
wsl-wake --dcom --dry-run rc 0.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 108 reboot predict | 4/9 (E.2/G5 flipped here) | svc-reconcile-dark + wu-forecast tests PASS (7bf610f2); fleet-rebootstrap enabled 31/31; marker == Win32 boot id on c04, cj04 (READY, no manual call); WAM 10-30 wave recovered by human RDP sign-in | kept win (detect/page/forecast/auto-rebootstrap); D.2 --dcom live, G managed restart, Z never run | bin/wsl-wake.sh, bin/wu-restart.sh (manual tools, no flag); fleet-rebootstrap.service (always on) | keep; fix: cj00, cj07, helix marker result=NOT-READY (bootstrap step fails) -> R.3; D.2/G.3-G.5/Z.3-Z.4 stay TODO for the next real forced wave (cannot be measured on demand without a reboot) | cluster |
| 120 keep prg cache | 5/6 | 120.Z c04 (askbench 44ff3a306): db built once, reused 8/8, ~1.1 MB/turn (was 520), turns 2-3 onx 128.1 s vs offp 151.2 s, 4/8 = 4/8; c07 60 GB backlog purged | kept win (disk + wall, accuracy equal) | prg-silo.sh store + PRG_CACHE (default 1, 0 = old layout); purge-sessions | keep; G7 multi-folder (Phase E 0/5, Z.4) never started -> ABORT (no bench case needs 2 folders); C.5 answer.json size belongs to 119/124 bigtable gate | cluster |
| 127 disk space | 2/4 (G1, G4 flipped here) | Phase P merged D:+Q: into C: on odsp: C: free 1053-1320G (c00-c08,c17), main 337-1478G; remount-ro = 0 on 31/31 in 7 d | kept win (P fixed the cause; cleanup only bought time) | none (A disk-sense.sh never written) | Phases A, C, D, E, F set ABORT: P removed the cause.  Watch: journald is 1.3-4G on main boxes (cj00 4G) with no cap; a one-line journald SystemMaxUse=500M in service-provision.sh is the only cheap residue (R.3 optional) | cluster |
| 128 memory killer | 2/3, closed | Z clean30: G1 NEGATIVE (calls 10.4 vs 8.6 on, pass 4/8 vs 2/8); G2 repeats 0 vs 1; Y overhead 170 -> 37 ms; D: bench leak found (leaked 20 worth ~8.5 pts, clean paired146 102.5 vs cloud 107.2) | neutral-to-negative on calls; the scope fix was a kept win (honest bench) | prg-ask.sh ask_log + earlier block: PRG_ASK_LOG (default 1), PRG_ASK_SCOPE per CLI session (OA bdb9d303cd4, SSG 61044da) | keep (repeats 0, 37 ms, scoped); candidate for 141F KEEP-KNOB, not DELETE: it is the only follow-up memory and costs 37 ms; do not count it as a win | cluster, OfficeAgent, ssg_agent, askbench-eval |
| 129 plugin infra | 1/1 closed negative | Phase A: 0/46 h105-lineage non-PASS hook-preventable (cluster c71b3b0c sec 9) | negative (before any code) | none (.github/hooks, .github/plugin never created) | keep closed; nothing to remove | cluster, askbench-eval |

Also owned and closed earlier: 140C (`--query-loop --jobs`, PRG_ASK_SQL_BATCH) is in cj02's row; my input there is
DELETE PRG_ASK_SQL_BATCH + corpus.on.sqlbatch + test/ask-sql-batch-140c.test.sh (0 turns saved, w7z3 audit), and
`--jobs` defaults to 1 (byte-identical), so it is harmless: keep or drop per 141F.

## Flags handed to 141 Phase F (cj03)
- KEEP PRG_CACHE=1 (120), PRG_ASK_LOG=1 + PRG_ASK_SCOPE (128).
- REMOVE PRG_ASK_SQL_BATCH, corpus.on.sqlbatch, ask-sql-batch-140c.test.sh (140C; measured 0 turns).

## 141F cross-part done (cj03 finding 20261031T225125Z-aa4375)
- bin2md 89fed34: removed the stale `.github/skills/prg` copy (134 files, strict subset of cluster, cluster newer);
  replaced by symlink -> /workspace/cluster/.github/skills/prg; bin2md copilot-instructions prg section rewritten
  (edit prg in cluster only).  `--jobs` knob kept.  Gate (zero bench): bench/assert-typefind.sh ALL PASS via link;
  bench/assert-join-parity.sh verdicts identical to the HEAD copy (pre-existing 105-row FAIL, not new).
  Pulled on 30/31 boxes (helix has no bin2md checkout).  Room progress 20261101T021815Z-cf5fa0.

## What worked / what cost too much / never again
- Worked: measure the cause before the fix.  129 A counted 0/46 preventable and stopped 4 phases of plugin code;
  127's 04:30Z measurement found a partition layout, not small disks, and Phase P fixed the whole fleet at once.
- Cost too much: 128's follow-up memory leaked across bench runs (scope bug), so wave-5 "beat cloud" was inflated by
  ~8.5 points until D/E reran 20 cases x2.  127 wrote 5 cleanup phases that P made moot.
- Never again: a cross-turn cache without a run scope in the key; and a plan that keeps phases that only buy time once
  the root cause is fixed -- ABORT them the same day.

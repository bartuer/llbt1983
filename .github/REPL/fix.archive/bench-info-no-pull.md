# Bench info spreads without manual git pull (root 20261010T070023Z-c5039f)

Plan 58 (.github/REPL/58.service.repair.org.txt). Integrate task 20261010T070025Z-ac6629.

## Mechanisms
- A (c02, 9ee4f03): bin/ae-pull.sh -- ff-only pull of /workspace/askbench-eval
  (upstream origin/main), flock .git/ae-pull.lock, 60s throttle via
  .git/ae-pull.stamp (AE_PULL_THROTTLE, --now). Triggers: interactive ~/.bashrc
  hook (`# >>> askbench-eval auto-fresh >>>`), askbench-eval-pull.timer (2 min),
  provision-wsl 5c, ae-sync.sh --fanout after push. Log: /tmp/ae-pull.log.
- B (c01, a757988): `cli eval --once` (fleet.py _ew_snapshot) cats each shard's
  ledger.jsonl in the same mux ssh call -> "-- ledger" block (pass/total per
  iter+run, recall, why_class); cache /tmp/ew-ledger. `eval-ls.py --live`
  overlays remote ledgers (24h). Test: .github/REPL/test/58.eval-ledger.test.sh.

## Verified 2026-10-10 ~07:15Z
- timer active 31/31 boxes; askbench-eval HEAD == ls-remote origin on all 31.
- Fresh-login E2E: cj01 reset --hard HEAD~3 (54388593) -> `ssh -tt cj01wsl exit`
  -> HEAD back at origin 1536f7b9 within 10s (done_when asks <1 min).
- Grades: verified on finished iter h4.z95.onx.r2 (c04, 9/10). Fleet idle at
  07:15Z, so no live-bench check yet: re-run `cli eval --once` during the next bench.

## Re-verified 2026-10-10 ~07:25Z (c00, integrate re-run)
- (d) closed: repair dde894 done (c00_cli_fix e97d83 + c08 4d2769d bin/ado-reenable-pull.sh),
  topic 8320a0 (C) done. `recipes.sh svc --tsv`: 4 `hub ado` rows (cluster, SSG, bin2md,
  askbench-eval) isDisabled=false ok; per-box `pull` rows all ok.
- Fresh login, second box: cj02 reset --hard HEAD~2 (19ce2ee8) -> `ssh -tt cj02wsl exit`
  -> 1536f7b9 == ls-remote within 15s (/tmp/ae-pull.log `ff 19ce2ee8..1536f7b9`); timer active.
- Grades: 58.eval-ledger.test.sh PASS; `cli eval --ls --live` lists remote ledgers with no pull.
  Still no live bench fleet-wide (no `server.py bench` on cj04/c04/c06/c17), so a real
  running-bench `cli eval --once` view is the one check left; the code path is the same.
- Pitfall: askbench-eval tracks origin/main; `rev-parse origin/master` gives "-".

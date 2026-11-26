# lserver: the fleet shares ONE Scenario-RPM quota -- gate it, share it, don't synchronise it

**MEASURED 2026-10-02 (plan 66).** From 03:30Z, 70-90% of LLM requests fleet-wide
failed with HTTP 429 `[Scenario RPM] Throttling enforced`. Roughly 30 boxes ran
GHCP CLI agent loops in the same minutes against a ceiling of about 44 RPM.

## C1: one bucket, not 31

- The upstream 429 body is `LLM API: [Scenario RPM] Throttling enforced ... scenario
  name Excel Agent ... Policy limit was exceeded`, with retryAfter=60s. Every box
  sends the same taxonomy (config.ts `SUBSTRATE_TAXONOMY_*`), so **all boxes draw
  on one shared RPM bucket**. That is why 429 onset is simultaneous fleet-wide.
- lserver had only an input-TPM limiter (`L_RATE_INPUT_TPM`), so it never counted
  requests per minute.
- On a 429, lserver returned `RATE_LIMIT_TERMINATED attempts:1 cumulativeWait:0`, with
  no retry and no backoff. The CLI then retried at once, pushing more load into a
  bucket that was already full.

:trap: a per-box limiter alone cannot fix this. Thirty boxes that each honour
their "own" 44 still send 30x44. The limit has to be **divided**.

## C2: the curve (bin/l429-fit.py)

| fleet RPM | 429 rate | ok/min median |
|-----------|----------|---------------|
| 0-30      | <=0.3%   | 4-24          |
| 40-60     | 7-9%     | 45-46         |
| 60-80     | 26-34%   | 47-60         |
| 80-100    | ~51%     | 40            |
| 200-300   | ~86%     | 30            |
| 300+      | ~94%     | 19-20         |

- Hard-cap model: `429/min = max(0, rpm - L)`. Best-SSE L = 44 at the 04:40Z fit,
  41 at the 05:54Z refit below.
- **Goodput peaks at about 50-60 ok/min and then falls.** Over-admission destroys
  throughput, because 429s still burn the per-minute policy window. Admitting
  about L is strictly better than admitting 300.

## C3: who sends the 429s

About 97% of 429s came from concurrent GHCP CLI agent sessions: resumed or
compacted sessions plus tool loops made up 61%, /org_plan 15%, and human text 16%.
Eval/grade traffic was 1.3%. The broadcast (`cli all ...`, room fan-out) is not
the request source; it is a **synchroniser**. It lines up ~30 boxes' loops in the
same minutes, and the 03:30Z onset matches the fan-out time.

## The fix (plan 66, phases A-E)

| phase | where | what |
|---|---|---|
| A | wam `L-server/src/substrate/rpm.ts` (74354ee, 42b6160) | a per-box RPM gate and token bucket. The limit is read every 30 s from `L_RATE_RPM_FILE`, defaulting to `/workspace/L-server/rpm-limit` (`RPM_FILE_LIMIT`). Requests wait for a slot (`RPM_ACQUIRED`/`RPM_WAIT`). On upstream 429 the bucket backs off for retryAfter (`RPM_BACKOFF`) instead of terminating at once. |
| B | cluster `bin/rpm-alloc.py` + `rpm-alloc.service` (hub) + `rpm-share.timer` (every box) | `budget` writes the hard-cap L from l429-fit to the hub's `rpm_budget.json`. `run` water-fills shares of L across boxes with traffic in the last 2 min (floor 2, sum <= L) and writes `rpm_share.json`. `apply` (every 30 s per box) writes that box's share to `rpm-limit`. If the hub is down the last share is kept, and the share is never 0. |
| B fix | `rpm-alloc.py all_boxes()` (52d6a5e) | `run` passed no `-b`, so fleet-top covered only the hub's island: 13 japaneast boxes on cj00, and the dry run gave cj09 all of L=44. **The quota is fleet-wide (C1), so the allocator must see every box in fleet-ips.json.** |
| C1 | `bin/room-dispatch.py` (c8a0d68) | wakes at most `ROOM_WAKE_PER_MIN` sessions per minute (default L/4.4), and the rest queue FIFO. This removes the synchroniser. |
| E | `cli llm` (62fc2de) | live fleet rpm/429/ok, per-box share, and a 15-min prediction (busy x 3 rpm/sess). Use `watch -c -n 2 cli llm`. |

### Rollout (F1), repeatable

```
npm --prefix L-server run release -- /tmp/l-server-release   # in wam
cp ... archive/lserver.tar.gz                                 # LFS; bundle-verify OK
ssh cj00wsl 'cd /workspace/cluster && python3 bin/rpm-alloc.py budget --L 44 && systemctl enable --now rpm-alloc'
bin/rpm-roll.sh -j 8 all
```

`rpm-roll.sh` handles each box in turn. It pulls cluster with box-pull.sh and checks
AT_TIP. It installs rpm-share.timer and runs one apply. It then runs
`SERVICE_PROVISION_ONLY=4 service-provision.sh` (bundle extract, keeps
`lserver.prev-<sha>`, restarts on a stamp change). Finally it grades rel == archive
sha, :11434 up, and the timer active.

Result 2026-10-02 ~05:49Z: **30/30 OK** (rel=42b6160), helix SKIP (no WSL lserver).

:trap: `recipes.sh svc` grades lserver against `RELEASE.json`, the bundle
stamp, not git HEAD. Running `git pull` in /workspace/lserver does NOT count as
rolled out. Roll via the bundle.

## Verification

- **F2:** `cli llm` agrees with T1 minute for minute. For example, 05:51Z: `cli llm`
  shows 13/0, T1 `.min` sums show 13/0 (c05 9, c10 2, cj00 2). At 05:53Z both show
  22/0, with the same per-box values.
- **F3 broadcast test:** `cli <T> continue` was sent to 21 automated worker and room
  sessions on 15 boxes at 05:55:22Z. Human-owned (owner/hitl/manual) and
  sentinel sessions were not touched.

T1, fleet per-minute, 05:55-06:25Z (31 min), L = 44:

| check (plan F3) | target | measured | |
|---|---|---|---|
| fleet RPM <= 1.2*L | <= 53 | **max 48** (05:55), mean 14.7 | PASS |
| 429 rate | <= 10% | **0 / 455 = 0.0%** | PASS |
| ok/min ~= L | ~44 | ok/min = rpm every minute; peak 48, 05:55-06:02 mean 32, then the woken loops finished | partial: demand fell under L after ~8 min |
| `cli llm` pred within +-30% | | pred at 05:56: 28 busy x 3 = **84**; real 05:56-06:10 mean **20** | **FAIL** (4x over) |

- The gate engaged on 21 boxes: `RPM_WAIT` lines since 05:00Z ranged from 6 (c08)
  to 100 (cj07), with c13 at 81 and c09 at 67. `RPM_BACKOFF` was 0
  fleet-wide because **no upstream 429 ever arrived**.
- rpm-alloc water-filled as designed. With ~20 boxes active, most sat at the floor
  share of 2. Once load drained, the two busy boxes took the rest (06:27Z: c03 21,
  cj06 19-21, c10 2, cj10 2; sum <= 44).
- **pred is wrong, and the reason is known.** `busy x 3 rpm/sess` counts sessions the
  CLI marks busy, but a woken `continue` session mostly runs one short turn and
  goes idle within minutes, and the gate caps what busy boxes can draw anyway.
  The predictor should be at least `min(busy x 3, L)` (still 44 vs 20) and should
  use per-session decay. That is follow-up work; it was not tuned here.

## Before / after (T1, fleet 15-min buckets with >= 100 requests)

| 15-min bucket (Z) | requests | 429 | rate | |
|---|---|---|---|---|
| 03:30 | 2052 | 1491 | 73% | before |
| 03:45 | 3283 | 2896 | 88% | before |
| 04:00 | 3317 | 2977 | 90% | before |
| 04:15 |  922 |  559 | 61% | before |
| 05:00 | 1159 |  551 | 48% | before |
| 05:15 | 2363 | 1898 | 80% | before |
| 05:30 | 1439 |  997 | 69% | before |
| 05:45 |  358 |   15 |  4% | rollout ~05:49; all 15 429s fell in minute 05:45 |
| 06:00 |  199 |    0 |  0% | after (F3 broadcast) |
| 06:15 |   86 |    0 |  0% | after (<100 req, not graded) |

- **G1** (every bucket with >=100 requests <= 10% 429): **met on every post-rollout
  bucket** (05:45 4%, 06:00 0%). The before buckets ran 48-90%. Every minute since
  05:46Z has had 0 429s.
- **G2** (ok/min at RPM >= 100 must not collapse): **not measurable yet, and by design.**
  The gate keeps fleet RPM <= L, so RPM >= 100 no longer occurs; the peak after rollout
  was 48. A 21-session broadcast produced 0 429s, compared with 70-90% for the
  ~30-box fan-out before the fix.

## Refit

`python3 bin/l429-fit.py /tmp/l429` at 06:25Z (3400+ fleet-minutes, 09-22..10-02):

- hard-cap **L = 41** (was 44 at 04:40Z). P429 = 10% at rpm 41.
- logistic P429 = 1/(1+exp(-0.0236 (rpm-134))): 50% at 134, 90% at 227.
- The budget stays at L = 44 for now. Only 5 post-rollout minutes saw 429 at all, so
  the refit is still driven by pre-fix data. Run `rpm-alloc.py budget` again (it
  reads l429-fit) after a busy day under the gate.

## Tests

- T1: `bin/l429-collect.sh /tmp/l429 && python3 bin/l429-fit.py /tmp/l429`.
  :trap: the plan's `fleet-ssh.sh ... 'bash -s min' < bin/l429-probe.sh` does NOT
  run: fleet-ssh takes COL=CMD pairs only ("expected COL=CMD") and renders one
  value per cell. l429-collect.sh uses the same stdin transport and writes the
  `<box>.min` + `all.tsv` layout that l429-fit reads. It needs python3-numpy.
- wam: `npx tsc --noEmit`, rpm.ts tests (15)
- `python3 bin/rpm-alloc.test.py` (23/0), `bin/room-dispatch-wakecap.test.py`,
  `bin/l429-llm.test.py`

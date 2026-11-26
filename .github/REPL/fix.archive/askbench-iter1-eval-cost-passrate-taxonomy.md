# askbench iter1: run cost, pass rate, and where `prg ask` misses

**MEASURED 2026-10-03, plan 74, iter1 (prg_sha 1d308cc, grade_sha 75a02b6).**
This covers 3148 questions over 1079 cases from microcosmo crossapp-cases-1224, split into 12 shards.
The merged ledger is on cj09: `/workspace/askbench-eval/iter1/ledger.jsonl`.

## 1. Cost: wall time, and where the 429 limit applies

The pipeline has two phases. They have opposite cost profiles.

| phase | what calls a model | wall | 429 exposure |
|---|---|---|---|
| **B3 mine** (`eval-mine.sh`): gold + questions | yes. Join-gold and question writing go through lserver | **~2h30m** (first shard 14:20Z, last questions.jsonl 16:52Z) | **yes**. One Scenario-RPM bucket (~44 RPM) is shared by the whole fleet |
| **C eval** (`eval-run.sh`): prg-ask → grade-l2 | **no**. `PRG_ASK_NO_MODEL=1` by default; all 2901 intent.json are `by:keyword` | **67m06s** span (17:59Z → 19:06Z); 192m50s summed shard time | none |

- **Mining is the expensive leg, and its cost is the 429 limit, not CPU.** The whole fleet
  shares one RPM bucket ([lserver-scenario-rpm-429.md](lserver-scenario-rpm-429.md)), so
  more boxes do not raise throughput past about 44 RPM.
- Before 14:26Z, `prg-llm.sh` exited 3 on any 429. B3 shards then lost **186 of 187**
  join-gold calls to `model_rc3`. Since `prg-llm.sh` started honouring `retry_after_s`
  (60s + jitter, 4 tries), the remaining 429 traces in the mine logs are small:
  s8 = 13, s9 = 9, s2 = 1 (the logs copied to cj09).
- Two shards were re-mined late: s2 started at 16:40Z and s11 at 16:17Z. Those two set the
  2h30m tail. The other 10 shards started between 14:20Z and 14:32Z.
- **Eval is cheap and repeatable.** One shard of about 260 questions takes **4m46s to 33m53s**
  with no model at all. The spread comes from the box and bin2md (`--corpus`, `--query`
  over 7 MB `answer.json` outputs), not from 429.
  The slowest shards were s1 on cj09 (33m53s) and s2 on cj04 (30m31s).
  The fastest were s3 on cj05 (4m46s), s7 on cj06 (5m37s) and s4 on cj08 (6m11s).
- What this means for cost: a fix → re-eval loop costs about **1 hour of fleet wall
  and zero model calls**. Re-mining is what costs RPM, so freeze the 3148-question set
  across iterations.

## 2. Pass rate: 17.4% overall, .115 to .244 per shard

| shard | box | QS | PASS | PASS% | wall |
|---|---|---|---|---|---|
| 1 | cj09 | 260 | 33 | 12.7 | 33m53s |
| 2 | cj04 | 260 | 34 | 13.1 | 30m31s |
| 3 | cj05 | 254 | 55 | 21.7 | 4m46s |
| 4 | cj08 | 279 | 68 | **24.4** | 6m11s |
| 5 | c10 | 270 | 44 | 16.3 | 21m10s |
| 6 | cj10 | 251 | 29 | 11.6 | 12m39s |
| 7 | cj06 | 260 | 52 | 20.0 | 5m37s |
| 8 | cj01 | 261 | 52 | 19.9 | 20m21s |
| 9 | cj07 | 266 | 51 | 19.2 | 10m15s |
| 10 | cj00 | 255 | 56 | 22.0 | 11m27s |
| 11 | c10 | 261 | 30 | **11.5** | 21m25s |
| 12 | c13 | 271 | 44 | 16.2 | 14m35s |
| **TOTAL** | 12 | **3148** | **548** | **17.4** | 67m06s span |

FAIL = 2574 and ERROR = 26. ERROR rows come from EVAL_TIMEOUT or an empty grade; they are all
triaged as grader-suspect/wrong-score.

**Why .11 to .24 is a good starting point:**
- The eval used keyword intent only, with no model. Every PASS is earned by
  deterministic tools: `bin2md --corpus`, table pick, join partner, and SQL.
- The questions are hard by construction. 64% need more than one table: join +
  norm-join + multi-file + xtype = 1835 of 3148.
- 2x between shards with the same code shows how much the cases vary. Expect a ±5pt
  sampling band per shard of about 260 questions. Judge fixes on the pooled 3148, not one shard.

## 3. The taxonomy: where `prg ask` misses (triage, `triage.sh` + `prg-ask-why.sh`)

All 2600 non-PASS rows carry a `why.json`. There are no untriaged rows left.

| why | n | % of 3148 | sub-class | meaning |
|---|---|---|---|---|
| **pass** | 548 | 17.4 | | |
| **join-miss** | 1346 | 42.8 | 1090 no partner / wrong partner; 256 single-source | gold needs ≥2 tables. prg-ask answered from one table, or joined the wrong partner (grade rule `single-source: per-file recall 0`) |
| **pick-miss** | 1103 | 35.0 | **959 over-pick**; 144 wrong pick | the right table was picked plus many decoys. Example: t10707v1/c1 recall=1 but 990 unrelated cells from 20 sibling month sheets |
| **filter-miss** | 98 | 3.1 | | right tables, wrong WHERE/aggregate |
| **grader-suspect** | 53 | 1.7 | 26 wrong-score, 16 wrong-verdict, 11 wrong-gold | look at the grader, not prg |

### why × question class

| class | n | pass | join-miss | pick-miss | filter-miss | grader-suspect |
|---|---|---|---|---|---|---|
| negative | 739 | 124 | 319 | 266 | 19 | 11 |
| multi-file | 700 | 69 | **393** | 230 | 0 | 8 |
| agg | 574 | 131 | 195 | 206 | 28 | 14 |
| join | 494 | 93 | 170 | 189 | 31 | 11 |
| norm-join | 449 | 97 | 170 | 160 | 15 | 7 |
| xtype | 192 | 34 | 99 | 52 | 5 | 2 |

### Where to point the fixes, in order of payoff

1. **pick-miss/over-pick (959, 30% of all questions).** Recall is often already 1; the grader
   fails it on `unrelated:` cells. Capping the pick at the top-k tables per gold-file family
   (month/sibling sheets of one workbook) turns these into PASS with no new recall.
   It is the cheapest large win.
2. **join-miss on multi-file (393).** The partner finder (shared ID-like key) does not
   fire for multi-file golds, where the key is a doc↔table mention rather than an FK.
   Use `join.prg.jsonl` sub-floor pairs plus `.prg.md` term hits.
3. **join-miss/single-source (256).** The partner exists but was not selected. Widen
   the ON clause (norm/prefix/alias) as in the SKILL "exact-key joins under-match" note.
4. **negative (739, 16.8% pass).** For a negative question the right answer is "not in these
   files". Most fail by answering anyway (join-miss/pick-miss). An abstain rule is needed.
5. grader-suspect (53) goes to the grader owner. Do not tune prg against these rows.

## How to reproduce

```bash
# on cj09 (holds all 12 shard ledgers + merged triage ledger)
cd /workspace/askbench-eval/iter1
jq -r '[.why,.class]|@tsv' ledger.jsonl | sort | uniq -c        # taxonomy x class
find shard.* -name why.json | xargs cat | jq -r '[.class,.sub//"-"]|@tsv' | sort | uniq -c
find shard.* -path '*ask/intent.json' | xargs jq -r .by | sort | uniq -c   # all keyword
.github/skills/askbench/eval-progress.sh            # C eval table (wall, PASS%)
```

## Evidence
- 3148 q / 548 PASS / 2574 FAIL / 26 ERROR, span 67m06s, shard-time 192m50s. [`eval-progress.sh @6225f70, 2026-10-04T01:39Z`]
- per-shard PASS% ranges from 11.5 (s11) to 24.4 (s4). [`cj09:iter1/shard.N/ledger.jsonl`]
- why counts: join-miss 1346, pick-miss 1103, pass 548, filter-miss 98, grader-suspect 53. [`cj09:iter1/ledger.jsonl .why`]
- sub-classes: over-pick 959, single-source 256, wrong-score 26, wrong-verdict 16, wrong-gold 11. [`cj09:iter1/shard.*/**/why.json .sub`]
- eval used no model: 2901/2901 intent.json (the other 247 questions ended before an intent was written) `by:"keyword"`; default `PRG_ASK_NO_MODEL=1`. [`.github/skills/askbench/eval-run.sh:35`]
- mining window: shard cases.txt 14:20Z to 14:32Z (s2 16:40Z, s11 16:17Z re-mine), last questions.jsonl 16:52Z. [`cj09:e1224/shard.N/`]
- before the 429 retry fix, B3 lost 186/187 join-gold calls to model_rc3. [`b65f094`]
- shared RPM bucket ~44, goodput peaks at 50-60 ok/min. [`fix.archive/lserver-scenario-rpm-429.md`]
- over-pick example: t10707v1/c1 recall=1, 990 unrelated cells, 20 picked tables. [`cj09:iter1/shard.6/t10707v1/c1/run.20261003T183615Z/why.json`]

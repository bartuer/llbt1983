# Kill list: stability x class headroom table (plan 75, 2026-10-06)

Built for: going from 205.5 to 225 PASS on gold250 (+19.5 rows) in a way that also holds on held-out rows.
The question it answers: **which rows should root-cause effort go to first?**

> user 2026-10-06: "our stratedy to achieve above 90% pass on iter5 is we focus on the middle case (not always
> pass or fail) on most gain possibility categories ... we use such 2 orthogonal dimension to reduce the problem
> space and provide our debug root cause effort most gain target."
> user 2026-10-06: "rank the table also include holdset stat, and first sort on flaky headroom, then never
> headeroom (maybe we can fix never)"

## The method

Split the rows two ways:

1. **Stability** (from repeat runs at any sha): each row (case, q) has p = PASS rate over N runs.
   It falls in one of three parts:
   - **always** (p = 1): the regression guard;
   - **flaky** (0 < p < 1): variance; the agent can already do it;
   - **never** (p = 0): a missing capability.
2. **Class** (the query class from the set, e.g. agg / multi-file / xtype / negative / norm-join / join).
   Each class has its own failure roots, so one lever tends to fix one class.

Per cell, **headroom = sum(1 - p)**: the rows the cell gains if every row in it PASSes every run.
Rank the classes by summed flaky headroom, then by never headroom, across gold + hold. That ranking is the kill list.
Effort goes down the list in this order: the flaky cells of the top classes, then their never cells.
Always-PASS cells cost nothing; they are the guard.

Why it beats "look at the last run's FAILs":
- One run's FAIL list mixes flaky rows (noise, ±14 rows/run) with real gaps. The table separates them.
- Headroom is an upper bound per cell. A class whose headroom is smaller than the target can be dropped up front.
  Example: xtype has 1.2 rows of headroom, so it was dropped before any debugging. This is the YAGNI cut.
- Adding hold stats shows whether a class's gap is gold-specific (then tune it on gold + hold) or shared
  (then gold-only tuning transfers).

## Build it (0 model calls)

```
cd /workspace/askbench-eval
python3 sets/stab_rank.py 'sets/gold250.jsonl:gold.*' 'sets/hold250.jsonl:hold.*'
```

A run counts only if it covers at least 240 rows of the set. Rows are keyed by (case, q), never by case alone.

## The 2026-10-06 table (gold 25 runs, hold 3 runs)

| rank | qclass     | gold A/F/N | gold hF | gold hN | hold A/F/N | hold hF | hold hN | sum hF | sum hN |
|------|------------|------------|---------|---------|------------|---------|---------|--------|--------|
| 1    | negative   | 20/31/8    | 10.0    | 8.0     | 37/7/13    | 3.3     | 13.0    | 13.3   | 21.0   |
| 2    | multi-file | 24/29/2    | 8.6     | 2.0     | 36/3/16    | 1.0     | 16.0    | 9.6    | 18.0   |
| 3    | agg        | 23/19/5    | 7.7     | 5.0     | 28/3/16    | 1.0     | 16.0    | 8.7    | 21.0   |
| 4    | norm-join  | 24/10/2    | 2.8     | 2.0     | 31/7/1     | 2.3     | 1.0     | 5.1    | 3.0    |
| 5    | join       | 30/9/0     | 1.5     | 0.0     | 31/2/5     | 1.0     | 5.0     | 2.5    | 5.0    |
| 6    | xtype      | 10/4/0     | 1.2     | 0.0     | 9/2/3      | 1.0     | 3.0     | 2.2    | 3.0    |

Total headroom: flaky 41.4, never 71.0. Target: +19.5.

Reading the table:
- The top 3 classes (negative, multi-file, agg) hold 31.6 flaky + 60 never. That is enough for +19.5 at a
  fix rate of about 30%. Agg + multi-file alone cap at about 16 flaky rows, so negative must be in the set.
- **Never is not dead.** Hold has only 3 runs, so its never column is inflated: a row with p = 0.3 fails 3/3 runs
  with probability 0.34. The tax2 roots of the hold never rows match the gold flaky rows (family-absent).
  One lever therefore hits both kinds.
- **Small-N caveat:** classify a row as never only when N >= 5. Below that, treat hold never as low-p flaky.

## Apply it, per class in rank order

1. **List** the rows of the cell: class = C, part in {flaky, never}, from both gold and hold.
2. **Root-cause** each row with no model calls: `tax2.sh ITER --boxes "c08 c09 c11" --out FILE` gives class/sub/gap.
   Read the agent trace only for the top gap.
   The run dir is the ledger `.run` with the `@box` suffix stripped.
3. **Rank** gaps by row count. One gap becomes one lever, applied at the shared choke point:
   the builder or SKILL.md, not a per-case patch.
4. **Gate** each lever:
   - inner run on the cell rows (one run, -P 16);
   - then one gold250 run + one hold250 run vs the base means;
   - keep the lever iff net > +3 and no class drops by 3 or more.
   Read the result per partition: a new FAIL in an always cell means revert.
5. **Re-run `stab_rank.py`** after each kept lever. Cells shrink, the ranking re-sorts, and the next target is the new rank 1.
6. **Prove it on unseen rows** (once hold rows were tuned on): `hold250b.*` mean gain >= 0.5 x the combined gain.

## Class semantics that matter for the roots

- **negative**: the query names a key that does NOT exist, often a planted id such as 300-99, IU-0999, or
  PPR 25-9999. The correct answer is "none". The grader still requires per-file recall on BOTH gold files,
  i.e. the agent must prove the absence on each side of the join.
  - Failure roots (b9f r1, 33 rows): family-absent 21 (one side searched, "not found", partner never opened),
    all-gold-picked 8 (over-pick), sibling-picked 4.
  - Lever: before concluding absence, add the partner file the query names and search it too.
- **multi-file / agg**: family-absent dominates. The agent picks many sheets of one working workbook, or monthly
  siblings, and misses the second file family.
  - Levers: keyed partner add, plus a cap on sibling over-pick.
  - Raw csv over a `*_paste` tab covers only 3 of 59 rows. That was measured, and the lever was deprioritized.

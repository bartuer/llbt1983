# family-absent: is it a search-term expansion problem? (plan 78 Phase R)

Plan: .github/REPL/78.prg.ask.family-absent.research.org.txt (Phase R, A -> B -> C).  0 model calls; no prg code touched.

## Verdict

**H0 ("the rg terms do not hit the missing gold file") is refuted by measurement.**  On 71/73 family-absent (case,q) rows,
the run's OWN rg already hit the missing gold file, and the pick then dropped it (M2).  The check replays raw.rg against
the rebuilt silo; all 118/118 runs reproduce the live token_stream file set exactly.  The other 2 rows are M3: the
missing file is reachable only through a join.prg.jsonl candidate edge from a picked table.  None of the term expansions
E1..E5 adds a missing file on an M2 row, because there is nothing left to add.  The lever is **on the pick/rank side**,
not the search side.

## Data (A1)

- `sets/fa.rows.jsonl` (askbench-eval) holds the 118 family-absent row-runs from tax2.{gold.b9f.r1, gold.master.r0,
  gold.sibling.r4, hold.b9f.r1}, deduplicated to 73 distinct (case,q).  Each row has terms (union of intent.slots.term),
  rg_cmds (raw.rg), picked/gold tables, missing_files, p_pass (stab_rank rule) and per-run evidence.  Run dirs were
  copied from the boxes named in the ledger `.run @box` (c08/c09/c11/cj08).  Silos were rebuilt locally with
  `prg-silo.sh corpus` (69 cases).
- Builder: `.github/skills/askbench/fa-rows.py --out sets/fa.rows.jsonl --ev <run-dir copy root>`.

## M table (B1-B3) -- `python3 .github/skills/askbench/fa-mech.py sets/fa.rows.jsonl`

```
| M  | mechanism            |        agg |       join | multi-file |   negative |  norm-join |      xtype | total |   %  | never | flaky |
|----|----------------------|------------|------------|------------|------------|------------|------------|-------|------|-------|-------|
| M2 | hit but not picked   |         19 |          3 |         16 |         27 |          4 |          2 |    71 |   97 |    39 |    32 |
| M3 | key-only link        |          1 |          0 |          0 |          0 |          1 |          0 |     2 |    3 |     1 |     1 |
| M4 | negative absent-key  |          0 |          0 |          0 |          0 |          0 |          0 |     0 |    0 |     0 |     0 |
| M5 | sibling confusion    |          0 |          0 |          0 |          0 |          0 |          0 |     0 |    0 |     0 |     0 |
| M6 | grader/gold suspect  |          0 |          0 |          0 |          0 |          0 |          0 |     0 |    0 |     0 |     0 |
| -- | total                |         20 |          3 |         16 |         27 |          5 |          2 |    73 |  100 |    40 |    33 |
M1 (term miss, = rows not M2) = 2; un-exclusive flags among them: M3=2, M4=0, M5=0
M2 strength (per run, best-ranked missing file by rg hit lines): runs hit 113/118; rank median 4 of median 9 files hit; rank 1: 14, rank<=3: 48, rank>3: 65
replay check: 118/118 runs replay exactly the live answer.json token_stream file set; rows 73, row-runs 118, every row one M: True, sum = 73
```

Precedence is M2 -> M3 -> M4 -> M5 -> M6 (spec order).  The flags are not exclusive.  From `fa-mech.py --rows`, the M2
rows also carry other flags:
- M3 (a candidate join edge from a picked table to the missing file) on 69/71.
- M5 (a name-stem sibling was hit or picked) on 28/71.
- M4 (the planted key is absent from the silo) on 16 of the 27 negative rows.

"M2 strength": the missing file is hit on 113/118 runs.  It still ranks only median 4th of median 9 files by rg hit
lines, and is rank 1 on just 14 runs.  So the file is in the token stream but is rarely the dominant one.

Worked M rows (`fa-mech.py --rows`):
1. **t1000cv c1** (negative, flaky, p_pass 0.24): "Is cost center 300-99 on Doug's board page lined up with anything on
   my dept detail?"  Missing: `FY25 Board Approved Positions_from Finance_11-19-24.xlsx`.  The run's own rg hits it (M2).
   A join edge from a picked table also reaches it (M3 flag), and the planted key `300-99` has 0 silo hits (M4 flag).
   Picked instead: `FY25 Headcount Forecast_v3.xlsx` + `FY25Q4 Board_HC page_DW_v3 (1).pptx`.
2. **t997cv c1** (multi-file, flaky, p_pass 0.48).  Missing: `Incident Log 2025 - MASTER.xlsx`.  The run's own rg hits it
   (M2).  Its sibling `Incident Log 2024 - MASTER.xlsx` was picked instead (M5 flag); the query says "2024 incident", but
   the gold joins both years.
3. **t8585v2 c3** (norm-join, never).  Missing: `OUTBOUND LOADPLAN 10-14.csv`.  None of the 20 terms (MHE, freezer,
   machines, status ...) hits it.  Only a join.prg.jsonl candidate edge from the picked `2ND SHIFT ASSIGNMENT BOARD.xlsx`
   reaches it -> **M3**.  The other M3 row, t13109v2 c2 (missing `kestrel emp report.csv`), has the same shape.

## E table (C1-C2) -- `python3 .github/skills/askbench/fa-expand.py sets/fa.rows.jsonl`

```
rows 73 (spec scope M1/M3/M4 = fa-mech M != M2: 2; negative 27); baseline T: surfaced 71/73, top3 29/73, scope surfaced 0/2
| E  | expansion              | applies | surf all | +new | alone | top3 all | d top3 | noise tbl | pin cost | scope surf | score all | score scope |
|----|------------------------|---------|----------|------|-------|----------|--------|-----------|----------|------------|-----------|-------------|
| E1 | file/sheet-name arm    |      59 |       71 |    0 |    24 |       33 |     +4 |         2 |      352 |    0/2     |      +3.6 |        +0.0 |
| E2 | tokenize/stem/abbrev   |      71 |       71 |    0 |    58 |       28 |     -1 |        35 |        0 |    0/2     |      -8.0 |        +0.0 |
| E3 | query -> col headers   |      72 |       71 |    0 |    61 |       29 |     +0 |        34 |        0 |    0/2     |      -6.8 |        +0.0 |
| E4 | key-partner link arm   |      27 |       73 |    2 |     2 |       24 |     -5 |        74 |       74 |    2/2     |     -19.8 |        +1.4 |
| E4h| E4 & rg-hit, of picked |      73 |       71 |    0 |    69 |       51 |    +22 |         0 |      974 |    0/2     |     +22.0 |        +0.0 |
| E5 | neg: key -> key header |       7 |       71 |    0 |     6 |       29 |     +0 |         0 |        0 |    0/2     |      +0.0 |        +0.0 |
score all = (top3 all - baseline top3) - 0.2 x noise tbl (all rows);  score scope = (scope surf - baseline scope surf) - 0.2 x noise tbl on scope rows
pin cost = tables of non-gold files an arm pins into the pick (E1/E4/E4h), not in the score
rank (score all): E4h +22.0 > E1 +3.6 > E5 +0.0 > E3 -6.8 > E2 -8.0 > E4 -19.8
```

Columns:
- *surf all*: the expanded hit set contains a missing file (the spec's "would have surfaced").
- *+new*: rows surfaced that the baseline terms did not surface.
- *alone*: the expansion's added terms/arm hit the missing file on their own.
- *top3*: the missing file ranks <= 3 among the hit files, a proxy for "a pick would keep it".  Order: pinned arm files
  first, then distinct terms hit, then hit lines.
- *noise tbl*: tables of NEW non-gold files the expansion hits.
- *pin cost*: tables of non-gold files an arm pins into the pick (printed, not scored).
- *spec scope*: the M1/M3/M4 rows (here, the 2 M3 rows).

Full definitions are in the fa-expand.py docstring.

Reading:
- Spec scope (2 rows): only **E4 key-partner link** surfaces them (2/2, +1.4 after noise).  E1/E2/E3/E5 each get 0/2.
- All rows:
  - E2 and E3 add only noise (35 and 34 extra tables; top3 -1 and +0).  Term expansion buys nothing because the file is
    already hit.
  - E5 applies on 7 negative rows and changes nothing.
  - **E1, the file/sheet-name arm**, is the only expansion that improves the missing file's rank (top3 29 -> 33, for 2
    noise tables).
  - E4 as an unconditional arm adds 74 noise tables and pushes 5 rows out of top3 (score -19.8).
  - **E4h** (pin the join partners of PICKED files that are also rg-hit; 0 new rg) has the best score: top3 29 -> 51
    (+22), 0 noise.  Caveat, from `--rows`: it pins a median of 5 files per row (max 16), at a pin cost of 974 non-gold
    tables.  Because pinned files sort first, its top3 is an upper bound; a pick would still have to choose among the
    pinned partners.

Worked E rows (`fa-expand.py --rows`):
1. **t997cv c1**: baseline top3=0.  The E1 name arm pins `Incident Log 2024 - MASTER.xlsx` and
   `Incident Log 2025 - MASTER.xlsx` (query tokens "incident" + "log" hit both titles) -> top3=1, noise 0.
2. **t8585v2 c3**: surf=0 for the baseline and for E1/E2/E3/E5.  E4 adds `OUTBOUND LOADPLAN 10-14.csv`,
   `labor by emp.xlsx` and `outbound loadplan.csv` -> surf=1, top3=1, noise 3 tables.
3. **t1000cv c1**: already surf=1/top3=1 at baseline.  E4 adds 4 non-gold files (noise 5 tables) and pushes the missing
   file out of top3.  This is the E4 cost seen in one row.

## Recipe for plan 75 K6 (ranked)

1. **Make the pick keep the rg-hit join partner of what it already picked (M2, 71/73 rows; E4h top3 +22).**  On 69/71
   M2 rows, a join.prg.jsonl candidate edge links a picked table to the missing file, and the file is already in the
   token stream.  Lever: after the 4m plan / keyword pick in prg-ask, add the rg-hit candidate-edge partners of the
   picked files.  Rank them by rg hits to cap the pin cost (median 5 partner files per row, 974 non-gold tables in all).
2. **Use the E1 name arm as a tie-break/pin (top3 +4 rows, 2 noise tables, pin cost 352).**  Pin rg-hit files whose
   name is hit by >= 2 query tokens; this covers the sibling case (M5 flag on 28/71 M2 rows, e.g. the 2024 vs 2025 logs).
3. **Use E4 (unconditional link arm) only for M3 (the 2/73 rows no term hits):** it is the only expansion that
   surfaces them (2/2).  Unconditional, it costs 74 noise tables and -5 top3 rows, so fire it only when the pick has a
   single family and nothing rg-hit links to it.
4. **Skip E2/E3/E5 as search expansions:** they gain 0 rows; E2/E3 add 34-35 noise tables.

Gate each lever per plan 75 (net gold+hold > +3, no class -3).  These numbers are oracle bounds, not E2E results.

## Re-derive

```
cd /workspace/askbench-eval   # or set ASKBENCH_EVAL; relative row paths resolve under it
python3 /workspace/cluster/.github/skills/askbench/fa-mech.py sets/fa.rows.jsonl      # M table (~11 s)
python3 /workspace/cluster/.github/skills/askbench/fa-expand.py sets/fa.rows.jsonl    # E table (~30 s)
#   --rows on either prints the per-row TSV used for the worked rows above
```
Path note: the plan's `fix.archive/` is this repo's `.github/REPL/fix.archive/`, where the prior root-cause docs live.

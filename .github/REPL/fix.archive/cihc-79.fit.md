# cihc-79 fit -- CIH 10 cases x 6 ctxcore capabilities (plan 79 Phase A, 0 model calls)

MEASURED 2026-10-06 on c13 (wsl), cluster@9069164 + this commit.
Recipe (reproducible, ~8 s for all 10):

```bash
.github/skills/askbench/cihc/fit.sh > /tmp/cihc-fit.jsonl          # A.1: corpus + links + NO_MODEL ask per case
jq -c -f .github/skills/askbench/cihc/fit-score.jq /tmp/cihc-fit.jsonl   # A.2: 0/1/2 per capability
```

Per case = its own `inputs.nativeContext` (copied, not symlinked -- see traps), question =
`turns[0].query`, `PRG_ASK_NO_MODEL=1 prg-ask.sh`.  Capabilities: 1 precise parse,
2 multi-type, 3 cross-file schema, 4 semantic col type, 5 SQLite, 6 folder->sql->cell-addr json.
Score 0/1/2 each (rules in `fit-score.jq`, mechanical over measured fields x the gold's check
types); fit = sum (max 12); tier high >= 8, mid >= 6, else low.

## matrix

| case | files | kinds | tables | rows | cols(num) | xjoin(n>=3) | links | cells(addr) | sql | corpus s | ask s | gold src refs | c1 | c2 | c3 | c4 | c5 | c6 | fit | tier |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| CIH-01 | 1 | xlsx | 5 | 19 | 19(4) | 0(0) | 0 | 36(25) | 3 | 0.15 | 0.47 | 6 | 1 | 0 | 0 | 0 | 1 | 2 | 4 | low |
| CIH-02 | 3 | xlsx | 7 | 32 | 22(0) | 9(3) | 0 | 272(150) | 9 | 0.19 | 1.06 | 12 | 1 | 0 | 2 | 0 | 2 | 2 | 7 | mid |
| CIH-03 | 5 | csv+xlsx | 10 | 23 | 34(3) | 1(0) | 0 | 25(20) | 3 | 0.21 | 0.55 | 0 | 2 | 2 | 1 | 0 | 1 | 1 | 7 | mid |
| CIH-04 | 3 | docx+xlsx | 3 | 8 | 16(2) | 0(0) | 0 | 59(51) | 3 | 0.13 | 0.47 | 50 | 2 | 2 | 1 | 1 | 2 | 2 | 10 | high |
| CIH-05 | 1 | xlsx | 6 | 15 | 12(0) | 0(0) | 0 | 20(14) | 4 | 0.15 | 0.53 | 0 | 1 | 0 | 0 | 0 | 2 | 1 | 4 | low |
| CIH-06 | 1 | xlsx | 7 | 8 | 23(0) | 0(0) | 0 | 9(6) | 3 | 0.19 | 0.47 | 3 | 1 | 0 | 0 | 0 | 1 | 2 | 4 | low |
| CIH-07 | 5 | docx+xlsx | 5 | 12 | 19(0) | 0(0) | 0 | 29(23) | 4 | 0.16 | 0.54 | 0 | 2 | 2 | 1 | 0 | 2 | 1 | 8 | high |
| CIH-08 | 1 | xlsx | 6 | 19 | 16(8) | 0(0) | 0 | 43(36) | 3 | 0.12 | 0.44 | 9 | 1 | 0 | 0 | 0 | 1 | 2 | 4 | low |
| CIH-09 | 1 | xlsx | 4 | 5 | 20(2) | 0(0) | 0 | 16(13) | 2 | 0.13 | 0.41 | 2 | 1 | 0 | 0 | 1 | 1 | 2 | 5 | low |
| CIH-10 | 1 | xlsx | 4 | 12 | 8(4) | 0(0) | 0 | 3(2) | 1 | 0.12 | 0.46 | 0 | 1 | 0 | 0 | 0 | 1 | 1 | 3 | low |

## reading

- high: **CIH-04** (10: docx rules x xlsx rows, 51/59 cells addressed, gold demands `Claims!A2:G2`
  source rows), **CIH-07** (8: 2 docx + FORM-shaped invoice + HS reference -> one Inbound row).
- mid: **CIH-02** (7: the only case with a real cross-file value join, 3 column pairs n_shared=9;
  gold wants Source A/B row refs), **CIH-03** (7: 4 xlsx + access csv, but rows <= 4, no strong join).
- low: CIH-01 05 06 08 09 10 (single workbook; gold is formulas/formatting/charts/state --
  ctxcore adds a parse and addresses but nothing a workbook-native agent lacks).
- Agrees with the plan's prior (high 04 07 02 03; low 01 05 06 08 09 10); 02/03 measure as mid,
  not high, on native inputs.  Hero seeds for S1: CIH-04, CIH-07.  CIH is too small to show
  scale: max table 12 rows, 0 `__dt`/`__num` derived columns in any case (c4 never reaches 2),
  ask <= 0.95 s, corpus <= 0.16 s.

## traps (measured here)

- `prg-silo.sh corpus` walks `find -type f`: a folder of SYMLINKS to the inputs builds nothing and
  exits 5 "bin2md --corpus failed".  fit.sh copies inputs.
- `prg-links.sh` prints **0 links on every native subset**.  The plan's "6 cross-file joins" were
  measured over ALL 25 inputs pooled, and every one pairs a native file with its `Portable-*`
  twin (comparableCore).  On CIH-02 the 3 strong pairs (Tag ID / Spanish / English, n=9) are
  same sheet+header across Source-A/B and links.jq drops them as near-copies -- which is the
  very comparison the case asks for.  `xjoin(n>=3)` in the table counts them from
  join.prg.jsonl directly.
- CIH-07 Commercial_Invoice is a label/value FORM (`-- FORM` in schema.prg.sql, 0 columns);
  docx packing list/BoL are prose lines (`HS code 850440 - quantity 24`), not tables.
- CIH dataset lived only on c00; rsync'ed to c13 `/workspace/datasets/` (4.2 MB).  c09/cj05 lack it
  too -- S1/Z boxes need the same rsync.

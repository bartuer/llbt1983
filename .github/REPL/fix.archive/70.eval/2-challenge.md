# 2. Challenge — the corpus needs cross-file work; our answers barely use it

**The corpus requires cross-file reasoning.** From `requirement.md ## Files`
roles over all 1224 cases:

| measure | cases |
|---|---|
| >= 2 non-unrelated files (starting material + reference) | 1180 (96%) |
| >= 2 distinct file *types* among those | 1113 (91%) |
| starting material is NOT an xlsx | 934 (76%) |
| file roles total | starting 1910, reference 4292, target 895, **unrelated 5208** |

A typical ask (20699_v2): FP&A's **PDF** deck vs my **xlsx** ops workbook vs
two **csv** exports. "Where do their numbers and mine disagree, is each one an
error or a definition difference, show the math."

## Three capabilities that cannot be skipped

1. **Cross-file:** the answer is a *difference between* two sources, never a
   cell in one file.
2. **Semantic join:** the row keys don't match literally. "Boise" on a slide
   vs `Boise` in a sheet column vs a GL account range in a csv. "Distribution
   Cost" on p.15 = fuel + outside carrier + vehicle maint + ~$27K driver OT
   (stated only in a footnote). A join has to map labels to definitions, not just
   compare strings.
3. **Type inference:** `$387,915` (pdf text) vs `387915` (xlsx number) vs
   `"387,915.00"` (csv string); periods (`Nov FY25` vs `11/30/2024`), %, units ($K).
   Without type and unit normalization, every comparison is either missed or a
   false hit.

## What prg-ask returns today (4 of the 10 measured)

| case | answer cells by source | token_stream |
|---|---|---|
| 8825 | xlsx 493 | md 37 |
| 8830_v2 | xlsx 84 | md 10 |
| 15377 | xlsx 69 | — |
| 20699_v2 | **pdf 15**, xlsx 40 | md 5 |

csv, pptx and docx gave 0 cells in all four, although those files exist. The "md" entries are
our own `.xlsx.prg.md` renderings, not sources. There is no join step across files
and no unit/type normalization in the answer JSON.

## Fix

Report per-source cell counts in the bench TSV. Add a gate: for each case,
cells from the starting material > 0 AND cells from >= 1 reference > 0. Track
"joined pairs" (same key, two sources, typed values compared) as a first-class
answer field.

# 1. Distribution — we never knew what the bench covered

**Problem.** The ctxcore bench (OA `agents/excel-agent/scripts/ctxcore-bench.sh`)
takes the first 10 `ls | sort` cases that have an xlsx. That is 10/1224 (0.8%),
all from one SOC major (11 = management), 3 occupations of 316. Nobody
measured what that sample covers, so "10/10 PASS" says nothing about the corpus.

## The corpus has 8 taxonomy dimensions (measured over all 1224, 2026-10-03)

| dim (meta.json / case_matrix.tsv) | values (count) |
|---|---|
| `wave` | seeded-960 960, grid-264 264 (grid = forced surface x action grid, full tool log) |
| `action` | edit 416, create 399, read 398, blank 11 |
| `caller_surface` | BizChat 482, Excel(other wb) 422, PowerPoint 180, Word 140 |
| `starting_material_form` | workbook 284, text_note 284, pdf 165, other 109, deck 99, document 86, email 85, csv 76 |
| `material_weight` | light 476, heavy 318, none 157, null 273 |
| `target_ext` | xlsx 657, none 455, docx 61, pptx 34, pdf/txt/csv/py 15 |
| `hard_band` (heuristic) | medium 583, hard 362, easy 218, very-hard 61 |
| `soc_major` | 21 majors; top 11:210 13:208 43:152 15:140 17:117 19:114 |

`direction` (observed families -> target) has a long tail; top is
`sheet+text->xlsx` 120. `callee` is Excel for all 1224 rows.

## What the current 10 cover

| case | action | surface | direction | band |
|---|---|---|---|---|
| 8825_v2 | read | PowerPoint | sheet+deck->pptx | medium |
| 8830_cv | read | PowerPoint | sheet+doc+deck+pdf+text->xlsx | medium |
| 8830_v2 | edit | BizChat | sheet+doc+deck+pdf->docx | easy |
| 8834_cv | read | Excel | sheet+pdf->xlsx | medium |
| 15370_v1 | edit | Excel | sheet+doc->xlsx | hard |
| 15377_cv | read | BizChat | sheet+doc+pdf+text->xlsx | medium |
| 15378_v2 | read | BizChat | sheet+doc+deck+pdf->? | medium |
| 20699_cv | read | PowerPoint | sheet+deck->xlsx | medium |
| 20699_v2 | read | PowerPoint | sheet+pdf->? | medium |
| 20701_cv | edit | PowerPoint | sheet+doc+deck->xlsx | medium |

Gaps: 0 `create`, 0 Word surface, 0 very-hard, 0 email/csv/text_note start,
1 SOC major. 7/10 are `read`, 7/10 medium.

## Fix

Draw a stratified sample with a fixed seed: rows = `starting_material_form` (8),
cols = `action` (3), one case per cell where non-empty, spread across
`soc_major`, then add hard/very-hard cases. Print the coverage table
(dimension x count) next to every bench result so a PASS rate always carries
its denominator. The source is `case_matrix.tsv` plus `meta.json`; no model needed.

# OA patch for dshc: DSF prompt changes (the 12 commits in the 2026-11-13 Teams report)

Base: Chi's branch `origin/user/chiz/dsf-substrate` at `c227815c9cf`
("Add flighted Substrate DeepSeek for Excel GPT-6.1"), the DSF baseline in the report table.

One commit = one patch, in report order, `git format-patch` from a replay of the 12 commits on that base.
Prompt changes plus only the plumbing needed to switch them on with a flight: 5 files, +27/-11.

## ⚠️ FLIGHTS — the patch does NOTHING unless these are ON

The prompt changes are behind flights.  Applying the patch alone changes no behaviour; enable these on top of
the DSF baseline flights (Chi's setup, which already includes `OfficeAgent.ModelSpecificSystemPrompts:true`):

| Flight | Value | What it turns on |
|--------|-------|------------------|
| **`OfficeAgent.XlsxJs.OfficeJsFailureGuidance`** | **`true`** | **The failure-guidance block (patches 0001-0012) in the Office.js tool description -- added by patch 0001** |
| `OfficeAgent.Excel.EnableMinimizeToolCalls` | `true` | steer toward fewer tool calls (existing OA flight) |
| `OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance` | `true` | Office.js reliability guidance (existing OA flight) |
| `OfficeAgent.Excel.EnableWorkbookCraftPrompt` | on (default) | craft prompt; carries the slim D9 `_deliverable` (patch 0010) -- do not turn it off |

One-line flight string (what our 192-case D12 bench ran):
```
OfficeAgent.Excel.EnableMinimizeToolCalls:true;OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance:true;OfficeAgent.XlsxJs.OfficeJsFailureGuidance:true
```

## Patches

| #  | patch | OA commit   | change                                                                                                       | in the final state    |
|----|-------|-------------|--------------------------------------------------------------------------------------------------------------|-----------------------|
| 1  | 0001  | 1c06249d1aa | `OfficeAgent.XlsxJs.OfficeJsFailureGuidance` flight + failure-guidance block (plugin.ts, tool .ts, 2 liquid) | yes                   |
| 2  | 0002  | a9d2672790a | FG v2: merged-range title write, range vs chart fill                                                         | folded into v4        |
| 3  | 0003  | 614a4e90c4c | FG v3: array counts, numberFormat on columns, custom CF formula                                              | folded into v4        |
| 4  | 0004  | 9d6f0f81bcd | FG v4: explicit load -> sync -> read pattern                                                                 | yes                   |
| 5  | 0005  | 23c75e63e09 | FG v5: extra shape rules                                                                                     | reverted by 0006/0007 |
| 6  | 0006  | 26cd06e09f9 | FG v6: revert v5, shape bullet positive-only                                                                 | reverted by 0007      |
| 7  | 0007  | 1d68b04ce5c | revert to v4                                                                                                 | yes                   |
| 8  | 0008  | 324e87c8062 | D3: core first, formatting in a guarded block                                                                | yes                   |
| 9  | 0009  | cd6d7b5d501 | D4: new table column = add empty, name, fill from body.rowCount                                              | yes                   |
| 10 | 0010  | 6ead2e3dee3 | D9: slim `_deliverable.liquid` (minimal functional formatting)                                               | yes                   |
| 11 | 0011  | 63b1f291499 | D10: write each block in one assignment                                                                      | removed by 0012       |
| 12 | 0012  | 0a31c853eae | D12: no read-back after a write                                                                              | yes                   |

`all-12.squashed.diff` = the net effect (`git diff c227815c9cf..` after all 12), for review in one view.

## Apply
```
git checkout -b dsf/dshc-prompt c227815c9cf
git am /path/to/169.oa-dshc-patch/00*.patch      # 12 commits, history kept
#   or: git apply 169.oa-dshc-patch/all-12.squashed.diff   (one change)
```
Then enable the flights in the **FLIGHTS** section at the top.

## Verified (2026-11-16)
- `git am` of 0001-0012 on `c227815c9cf`: 12/12 clean; resulting tree == the replay tree.
- `all-12.squashed.diff` applies on `c227815c9cf` (`git apply --check`).
- Final prompt files match what the 192-case D12 bench ran: `_failure-guidance.liquid` md5 `fc265db1`,
  `_deliverable.liquid` md5 `a1233a91`.

# Pivot sheet as open tab blocks wserver pane connect (plan 133 D/Z)

## Symptom
cc44 (query_44) and cc55 failed on every box: `connect_timeout` 3/3, calls=0.
Plan 133 Z task 128791 failed twice; c04 befc68aea7 `133Z-finding` = case-persistent, not box.

## Measured bisect (cj03, start_session probes, 0 model calls)
| probe                                   | result         |
|-----------------------------------------|----------------|
| query_24 (ext links only, no pivot)     | OK 11.5 s      |
| query_44 as-is                          | FAIL 124.7 s   |
| query_37 as-is                          | FAIL           |
| q44 pivot parts stripped                | OK 10.3 s      |
| q44 external links stripped             | FAIL           |
| q44 `activeTab=0`, pivot KEPT           | OK 10.5 s      |

The pivot itself does not cause the failure. The failure happens only when the workbook OPENS on
the sheet that holds the pivot (`workbook.xml <workbookView activeTab=..>` points at a sheet whose
`xl/worksheets/_rels/sheetN.xml.rels` has a `/pivotTable` relation).
All 14 pivot cases (query_37..83) open on their pivot sheet. The 6 plain cases (24..35) do not.

## Why (hypothesis, not proven)
When Excel opens on a pivot sheet, the initial render waits on pivot-cache load/refresh. The
add-in pane only connects after that first render settles, so start_session's connect wait times
out. We confirmed this only by the bisect above: same file, same pivot, a different open tab
connects in ~10 s. We did not trace it inside Excel.

## Fix (generic, staging only)
ssg_agent **753868b** `.github/skills/ssg-sim/wserver_leg.py`:
- `unpivot_active_tab(xlsx)` sets activeTab to the first visible non-pivot sheet and drops
  `tabSelected` and `firstSheet`. Every other part stays byte-identical.
- It is called in `run_leg` right after `shutil.copyfile(src, staged)`. `rec["stage_active_tab"]`
  records the change, and `WSERVER_KEEP_TAB=1` opts out.
- Test: `tests/assert-unpivot-active-tab.py` 20/0. Live: q37/44/55/56/82 5/5 OK in ~10.6 s.

## Verification
133Z: cc44=PASS (calls=8) cc55=PASS (calls=10), base093 RB 1/1 CB 1/1
(c04_133_2bb8c6, iter rbcb09.z133c.onx.r1, c02 XKTT7; EAEval report/09.3.bench.md).

## Commits
- ssg_agent 753868b: fix + test
- cluster c1bb769e: plan 133 D1 [X], bench-manifest pin ssg_agent f2768bd -> 753868b
- cluster cd3c55bd: Phase D DONE
- cluster 72822c6b: Z1 [X], Goal [3/3] DONE
- Plan: .github/REPL/133.wserver.connect.infra.fix.w5.org.txt (Phase D, Z)

## Lesson
If a case fails pane connect on every box, bisect the workbook (pivot / links / activeTab) with
model-free start_session before blaming boxes. Check what sheet the workbook opens on, not only
which parts it contains.

# 4. Case folder names are too hard to remember and type

`soc-11-1011.00_task-8830_cv-522e8bcd`: 24–37 chars (median 28), three
separators (`-`, `_`, `.`), and an 8-hex suffix on all 264 grid-wave cases.
Nobody can say it out loud, type it from memory, or tell two apart in a log.
The ambiguity is real: `8830_cv` and `8830_v2` are different cases with
different files and asks.

## Measured

- `task-<N>` alone: 1148 unique for 1224 cases (some tasks have v1..v4 + cv)
- `<N><suffix>` (`8830cv`, `8830v2`, `20699v2`): **1224 unique, 0 collisions**

## Fix

- Short id = `t<task><ver>`, e.g. `t20699v2`, `t8830cv`. Add an `id` column to
  `case_matrix.tsv`, and a symlink dir `cases.by-id/t20699v2 -> ../cases/soc-...`
  (or a `case <id>` resolver), so bench TSVs, room posts and plans use the
  short form.
- A bench result row should show `id`, `form`, `action` and `band` together, so it reads
  like `t20699v2 pdf/read/medium` instead of a path.

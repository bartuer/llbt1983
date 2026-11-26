# 3. Utterance design — we asked the wrong question

**Problem.** The bench sends `head -1 requirement.md` without the `#`, which is the
*title* ("Check FP&A's monthly review deck against my ops workbook before the
call"). It is not a request. 6/10 cases returned an empty answer, and grading
still passed because it only checks that the Office.js is valid.

Every case (1224/1224) already has the real utterance:

| section in requirement.md | use |
|---|---|
| `## Prompt` | the user's real ask, from the starting surface (median 63 words) |
| `## If I were already in Excel` | same ask, phrased from inside Excel = **ctxcore's surface** |
| `## Files` | each file tagged `starting material` / `reference` / `target` / `unrelated` |

Note: `meta.json .query` repeats `## Prompt`; `in_app_phrasing` is the Excel
variant. Use these fields, not the markdown title.

## Rules for the eval utterance

1. Use `in_app_phrasing` (we run inside Excel) and fall back to `## Prompt`.
   Never use the title.
2. Point at the workbook the phrasing names ("this tab" = the starting
   workbook, or the reference xlsx). Don't pick "first xlsx sorted": that picks
   `~$` lock files and "boise spokane route idea.xlsx" (tagged unrelated).
3. The 5208 `unrelated` files are **negative controls**, not noise to strip:
   a good answer must cite 0 cells from them.
4. The probe question must stay hand-written and short, and live in a TSV
   (`case<TAB>utterance<TAB>workbook`) in git, not hard-coded in the script.

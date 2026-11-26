# DSF office.js prompt patches (cluster plans 162/166 -> OfficeAgent)

LANDED on OfficeAgent `dki_research/excel_agent_ghcp_container` (head 63b1f291499, 2026-11-12 15:0xZ); first pushed as `dki_research/dsf_ojs_prompt_166`, based on
`dki_research/excel_agent_ghcp_container` @ fd45c183dbe.  It already carries FG v1-v4
(1c06249d1aa..1d68b04ce5c, `_failure-guidance.liquid` md5 3d187e61).

| patch | change | file md5 after |
|---|---|---|
| 0001 | FG D3: core first, optional formatting in a guarded block | _failure-guidance f5b63b3a |
| 0002 | FG D4: new table column = add empty, name, fill from body.rowCount | _failure-guidance 64d1f486 |
| 0003 | craft prompt D9: slim `_deliverable.liquid` | _deliverable a1233a91 |
| 0004 | FG D10 (experimental, not kept in 166) | _failure-guidance c058abb0 |

Best kept arm (166 best.txt = D9) = patches **0001-0003**.  0004 = latest experiment.

Apply on any OfficeAgent checkout of the research branch:

    git fetch origin && git checkout dki_research/excel_agent_ghcp_container
    git am .github/REPL/167.legs/oa-patches/000[1-3]*.patch      # D9 (best)
    git am .github/REPL/167.legs/oa-patches/0004*.patch          # optional: + D10

or take the branch directly: `git checkout dki_research/dsf_ojs_prompt_166`.

The flags the arm needs at runtime (unchanged):
`OfficeAgent.XlsxJs.OfficeJsFailureGuidance:true` (FG) and `OfficeAgent.Excel.EnableWorkbookCraftPrompt:true`
(craft prompt, includes `_deliverable`).  Verified: `git am` of 0001-0003 onto fd45c183dbe gives
`_failure-guidance` 64d1f486 and `_deliverable` a1233a91, the exact files the D9 bench ran.

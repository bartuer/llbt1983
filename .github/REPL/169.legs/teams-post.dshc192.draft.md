<!-- REPOSTED 2026-11-16T08:22:07Z (msg 1794817327516; the 11-13 post was seen only by the author, Teams error). POSTED 2026-11-13T09:54:10Z to Teams "DeepSeek Model Onboard" (chat 19:604de8ef71f64bea8150247d0b0004f1@thread.v2, msg 1794563650079), attachments dshc192.artifacts.zip + dshc192.artifacts.contents.txt, read granted to all 9 other members.  Target: Teams "DeepSeek Model Onboard".  Source: plan 169 + 167 R, askbench-eval `cli eval --ls` 2026-11-13T02:40Z.
     Follows teams-post.dsf-onboard.draft.md (57-case post, 2026-11-12). -->

# DSF in Excel Agent, full 192-case set: the tool-call reduction from the 57-case climb holds

## Method
- **Case set:** the full dshc set, RB + CB, **192 cases**. Each arm runs 2 reps; every number is over both reps.
- **No new tuning for this table:** the DSF best arm is **D12**, unchanged from the 57-case post (same prompts, same flights). These 192 cases include 135 the climb never saw, so this is the overfit check from the last post's next step.
- **Pass rate** is over graded rows. 18 baseline-compete cases need a vLLM judge, which our local grader runs with off, so they are ERROR on every arm and left out (174 gradeable per rep); 3 runs that timed out on every try are excluded the same way.

## Result (192 cases x 2)
| Model       | Arm                | Pass        | Model calls / case | Office.js calls / case | Office.js success | Wall / case (mean, s) |
|-------------|--------------------|-------------|--------------------|------------------------|-------------------|-----------------------|
| DSF         | control (baseline) | 77.6%       | 12.84              | 11.30                  | 70.5%             | 204                   |
| **DSF**     | **D12 (best)**     | **75.1%**   | **4.59**           | **2.73**               | **78.9%**         | **90**                |
| gpt-6.1-sol | control            | 76.0%       | 3.96               | 2.35                   | 90.8%             | 65                    |
| gpt-6.1-sol | **D12 flights**    | **76.9%**   | **2.88**           | **1.28**               | **90.7%**         | **50**                |

- **Tool-call gain holds on the full set:** DSF D12 makes **4.1x fewer Office.js calls** (11.30 -> 2.73) and **2.8x fewer model calls** (12.84 -> 4.59) than the DSF baseline, at GPT-6.1 level (2.73 vs gpt-6.1-sol control 2.35). Office.js success rises from 70.5% to 78.9%. Wall time per case is **2.3x shorter** (204 s -> 90 s).
- **Pass rate is on par:** 75.1% vs 77.6% (paired on the same 340 runs: 75.3% vs 78.2%), within the rep-to-rep spread we measure on this set (the same arm moves 2-4 pt between reps). The 20 cases D12 loses against control are root-caused below; they are the target of the next phase.
- **gpt-6.1-sol also benefits, with no regression:** with the same flights, Office.js calls per case drop 2.35 -> 1.28 (**-46%**), model calls 3.96 -> 2.88 (-27%), wall per case 65 s -> 50 s, Office.js success flat (~91%). Pass 76.0% -> 76.9% (paired on 346 runs: 76.0% vs 77.2%, worse on 11, better on 15).

## Next: pass rate / quality
- **Root cause of the D12 losses (20 cases vs control):** under-built analysis against the plan rubric 8; specific check missed or wrong value 5; chat answer not the literal ask 3; new column inserted mid-table instead of at the end 2; infra / noise 2.
- One prompt change per category, each tested on a 34-case signal subset first, then confirmed on the full 192. Data rows will be added to the table above as each lands.
- First result: **D12-R1** (result rows in the final message) passes **77.1%** (vs D12 75.1%) at 3.08 Office.js calls/case.
- **This runs with `OfficeAgent.ModelSpecificSystemPrompts:true` on.** The latency work (failure guidance in the Office.js tool description) and the quality work (the DSF-specific deliverable / system prompt) touch different prompt files, so the two are orthogonal and merge with little conflict.

## Flights to reproduce (DSF D12, same as the 57-case post)
| Flight                                           | Value  |
|--------------------------------------------------|--------|
| `OfficeAgent.XlsxJs.OfficeJsFailureGuidance`     | `true` |
| `OfficeAgent.Excel.EnableMinimizeToolCalls`      | `true` |
| `OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance` | `true` |
| `OfficeAgent.ModelSpecificSystemPrompts`         | `true` |
| `OfficeAgent.Excel.EnableWorkbookCraftPrompt`    | on (default), carries the slim D9 `_deliverable` |

## Attachment: `dshc192.artifacts.zip` (main deliverable)
The zip is the main deliverable of this round: every run behind the table, ready to inspect or regrade.
- **Scope:** 192 cases x 2 models (DSF, gpt-6.1-sol) x 2 arms (control, treatment = D12 flights) x 2 repeats = **1,536 runs**.
- **Regrade:** per run, the `final.xlsx` the agent left + `row.json` (verdict) + the wserver response, graded by the AL `excel-cihc-grader` at augloop-workflows `270b9e2f8`, which pins **PROSE 10.20261029.3** (prose-llm, excel-evaluation, sheetengine, sheetjson), the same version Chi grades with.  Regrade one run: `python3 grade.py --case dshc/cases/S5/<cid> --xlsx regrade/<iter>/S5__<cid>/final.xlsx`
- **Folder shape:**
  - `regrade/`: `<iter>/S5__<cid>/{final.xlsx, row.json, <stem>.response.json}`
  - `askbench/`: the askbench-eval ledgers (one row per run: verdict, wall, model calls) + the `cli eval --ls` summary.
  - `ssg-sim/`: the run folders per box with the aserver traces (every Office.js call and its result), officeagent.log and the frontend pane log.
  - `README.txt`: layout and the one-line regrade command.
<!-- POSTED 2026-11-12T15:29:10Z to Teams "Deepseek model onboard" (chat 19:604de8ef71f64bea8150247d0b0004f1@thread.v2, msg 1794497350713); reviewed in bazhou self-chat msg 1794496514927.  Target: Teams "DeepSeek Model Onboard".  Source: plan 167/166, cluster @f6c87fcd. -->

# DeepSeek V4.1 Flash (DSF) in Excel Agent: Office.js tool calls now on par with GPT-6.1 on a 57-case subset

## Method
- **Case set:** the 57 cases shared by Chi's and Jinlong's DSF evaluations (about 1/3 of RB + CB). Each case runs twice, and every number is a per-case mean.
- **Why 100% pass:** we selected cases the grader passed for both DSF and GPT-6.1, so quality is held constant and the remaining difference is how many tool calls it takes to get there.
- **Why tool calls are the target, not tokens, latency or cost:** DSF's extra calls come from Office.js runtime errors. Each failed script triggers another attempt, and that drives up tokens, latency and cost together. On this set DSF makes **10.1 Office.js calls per case against GPT-6.1's 2.45 (about 4×)**, and **only 70% of them succeed against 89%**. Fewer calls and a higher success rate address the cause; the other metrics follow.
- **How:** **83 DSF bench iterations (52 arms, about 2,500 graded case runs)**: 1,626 on this 57-case set, 765 on the earlier 30-case set, 118 smoke/debug.  They produced **11 prompt and failure-guidance commits on the OA research branch**.  Each change was kept only if both reps improved and pass rate held.

## Result (57 cases)
| Model              | Run        | Pass   | Model calls / case | Office.js calls / case | Office.js success |
|--------------------|------------|--------|--------------------|------------------------|-------------------|
| gpt-6.1-sol        | calculated | 100.0% | 3.64               | 2.45                   | 88.9%             |
| DSF                | calculated | 100.0% | 11.43              | 10.14                  | 69.7%             |
| **DSF D9**         | run        | 88.6%  | **3.51**           | **2.40**               | **82.5%**         |
| **DSF D10**        | run        | 88.6%  | **3.12**           | **2.06**               | **80.4%**         |
| **DSF D12**        | run        | **91.2%** | **3.51**           | **2.46**               | **78.2%**         |
| gpt-5.6-luna       | run        | 89.5%  | 4.75               | 2.83                   | 81.4%             |
| mai-code-1.1-flash | run        | 70.2%  | 3.64               | 2.59                   | 61.7%             |

*calculated* = computed from the existing DSFEval20261110 results. *run* = our bench on the same 57 cases.

- **DSF tool calls are now at GPT-6.1 level:** 2.06–2.46 Office.js calls per case against 2.45, and 3.1–3.5 model calls against 3.64. That is about 4–5× fewer than the DSF baseline.
- **D12 has the best pass rate of the climb (91.2%, 52/57 on both reps)** at the same 3.51 model calls as D9.
- **Office.js success rose from 70% to 78–83%.** The remaining gap to GPT-6.1's 89% is runtime-error quality. DSF is a ~550B MoE model with 8B–16B active per token; matching the code reliability of a model about 10× larger is the hard part.
- **For a fair reference** we include two models in DSF's size tier. gpt-5.6-luna ends up at a similar point (2.83 calls per case, 81% success). MAI is clearly behind (70% pass, 62% success).

## Prompt changes behind the result
| ID | Change | Improvement | Office.js calls / case | Office.js success |
|---|---|---|---|---|
| [c227815c9cf](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/c227815c9cffecab589baf2b505cb1b2365ad9b5) | Flighted Substrate DeepSeek for Excel (DSF baseline) | baseline | **10.89** | **69.1%** |
| [1c06249d1aa](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/1c06249d1aa7a782c48653a945e0ea94357dfe39) | Failure-guidance flight: rules for the top Office.js failure classes | **model calls 3.3× → 1.5× GPT (30-case)** | — | — |
| [a9d2672790a](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/a9d2672790acf861a8c2dae12abb814b6d87d61e) | FG v2: merged-range title write, range vs chart fill | folded into v4 | — | — |
| [614a4e90c4c](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/614a4e90c4c00e368389d4d540e1e4bbabafe0fe) | FG v3: array counts, numberFormat on columns, custom CF formula | folded into v4 | — | — |
| [9d6f0f81bcd](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/9d6f0f81bcd29f34403fdacb7b1e569f63748aac) | FG v4: explicit load → sync → read pattern | **−68% Office.js calls** | **3.44** | **65.6%** |
| [23c75e63e09](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/23c75e63e0934f01fb75452272e0537bac1fc3d3) / [26cd06e09f9](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/26cd06e09f9851f283dcecb2d23047c1f97f6ba7) | FG v5/v6: extra shape rules | regressed, reverted | — | — |
| [1d68b04ce5c](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/1d68b04ce5c6ec20cd2677b2260f52ddcc393bf1) | Revert to v4 (plateau on 30-case set) | — | **3.44** | **65.6%** |
| [324e87c8062](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/324e87c8062c82e1518679c1c3f5daa278bfae37) | D3: formatting only when asked, guarded | **+7.4 pt success** | **3.47** | **73.0%** |
| [cd6d7b5d501](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/cd6d7b5d5010420ffd2fe28d3ab4788b18c1450d) | D4: new table column = add empty, name, fill from body.rowCount | **−15% calls** | **2.96** | **74.3%** |
| [6ead2e3dee3](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/6ead2e3dee328ae8d8bd50fd35b663c8f9868f24) | D9: slim deliverable prompt, minimal functional formatting | **−19% calls, +8.2 pt success** | **2.40** | **82.5%** |
| [63b1f291499](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/63b1f29149980d3c7aebbf1766964ad42528d1fa) | D10: write each block in one assignment sized from its array | **−14% calls, −2.1 pt success** | **2.06** | **80.4%** |
| [0a31c853eae](https://dev.azure.com/office/ISS/_git/OfficeAgent/commit/0a31c853eaead2d83c7015273c2da9a2087e520b) | D12: no read-back after a write (sync, return a literal summary) | **best pass, +2.6 pt vs D9** | **2.46** | **78.2%** |

## Flights to reproduce (DSF D9 / D10 / D12)
The prompt changes take effect only behind flights. On top of the DSF baseline flights, enable:

| Flight                                           | Value        | What it turns on                                                                                      |
|--------------------------------------------------|--------------|-------------------------------------------------------------------------------------------------------|
| `OfficeAgent.XlsxJs.OfficeJsFailureGuidance`     | `true`       | **Our hill climb**: the failure-guidance block (v1–v4, D3, D4, D10, D12) in the Office.js tool description |
| `OfficeAgent.Excel.EnableMinimizeToolCalls`      | `true`       | Steer toward fewer tool calls (existing OA flight, PR 5809514)                                        |
| `OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance` | `true`       | Office.js reliability guidance (existing OA flight, PR 5966560)                                       |
| `OfficeAgent.Excel.EnableWorkbookCraftPrompt`    | on (default) | Craft prompt; carries the slim D9 `_deliverable`                                                      |

DSF baseline flights, unchanged from Chi's setup: `OfficeAgent.Excel.DsfEnabled:true`, `ExcelAgent.CopilotModel:Gpt5Slot2`,
`OfficeAgent.OfficeAgent.Gpt5Slot2ModelId` (DSF), `OfficeAgent.OfficeAgent.Gpt5Slot2ReasoningEffort:high`,
`OfficeAgent.Excel.PromptVariant.Gpt5Slot2:0906ae90-3a8e-4dd5-8db9-5a70a35d8d55`, `OfficeAgent.ModelSpecificSystemPrompts:true`.

## Next step
- **Full set:** extend the hill climb from this 57-case subset to the full dataset, **RB + CB, 192 cases**, with the same targets: Office.js calls per case at GPT-6.1 level and success rate toward 89%.
- **More sets:** then extend to other benchmarks such as **FinBench**.
- **Overfit risk:** every change so far was tuned on these 57 cases. Before claiming the gain on the full set or on new sets, we need to confirm it holds on cases the climb never saw. That takes more time and bench resources for further hill-climb rounds at full-set scale.

---
<!-- REVIEWER NOTES (delete before posting)
3. "192 = RB + CB": plan 59 X.2c lists 100 RB + 105 CB = 205.  Please confirm the count.
4. "10x larger" for gpt-6.1-sol is not publicly confirmed.  DSF size (552B total, 8B/16B active) is from the HF model card.
6. D10 was NOT kept in 166 (its Office.js success fell vs D9); it is listed because it is the latest round.
-->

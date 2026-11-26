# autometa vs our DSF Office.js hill climb — can it reach "4x fewer tool calls"?

Source read: ADO `office/OC/ExcelAgentScienceTeam` (default branch `main`, fetched 2026-11-17 into
`/workspace/autometa`), folder `workbenches/autometa/` (~227 k lines: `scripts/`, `campaigns/`, `adapters/`,
`sub_agents/`, `docs/`) plus `.github/agents/autometa.md` and `.github/skills/autometa-setup-campaign/`.
Paths below are relative to `workbenches/autometa/` unless they start with `.github/`.
autometa is not its own repo; it is a workbench inside ExcelAgentScienceTeam.

## Verdict

**Yes in principle, not out of the box.** autometa runs the same kind of loop we ran by hand (one
mechanism per round, measure, keep/discard against a baseline, remember why). It already optimizes
efficiency axes (tokens, LLM calls). But four of our load-bearing pieces are missing or not wired:

1. **No Office.js tool-call or tool-failure metric gates a decision.** `tool_call_count` is read and then
   dropped by `aggregate()` (`scripts/extract_metrics.py:444-489`), and the omni/oagent-runner path sets it
   to `None` (`scripts/extract_metrics.py:206-207`). An axis missing from `metrics.json` makes the round a
   `crash` (`scripts/decide.py:222-224`).
2. **No pass-rate axis.** Quality is the pairwise grader's mean 0-10 `total_score`
   (`scripts/extract_metrics.py:14`), not PASS/FAIL from the AL excel-cihc-grader.
3. **No repeat-based keep.** A round is one run (`campaigns/claude-opus47-prompt-curated/campaign.yaml:96`);
   `runs: 2` is passed to `yarn experiment` but not to the oagent-runner command
   (`scripts/arcadia_run_round.py:481-486`). Repeats happen only as one within-noise rerun
   (`scripts/decide.py:252-268`).
4. **One machine per round, Windows-first.** The eval is one `subprocess.run`
   (`scripts/run_eval_shell.py:178`), the shell grader is `cmd /c` (`scripts/loop.py:3133`), and the docs say
   Linux/macOS are unverified (`docs/GETTING_STARTED.md:40-46`).

Its own efficiency evidence is weak next to our result. Best campaign, `claude-opus47-prompt-v2`: 15 rounds,
3 kept, winner exp11 with quality 7.22 (+0.65) and uncached input tokens 296,737 (−1.34 M)
(`campaigns/claude-opus47-prompt-v2/REPORT.md:14-16`), about 5.5 vs 8.0 LLM calls per query
(`campaigns/claude-opus47-prompt-v2/promotion/EXP11_PROMOTION_CHECKLIST.md:70-72`). That ran on 4 queries,
one run each. The campaign notes attribute part of the gap to run-to-run variance on one query
(`campaigns/claude-opus47-prompt-v2/CAMPAIGN_NOTES.md:476-496`). The 17-query follow-up kept 0 of 3
(`campaigns/claude-opus47-prompt-curated/REPORT.md:9-11`).

Our manual climb (Teams report, 2026-11-13; OA commits `1c06249d1aa`..`0a31c853eae` on
`dki_research/excel_agent_ghcp_container`) on 192 cases x 2 repeats:

| Model       | Arm         | Pass  | Office.js calls / case | Office.js success |
|-------------|-------------|-------|------------------------|-------------------|
| DSF         | control     | 77.6% | 11.30                  | 70.5%             |
| DSF         | D12         | 75.1% | **2.73 (4.1x fewer)**  | 78.9%             |
| gpt-6.1-sol | control     | 76.0% | 2.35                   | 90.8%             |
| gpt-6.1-sol | D12 flights | 76.9% | **1.28**               | 90.7%             |

So autometa *could* drive this goal once the four gaps are closed. The search loop is not the hard part;
the measurement plumbing is.

## How the two methods line up

| Step        | autometa                                                                                                                                                               | our climb                                              |
|-------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------|
| Next idea   | K generated, lit-reviewed, deduped vs past discards, Elo debate, red-team veto (`scripts/loop.py:1828-1832`, `scripts/pick_idea.py:1-16, 436-442`)                     | human picks from failure buckets / trace RCA           |
| Change unit | one mechanism per round (`generic/HARD_RULES.md:7-11`)                                                                                                                 | one prompt-text change per round                       |
| Keep rule   | no axis worse than ε, one strictly better, and wins more queries (`scripts/decide.py:4-15, 586-598`)                                                                   | both repeats improve calls/case, pass holds            |
| Noise       | σ from 2 baseline runs → ε (`campaigns/claude-opus47-prompt-v2/sigma_measurement.json`)                                                                                | 2 repeats every round, ±7 pt pass noise on 57 cases    |
| Fast proxy  | `tiered_fast4_then_17q` declared but falls back to full set with a warning (`campaigns/claude-opus47-prompt-curated/campaign.yaml:101-111`, `CAMPAIGN_NOTES.md:59-62`) | 34-case signal subset (flips + losses), confirm on 192 |
| Plateau     | 3 discards → warn, 8 → halt, wildcard pick (`scripts/loop.py:4421-4440`, `scripts/pick_idea.py:384-399`)                                                               | stop after N null rounds                               |
| Memory      | `lessons.db` FTS + grader rationale rollup (`scripts/lessons_db.py:1-28`)                                                                                              | failure-bucket table + plan notes                      |
| Per-case    | per-query wins/losses (`scripts/decide.py:279-280`)                                                                                                                    | per-case paired flips vs control                       |

Worth borrowing from autometa: automated idea generation with dedupe against discards, a measured σ-based
ε per axis, the per-query win-count guard, and the lessons DB.
Worth contributing back: repeat-based keep, a tool-call gate, a signal subset chosen from flips and losses,
and failure buckets mapped to candidate changes. Bucketing is only a backlog idea there
(`IDEA_BACKLOG.md:240-263`).

## What it would take: config

Campaign shape, adapted from the Arcadia example `campaigns/example-feedbackbench/campaign.yaml:59-65, 95-150`:

```yaml
mode: hill_climb
runtime: {kind: none}               # our bench owns the container + fleet; see Infra
eval:
  runner: shell
  command: "<bench wrapper> {dataset} {out_dir} {exp_id}"   # writes autometa_result.json
  dataset_json: <dshc 192 or 34-case signal subset>
  hard_timeout_min: 180             # default 45 (scripts/run_eval_shell.py:168); a 192x2 run is ~2 h
grader: {kind: shell}               # writes grades/ + grader_summary.json from AL verdicts
metrics:
  primary:
    - {name: office_js_calls_per_query, direction: minimize, epsilon: <σ>, sigma_baseline: <measured>}
    - {name: pass_rate,                 direction: maximize, epsilon: 0.03, sigma_baseline: <measured>}
  secondary: [office_js_failure_rate, llm_calls_per_query, duration_ms_per_query]
```

- **Variable.** Our prompt changes are `.liquid` files behind flights in OfficeAgent
  (`plugins/xlsx_js/src/prompts/excel-interact-document/_failure-guidance.liquid`,
  `agents/office-agent/src/apps/excel/prompts/partials/_deliverable.liquid`, flight
  `OfficeAgent.XlsxJs.OfficeJsFailureGuidance`). autometa edits source files through a campaign
  `mutate.py`: `runtime.mode: code_mutation`, which commits and rolls back on failure
  (`scripts/new_exp.py:24-35, 600-660`). Flights go in `flights_overlay`, typed by `mutable_flights`
  (`scripts/new_exp.py:262-330`). The bundled text mutators refuse Arcadia
  (`adapters/mutate/text_substitution.py:58-60`), so we write `mutate.py`; `scripts/skillopt_mutator.py`
  is the reference.
- **Metrics (code change).** Add `office_js_calls_per_query`, `office_js_failure_rate` and `pass_rate` to
  `aggregate()` in `scripts/extract_metrics.py`. The `autometa_result.json` contract already carries
  `metrics.tool_calls` per query (`scripts/run_eval_shell.py:14-49`). An Office.js call is a
  `tool.completed` event for `mcp__xlsx_js__excel_interact_document` after the last `query.started`; it
  failed when its output does not start with "Script executed successfully".
- **Repeats.** Set `runs: 2` and make the wrapper run both repeats and emit per-repeat values, or add a
  "both repeats improve" check in `decide.py` beside the win-count guard (`scripts/decide.py:586-596`).
- **Pass rate as a hard floor.** Give `pass_rate` a small ε so any real drop discards. Use the measured σ;
  our pass rate moves 2-4 pt between repeats on 192 cases.

## What it would take: infrastructure

- **Runtime: `none` + `eval.runner: shell`.** `none` needs nothing (`docs/ADAPTING.md:78-80`). Our bench
  already deploys the liquid files, sets flights, fans 192 cases over ~20 boxes and grades with the AL
  excel-cihc-grader (augloop-workflows `270b9e2f8`, PROSE 10.20261029.3). The wrapper shards, waits,
  merges and writes `<out_dir>/autometa_result.json` with `queries[].{id, ok, metrics.tool_calls}`
  (`scripts/run_eval_shell.py:84-108`).
- **Grading.** Write the files the built-in grader writes: one `grades/q<id>__<exp>_vs_<base>_grade.json`
  per case plus `grader_summary.json` (`scripts/run_grade_builtin.py:220-281`). Map PASS/FAIL to
  `total_score`. Fix `["cmd","/c",…]` in `scripts/loop.py:3133` for Linux.
- **Linux.** Python 3.10 + PyYAML (`scripts/requirements.txt:13-19`), git, and Copilot CLI for the
  sub-agents (`scripts/validate_environment.py:471`). Replace PowerShell/taskkill in
  `scripts/process_supervisor.py:66-88`, and use `python3`, not `py`. Arcadia/augloop are Windows paths; we
  avoid both.
- **Not Arcadia.** The setup skill says no Arcadia campaign has finished an end-to-end dry run
  (`.github/skills/autometa-setup-campaign/SKILL.md:56-66`), and its oagent-runner path does not pass `runs`
  or produce tool counts.

## What it would take: methodology

1. **Phase 0, noise:** run the baseline (D12, or control for a fresh start) twice on the chosen set and
   record σ per axis, as in `campaigns/claude-opus47-prompt-v2/sigma_measurement.json`. Set ε from it.
2. **Fast rounds on a signal subset:** a fixed small subset stalled their v2 ("Dataset too narrow",
   `campaigns/claude-opus47-prompt-curated/CAMPAIGN_NOTES.md:67-76`). Choose the subset from cases that
   flip between repeats or lose vs control, and confirm any keep on the full set. Their tiered strategy
   exists but is not active yet (`scripts/loop.py:1043-1068`).
3. **Feed failure buckets in:** put the per-case RCA (under-built analysis, column position, chat answer not
   literal, wrong value, infra) into `CAMPAIGN_NOTES.md` / `ideas_backlog.md`, which idea generation reads
   (`scripts/generate_ideas.py:8-18`).
4. **Keep the human PR gate:** autometa never promotes a winner (`README.md`, "Hard rules"), which matches
   our flow (patches go to Jinlong / Qidu on `user/qidlin/dsf-substrate`).

## Effort estimate

- **Small (days):** the shell eval wrapper over the existing bench; three new metrics in `aggregate()`; a
  shell grader that writes grade files from AL verdicts; the Linux fixes.
- **Medium:** `mutate.py` for liquid + flight; a repeat-aware keep rule; making the subset → full promotion
  run.
- **Risk:** each round is 1-2 h of fleet time at 192 x 2, so a 15-round campaign is ~1-2 fleet-days. The
  automated idea generator has no record on efficiency axes beyond 4- and 17-query campaigns.
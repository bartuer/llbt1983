# Copilot cost per model (2026-10-19) — and the switch to gpt-6.1-sol

Machine copy: `.github/skills/purl/model-cost.json` (schema `purl.model-cost/1`) — purl's
source of truth for token/cost estimates.  Spend source: `bin/copilot-quota.sh --spend-only`.

## Method
`$/call = MyAISpend MTD $ (Power BI, per model) ÷ calls (session_usage, same window)`.
The two sources overlap imperfectly, so $/call is an estimate (±10-20%).

## Table (MTD 2026-10, total $9,827.85 = 491% of the $2,000 / 200k-credit limit)

| model              | MTD $   | $/call  | quota/call | note |
|--------------------|---------|---------|------------|------|
| gpt-5.6-sol        | 9619.30 | 0.0533  | 1          | 99.5% of calls = `/prg ask` askbench, Oct 4–10 |
| gpt-6-sol          |   99.50 | n/a     | 1          | 5 calls — unreliable sample |
| gpt-6-astra        |   65.82 | 0.285   | 0.92       | the only expensive one |
| gpt-5.6-luna       |   21.79 | 0.0040  | 1          | cheapest |
| gpt-6.1-sol        |   17.76 | 0.0138  | 1          | **new default** (~3.9× cheaper than 5.6-sol) |
| mai-code-1.1-flash |    2.73 | 0.0076  | 1          | |
| gpt-6-luna         |    0.93 | 0.0172  | 1          | |

## Caveats
- Dollars (MyAISpend) ≠ GHE quota units: every model but astra costs 1 premium_interaction
  per call, so the switch saves **dollars, not GHE quota**.
- GHE premium_interactions 1,000,015 / 1,000,000 → all GPT models 429 on this login until
  the reset 2026-11-01; the switch cannot be live-tested before then.
- The same bench on luna would have been ~$700 instead of ~$9,600.

## Switch made
`gpt-5.6-sol` → `gpt-6.1-sol` as default in `askbench/eval-run.sh`, `askbench/gold-bench.sh`,
`bin/prg-ask-authcheck.sh`, and `bin/bench_gate.py` KINDS (e1224/gold/hold — must move
together or gate rule (c) refuses).  `ASKBENCH_AGENT_MODEL=gpt-5.6-sol` still selects the old one.
The first gold/hold run on 6.1-sol is a model-change baseline: compare it to the 5.6-sol
baselines with an explicit expected_delta / `BENCH_GATE_FORCE` reason, not as a regression.

## Evidence
- spend per model [`bin/copilot-quota.sh --spend-only` 2026-10-19]
- quota 1,000,015/1,000,000, reset 2026-11-01 [`bin/copilot-quota.sh`]
- bench gate passes after switch [`bin/bench-gate.test.sh` PASS]

## Rate card (measured 2026-10-19) -- why 6.1-sol is cheaper

`session.shutdown` carries `modelMetrics.<m>.totalNanoAiu` and the token split.  Least squares of
AIU on (input, cache_read, cache_write, output) over every session on 27 boxes -- WSL
`~/.copilot/session-state` and ssg-sim `traces/*/aserver/*/events.jsonl` -- fits each model with
**R2 = 1.0000**, i.e. the exact price list (AIU per 1M tokens, 1 AIU = $0.01):

| model        | sessions | input | cache_read | cache_write | output |
|--------------|---------:|------:|-----------:|------------:|-------:|
| gpt-5.6-sol  |     8554 |   400 |         40 |         500 |   2000 |
| gpt-6-sol    |      775 |   200 |         20 |         250 |   1000 |
| gpt-6.1-sol  |      343 |   200 |     **10** |         250 |   1000 |
| gpt-5.6-luna |      395 |    20 |          2 |          25 |    120 |
| gpt-6-luna   |       47 |    10 |          1 |        12.5 |     50 |

- **6 -> 6.1: only cache_read halves.**  On the askbench mix (cache_read ~30% of the bill) the same
  work is ~14% cheaper -- not 4x.
- **5.6 -> 6: every token type halves.**
- **The ~4x vs 5.6-sol per call** = 2x rate card x ~2x cache_write: 5.6-sol /prg ask calls averaged
  15k cache_write tokens (cold prefix per short session) = 74% of a 10.2 AIU call; 6.1-sol 2.5 AIU/call.
- gpt-6-sol was NOT 5 calls: h4.28/h20/h30 (Oct 13-16) ran it inside the container (aserver), which
  session_store never sees -- telemetry shows 5,647 requests at 2.04 AIU ($0.020)/req.

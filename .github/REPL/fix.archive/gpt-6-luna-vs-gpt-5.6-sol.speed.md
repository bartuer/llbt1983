# gpt-6-luna vs gpt-5.6-sol -- speed (MEASURED 2026-10-14 ~07:55Z, one box)

Q (user): "gpt-6-luna is faster than gpt-5.6-sol?"  A: yes, on this probe.
gpt-5.6-sol makes about **70 % of gpt-6-luna's token rate** (71 vs 100 tok/s), so
long answers take ~25 % less wall time on luna.  First-token time is about the same.

## Method
- localhost lserver 86a3b95 (:11434), streamed `POST /v1/responses`, `reasoning.effort=low`.
- 5 runs per model, order alternated (sol, luna, sol, ...) so a slow window hits both.
- script: `/tmp/bench.py N` (ad hoc; times first `output_text.delta` and `response.completed`).
- routing: `gpt-6-luna` = GHE-only row (lserver `src/substrate/config.ts` ~171, native
  Responses); `gpt-5.6-sol` resolves to **Substrate** `dev-gpt56-sol` (dev-gpt-56-reasoning-sol).

## Result (median of 5)

| prompt                  | model       | first text | total   | tok/s |
|-------------------------|-------------|-----------:|--------:|------:|
| short ("say OK")        | gpt-5.6-sol |   1.01 s   |  1.04 s |   -   |
| short                   | gpt-6-luna  |   0.80 s   |  0.91 s |   -   |
| long (~590 out tokens)  | gpt-5.6-sol |   1.90 s   | 10.20 s |  ~71  |
| long                    | gpt-6-luna  |   1.75 s   |  7.65 s | ~100  |

One sol long run had a 12.4 s time-to-first-text outlier (Substrate queue), not in the median.

## Caveats
- One box, one 10-minute window; backends differ (GHE vs Substrate), so this is
  "route as configured", not model vs model on the same backend.
- Plain chat, no tools.  Plan 97 Context (fast-model recheck, prg-ask plan call with a
  forced tool) measured a different picture: dev-gpt56-sol median 5.0 s vs gpt-6 family
  9-12 s; gpt-6-luna as planner 10.3 s.  So luna is faster at *streaming tokens*, not
  (yet) at the prg-ask planner call.  The h4.28 agent lane is the open question:
  plan 97 Phase L (h4.6luna).

## Bench result: h4.28 gpt-6-luna vs gpt-6-sol (plan 97 L, 2026-10-14)

Source: askbench-eval `<iter>/shard.*/ledger.jsonl` (last row per case), bench wall from
`~/.fleet/h4-wide/*.report.md` (launch -> last box .done).  All width 28, one shard per box.

| iter         | model      | PASS  | ERR | bench wall s | case avg s | case med s | p90 s | max s |
|--------------|------------|-------|-----|-------------:|-----------:|-----------:|------:|------:|
| h4.96k6a     | gpt-6-sol  | 27/28 | 0   | 535          | 180.4      | 157.2      | 266.0 | 385.7 |
| h4.96k7a     | gpt-6-sol  | 26/28 | 0   | 554          | 194.0      | 164.3      | 263.9 | 446.8 |
| h4.97ga      | gpt-6-sol  | 27/28 | 0   | 442          | 136.3      | 126.0      | 217.2 | 338.9 |
| h4.97l6lunaa | gpt-6-luna | 19/28 | 0   | 512          | 149.3      | 116.4      | 255.3 | 413.3 |
| h4.97l6lunab | gpt-6-luna | 17/28 | 0   | 550          | 142.0      | 113.1      | 252.5 | 381.6 |

- Bench wall: luna 512/550 s vs sol 442 s (97ga, same plan-97 pins) -> luna is 16-24 % SLOWER
  end to end; vs older sol 96k6a/96k7a (535/554 s) it is about equal.
- Per case: median luna 113-116 s vs sol 97ga 126 s (~8 % faster); paired per-case luna/sol
  median ratio 0.98.  The 30 % token-rate edge does not reach the bench: the tail (p90/max) sets the wall.
- PASS: 17-19/28 vs 26-27/28 (about -30 %).  10 cases sol PASS but luna FAIL in >= 1 iter:
  supply-chain-123, consulting-65, finbench-169, soc-19-1032, soc-11-9179, soc-17-2061,
  soc-17-2081, soc-13-1023, CIH-04, CIH-07.

VERDICT (user 2026-10-14T08:58Z): "not worth to trade 35% acurrancy for 30% latency".
gpt-6-sol stays the bench model (manifest baseline unchanged); gpt-6-luna lane kept, not used.

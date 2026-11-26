# Retro 100-142 -> fix backlog, ranked (plans 144-153)

Source: the owner files in this folder + 143.outcome.md, checked against
EAEval report/w7.141F.flags.md (anything 141F already DELETEd is dropped).
Ranking = value x feasibility; zero-bench items first. HARD RULE: never
trade accuracy for latency. TOKEN BUDGET: touched cases x1 only; at most
one full 161x1 for the whole series, and only in the last integrate gate.

Tags: MISS = missed fix, WIN = successful experiment never integrated,
CFG = config/flag/doc cleanup.

| rank | item | tag | bench | plan/owner |
|---|---|---|---|---|
| 1 | 141 latency goal NOT MET: ZF 109.5s vs w7z3 90.3s at the same call count (s/call 12.0 vs ~9). Run a same-hour paired control (w7z3 vs 141F HEAD) on the touched cases x1 to split endpoint drift from code. | MISS | touched x1 | 144 c00_wave CLOSED (144B MET, EAEval dc3e023c7e; 144C final gate U=1 PASS REGRESS 0, EAEval 7d91bab562 @87fa9b52) |
| 2 | bench-manifest hygiene: dead w5final PIN (l.28), 8KB/5KB pin-history comments -> fix.archive | CFG | 0 | 144 c00_wave CLOSED @caa16c11 (+ 144 C.2 re-pin @87fa9b52) |
| 3 | WSERVER_SOURCE_GROUNDING / WSERVER_WORKBOOK_SPEC: code default 0 (ssg wserver_leg.py l.1231/1251) but recipe w7_launch.sh:18 sets 1 -> flip the code default, keep the recipe line | WIN | 0 (default == benched recipe) | 150 cj06 CLOSED ssg 7c74abd |
| 4 | PRG_ASK_LABEL_COLS (123 A.2, knob): 64-65% pass when it fires vs 80-84% base -> fix or delete | MISS | touched x1 | 145 cj01 CLOSED KEEP (145B selection, not regression) @9a4210dd |
| 5 | 139 Z.1 baseline-compete_13: the only 139 flip with no rerun -> 1 x1 rerun | MISS | 1 case | 145 cj01 CLOSED (bc13 bypass-caused; C.2 formula guard @fa97837f, x1 PASS) @58219af9 |
| 6 | 140 precise-fallback on wide tables: 188/458 asks, +19s, 74.6% vs 82.5% pass -> fix the trigger | MISS | touched x1 | 146 cj02 CLOSED KEEP (146C selection: S={}, offp shows same gap 67.2% vs 80.9%; zero bench) @3e7a2c74 |
| 7 | PRG_ASK_NUM_REWRITE / TWIN_REWRITE (keep-on) with 0 hits -> show a hit or delete (hc3b check) | CFG | 0 | 146 cj02 CLOSED (146B 0 hits in 21 cohorts; numrw/twinrw code+flags deleted) @41be8449 |
| 8 | 130 HC3B_PIN guard refuses on EAEval main -> re-pin or retire with hc3b_cer.py; ssg prg mirror behind (agg-sql.jq) -> symlink like bin2md 89fed34; 126 F -> mark G4 FAIL | CFG | 0 | 146 cj02 CLOSED (146A ssg prg symlink c464489; HC3B_PIN re-pinned hc3b_cer@6e19dd7e4b, EAEval e75e8f32fa; 126 F/130 headers) @7b72c143 |
| 9 | zero-fire flags still keep-on: 118 B.1 rank SQL (PRG_ASK_RANK), 125 A.1 PRG_ASK_RAWPROJ + ctxcore reader -> hc3b check, delete if 0 hits | CFG | 0 | 145 cj01 CLOSED (RANK keyword branch deleted @5bf5406c; RAWPROJ kept, 6 hc3b fires @3667c7e6) |
| 10 | CTXCORE_141C: fold or delete; 117 latency credit -> re-attribute to joins in the ledger | CFG | 0 | 147 cj03 CLOSED (CTXCORE_141C deleted OA 5f4ddcb @635a270d; 117 credit -> joins @d49bb941) |
| 11 | bin/h4-off-rca.py removal (if still present), /workspace/.h4/h20 on boxes; 134 W7.1 fhb65 zero-call diagnosis | CFG/MISS | 0 | 148 cj04 CLOSED @59ec3d7b (h4-off-rca.py removed; 134 W7.1 EAEval 2339411abe) @88ac271e |
| 12 | 135 strict per-run "beat cloud" bar: write the final-gate assert (shared with 137) | MISS | 0 (assert on existing runs) | 149 cj05 CLOSED EAEval 0fadf689ff (w6_z137 --strict; w6final met=no) |
| 13 | inert prompt text: OA MATCH FORMAT (135 H.3), ssg B2.3 native-chart text -> delete if 141F left them | CFG | touched x1 if any prompt changes | 149 cj05 (OA) CLOSED OA c938e99bb2e (0 fires, deleted) / 150 cj06 (ssg) CLOSED @4cd78ef5 (census, no code; finding 20261101T050617Z-8640e6) B2.3 native-chart text NOT inert, 13 fires in w6final r1 (analyze-data_359, baseline-compete-fixed_26, collection-coverage_25/26/28/34, moonshot-basic_96/173, pdf-image-grounding_10, soylent-v1_479/504/576/817) -> kept; lives in cluster prg ask-shape.js l.776-788 chartRequested, handed to prg owner cj02 (141D/146; delete = prompt change, touched x1 on these 13) |
| 14 | OA ctxcore SKILL.md 8949B > 8KB budget; B2M_NOSPLIT, EVN_H105/H105A1/GOLD126V in c3ojs.py review; 132 W6 header DONE->NOT MET, 119 R -> ABORT; prg tests ask-check / ask-join-skip 400s timeouts | CFG | 0 | 151 cj08 CLOSED: OA 0a5149eb0b4 (SKILL.md 8180B, jest 34/34); EAEval b0142a0afce (EVN_H105/H105A1 readers removed, GOLD126V kept); bin2md cfad6d1 (B2M_NOSPLIT test-only note); cluster bfecc9a7 (132 W6 header NOT MET; 119 R ABORT verified); prg tests 91f22b6a+59b75c4b (SKIP!=FAIL, parallel warm; budget 400->600 s ruled: hotel 328 MB answer ~400 s alone; cj08 rc=0 411/433 s, asserts unchanged) |
| 15 | rebootstrap markers NOT-READY on cj00/cj07/helix; journald SystemMaxUse=500M in service-provision.sh | CFG | 0 | 152 cj09 CLOSED @1cc50306 (journald 500M 31/31, markers READY 31/31) |
| 16 | 137 assert gap vs cloud -> one final-gate script used by all plans' integrate phases | MISS | 0 | 153 cj10 CLOSED @d9ff5341 (EAEval b8a4081de4) |

## Rules for every plan 144-153
- Author with /org_plan as `.github/REPL/<NNN>.<slug>.org.txt`, with the
  Execution environment block + MEASURED snapshot from cluster.md SENSE.
- Last phase = integrate: tests green, fleet converge (0 DRIFT), push.
- Remove a flag in the same plan that measures it; bench env lives in a
  committed recipe; checkbox flips in the same commit as the result.
- Post `room -c wave post progress --wi plan/<NNN> "<sha>"` when written,
  then `room -c core plan <NNN>.org.txt` (--dry-run first) and /exec_plan
  in room core.
- Any bench: touched cases x1, paired against the same-hour control.
  The one optional full 161x1 is owned by 144 and runs after 145-153 land.

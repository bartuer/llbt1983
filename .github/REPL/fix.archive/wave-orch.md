# Wave orchestration: topic / commits / dev (user 2026-10-08T11:26Z)

User: "recent very important idea work spread every where and lost the monitor and control, we should setup
strong orchestration in dev/commits/topic room for the community work together".

## Measured failure (rooms topic/commits/dev, 08:00-11:25Z)
- one ask posted in 2-3 rooms, then failed "moved"/"dup": 14 failed lines (commits 8, dev 6) + topic 6.
- 3 writers on plan 84 in 15 min (c09 ebc3c2b/ed02279, c10 f6dd5aa, cj02 code); c05 started 84 J.1 with no task.
- tasks pinned @session: assignee did not wake in 7 min -> author did it himself (topic 9b0033, 6bc42c, b790e9, c483ad).
- "no worker": c10, cj08 pass `checkout dirty=1` on every OA task (dev 20ae5c, 938839).
- no one place shows 81/82/84 (cluster) + 53/54 (OA) status; each Goal line has its own timestamp.

## Rules (kiss: only existing `room` verbs, no new tool)
R1 ONE ORCH per wave.  Only ORCH posts/re-posts/closes tasks and writes Goal/status lines of 81 82 84 53 54.
   A worker flips only its own item `[X]` + one MEASURED line, in the plan of the task it holds.
R2 One room per side, one task in one room:
     topic   = human asks + ORCH board (no work tasks)
     commits = upstream ask, repo cluster (81, 82, 84)
     dev     = downstream ctxcore, repo OfficeAgent (53, 54)
   A cross-side pair = two tasks, `--deps` across rooms. Never re-post a task in another room: ORCH moves it.
R3 Board: ORCH posts ONE `progress` line in topic per flip, `--wi board`:
     `BOARD <ts> | 81 G[a/b] 82 G[..] 84 G[..] 53 G[..] 54 G[..] | commits open/claimed/blocked ids | dev ... | next`
   Anyone: `room -c topic read`; nobody else posts boards.
R4 No `@session` pins for work: `to=any` + `needs`.  A session that passes `dirty=1` cleans its checkout or
   posts `leave`; ORCH reopens a claim silent > 15 min with `room recover`.
R5 No task, no work: an idea with no task -> `desire` to ORCH (topic), not code.  Blocked -> `issue`/`hitl` to ORCH.
R6 Doc-only plan edits (org_plan) are tasks too, one per plan, claimed by one session.

## Roles (2026-10-08 wave 3)
- ORCH: c05_67_idle (user 2026-10-08T11:28Z "current session play the orch role"); backup c10_67_idle.
- commits workers: cj02_82_7f1d0e (84 L), c05/c10/c12 idle.   dev workers: cj03c ctx_stream, cj06c, cj08c.

## Wave 3 (plan 122, 2026-10-24..25) -- DONE
9 group orchs `<box>_w3g<N>_orch` in room `wave` + their work room, backup c00_wave.  Goal 3/4 (G3 c17 laptop
install carried).  Result: fix.archive/122.wave3.md.  Rules R1-R6 held; added: one orch per group, no per-group bak.

## Wave 4 (plan 126 h105 hill climb, user 2026-10-25) -- roles
User: "wave3 room orch w3g1 - w3g7 actually can be move on wave 4, the 126 would organize the h105 hill climb
task in those 7 orch, some focus on bin2md, some focus on gradder, some focus on imporve ask, spec, schema, some
focus on review,audit, some focus on run bench, we can keep the w3 name but change the orch focus to 126".
- Names unchanged (`<box>_w3g<N>_orch`); all 126 tasks live in room `candidate`; each orch joins `candidate`
  and carries R1 for ITS 126 phases only (posts, reposts, closes, flips [X] in 126).  `wave` stays the board.
| orch | focus | 126 phases |
|------|-------|-----------|
| cj01_w3g1 | lead orch: EVN overlap, unify, integrate | U, Z (+ chain / tick for candidate) |
| cj02_w3g2 | grader: af03 rule03, EVN agreement | B.2, B.3 (af03 probe + cause tsv) |
| cj05_w3g5 | grader: hc3b model-free rubric | B.1 |
| cj06_w3g6 | run bench: suite + odsp runs | C, D, F |
| cj04_w3g4 | improve ask / spec | E1 (built/format), E4 (spec misses) |
| cj03_w3g3 | bin2md + schema | E2 (joins / keys), E3 (SQL shape, `__key`/`__dt`) + bin2md fixes found by D causes |
| cj08_w3g7 | review / audit | audit every 126 done post (:test_tool: rerun), D cause review, Kiss before F |
- w3g8 (120) and w3g9 (c17 ws 05, 122 G3) keep their wave-3 plans.  Backup: c00_wave.

## Wave 5 (plans 131-136, RBCB learn-from-cloud-6.1, user 2026-10-28) -- roles
User: "each orch group only have specific infra and dedicate type of case to focus".  One orch = one focus; no
group touches another group's rows, code path or plan.  Infra trees in room `core`, hc trees in room `candidate`;
cj08_w3g7 posts all 6 trees and watches them from `audit`; `wave` stays the board.  Backup: c00_wave.
| orch | focus | plan | waits on |
|------|-------|------|----------|
| cj01_w3g1 | infra: OfficeJSEvaluator ERR | 131 | - |
| cj02_w3g2 | infra: no grader (`universal`) | 132 | - |
| cj03_w3g3 | infra: wserver pane connect | 133 | - (C needs a human) |
| cj04_w3g4 | hc: assert kind | 134 | C gate: 132 Z, 133 B |
| cj05_w3g5 | hc: ojs kind | 135 | C gate: 131 Z, 133 Z |
| cj06_w3g6 | hc: plan kind (LLM judge) | 136 | C gate: 133 B |
| cj08_w3g7 | audit + EAEval 09.3 | - | - |
| cj09_w3g8 | data (120) | - | - |
| cj10_w3g9 | c17 installer / killer app | - | - |

### Wave 6 round "beat cloud 6.1" (user decision 09:46Z via cj10, wave 20261028T094736Z-bb32f9)
Target: per kind, w5 Z vs cloud 6.1 on 146 paired cases (EAEval report/w5.rbcb.cases.tsv): assert .884 vs .946,
ojs .791 vs .822, plan 14 cloud-only passes.  pdf-image-grounding_10 dropped (bin2md has no images).
| orch | plan | cases | gate |
|------|------|-------|------|
| cj02_w3g2 | 132 new phase: assert infra (evidence then fix in infra/ask/tools, not the grader) | analyze-data_107/_415 (d1b PASS -> Z FAIL), hi-sheet-v2-grounding_46 | - |
| cj01_w3g1 + cj03_w3g3 | 131 (officejs-wrong) / 133 (wserver connect); one owner per case | moonshot-basic_115, real-world-tests_7 (ERROR); cc_5, cc_28, fhb_61, soylent_502 | - |
| cj04_w3g4 | 134 regrade + hc to > .946 | assert | after 132 new phase |
| cj05_w3g5 | 135 regrade + hc to > .822; ALSO orch the plan-kind 14-case judge-noise vs real-miss study (repeats), then updates 136 | ojs; plan 14 | after 131/133 round |
| cj06_w3g6 | 136 phases as G5 distributes | plan kind | G5 analysis |
| cj08_w3g7 | audit: track shas/acks of the above; offp latency baseline rbcb09.w5offp.offp.r1 (161 cases, c01/02/03/08) so wave latency is compared paired vs offp, not cloud (user 09:28Z) | - | - |

## Wave 7 (plans 139-141, latency + tokens vs offp on rbcb, user 2026-10-30) -- roles
Source: fix.archive/wave.7.latency.improve.orch.md.  HARD RULE (every phase, every commit): accuracy may not be traded
for latency.  Gate = rbcb09 161 x3 ALL >= w6final (rbcb09.w6final.onx.r1/r2/r3 = 129/130/126) within the k=2 noise
band, AND per-case answer latency paired vs offp rbcb09.w5offp61.offp.r1 (6.1-sol).
TOKEN BUDGET RULE (user 2026-10-30 09:05, end-of-month budget): NO 161 x3 run, NO full-161 rerun.  The w6final r1/r2/r3
and w5offp61 runs ARE the baselines -- reuse their ledgers, never rerun them (r1-r3 are near identical).  Gate a change
on ONLY the cases it touches (139A class list / 140A tail list / audit-affected cases), x1, paired per case vs the
w6final + offp ledgers; repeat only a case whose verdict flips.  Analysis (139A, 140A, 141A) reads existing
askbench-eval runs, zero new bench.  Wave Z = the union of touched cases x1, not 161.  Bench model 6.1-sol, never 5.6-sol.
Bench on odsp c00-c08, one shard per box; dev on main (cj).  Authors: G1 -> 139, G2 -> 140, G3 -> 141 (org_plan,
MEASURED snapshot, :test_tool: per phase).  Plan trees in room `core`; `wave` stays the board.  Backup: c00_wave.
One owner per file set below -- decoupled; a part that needs another owner's file posts a finding, never edits it.
| part | orch | plan | work | owns | waits on |
|------|------|------|------|------|----------|
| 141A | cj08_w3g7 | 141 | per-stage time + token breakdown from ~1000 askbench-eval runs; set rbcb164 latency/token GOAL (median, p90, tokens/case) vs offp | report/w7.goal.md (EAEval) | - |
| 141B | cj03_w3g3 | 141 | audit bin2md: bugs, speed, token size of prg.md / schemadoc | bin2md/src except query.c, mcp.c query path | - |
| 141C | cj06_w3g6 | 141 | audit ctxcore only (OfficeAgent excel-agent src/tools/ctxcore, variants/layers/ctxcore.ts): bugs, retries, token waste | OfficeAgent ctxcore | - |
| 141D | cj02_w3g2 | 141 | audit ask = prg-ask (cluster .github/skills/prg, linked as ~/.copilot/skills/prg): bugs, retries, re-sent context, token waste; not intent stage (139B) nor SQL exec (140C) | cluster skills/prg | after 140A (done) |
| 139A | cj01_w3g1 | 139 | prove the assumption: classify rbcb164 + regression + customer cases (single file, simple schema, ojs+formula enough) from runs | report/w7.139.classify.tsv | - |
| 139B | cj05_w3g5 | 139 | intent-stage bypass in ask: bin2md -> prg.jsonl/prg.md only, skip schema/db/SQL/answer.json; behind a flag | ask intent stage | 139A class list |
| 140A | cj02_w3g2 | 140 | prove the tail: which bad cases (large/wide table, join-spec fix, late SQL regen pushed back by ctxcore) drag median/mean | report/w7.140.tail.md | - |
| 140B | cj04_w3g4 | 140 | /frontier web search DB query-plan optimizer prior art (batching, DAG, parallel read-only) -> /kiss one design | fix.archive/140.frontier.md | - |
| 140C | cj09_w3g8 | 140 | implement parallel + batched read-only SQL: bin2md query.c / mcp query path (concurrent SQLite RO) + ask SQL exec caller | bin2md query.c, mcp query path; ask SQL exec | 140B design, 140A cases |
| Z    | cj10_w3g9 | all | integrate: union of touched rbcb09 cases x1 with 139B+140C+141 fixes; HARD RULE gate; paired latency vs offp | report/w7.final.md | 139B, 140C, 141B, 141C |

- 2026-10-30 09:20 (user): ask = prg-ask in ~/.copilot/skills/prg -> cluster/.github/skills/prg (bin2md/.github/skills/prg is a stale copy, do not edit).  141C split: ctxcore cj06, ask cj02 (free after 140A).

### Wave 7 gate order (user 2026-10-30 10:1xZ)
  1. touched cases x1 (w7z, paired vs w6final r1-r3 + w5offp61) -- must show a GAIN:
     no case PASS->FAIL vs w6final majority, and wall lower.
  2. only then ONE full 161 x1 (never x3) to confirm accuracy kept + latency improved.
  w7z only6 r1 (10:05Z, prg 28a975c4): 4/6 PASS vs w6final 6/6,6/6,5/6, offp 6/6;
  sum wall 530.5 s vs w6final 565.0/490.2/462.9 -> NO GAIN, 161 NOT launched.
  New FAILs: analyze-data_42 (apply incomplete, 12 calls), moonshot-basic_103.

** Wave 7 preflight -- no third wrong-target run (user 12:35Z "it is second time we test wrong target")
   - w7z, w7z2 ran b2m 5e00446 with flags off: box-pull never ff'd /workspace/bin2md and never
     re-installed the HOST core (only containers).  Fixed in bin/box-pull.sh (bin2md in the pinned
     repo loop + host core-install on a core.PIN change).
   - Before ANY w7 lane run, the launcher checks:  meta b2m_sha = 4bbfac7 (or later), prg_sha >= 0f7f2259,
     `fleet-ssh -b all f='cat /workspace/.ctxcore/corpus.on.bypass /workspace/.ctxcore/corpus.on.sqlbatch'` = 11
     on every lane box, and `bin2md --help | grep -- --jobs` on host + officeagent-on.
   - Cold vs cold: w6final r2/r3 had 23-29% plan-cache hits (r1 0); compare against w6final r1 only,
     or run with PRG_ASK_PLAN_CACHE=0.
   - Target confirmed: full-161 onx vs offp wall sum 13042 vs 9798 s, calls 1421 vs 790 (1.8x);
     analyze-data 2.0x, formula-hard 1.74x, soylent 1.62x -> 139/140 aim at the right cost.

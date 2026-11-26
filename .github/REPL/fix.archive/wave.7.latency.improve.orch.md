We have a very successful one week sprint with powerful orchestration
in room work on the hill climb task, reference latest change on (link
"/workspace/cluster/.github/REPL/postmortem.md" 1) and 
/workspace/cluster# find .github/REPL -mtime -7 -type f|grep org.txt
.github/REPL/136.llm.judge.w5.cbrb.hc.org.txt
.github/REPL/114.semantic_join.type_inference.augment.h20.org.txt
.github/REPL/137.wave6.beat.cloud.per.kind.org.txt
.github/REPL/115.data.clean.spec.fast,sql.design.org.txt
.github/REPL/120.keep.prg.cache.org.txt
.github/REPL/131.officejs.wrong.infra.fix.w5.org.txt
.github/REPL/109.adopt.agentic.rubric.org.txt
.github/REPL/134.rule.assert.w5.cbrb.hc.org.txt
.github/REPL/122.wave.3.org.txt
.github/REPL/138.Windows.Sign-in.notify.org.txt
.github/REPL/135.office.js.w5.cbrb.hc.org.txt
.github/REPL/126.h3b.af03.h19.h105.org.txt
.github/REPL/124.af03.grader.ask.ctxcore.org.txt
.github/REPL/110.h30c.agentic.rubric.hc.org.txt
.github/REPL/123.8pickup.G1.follow.up.org.txt
.github/REPL/116.composite.key.fanout.guard.org.txt
.github/REPL/132.no.gradder.infra.fix.w5.org.txt
.github/REPL/129.plugin.infra.for.killer.org.txt
.github/REPL/128.memory.killer.scenario.org.txt
.github/REPL/137.wave6.beat.cloud61.assert.ojs.org.txt
.github/REPL/127.disk.space.org.txt
.github/REPL/133.wserver.connect.infra.fix.w5.org.txt
.github/REPL/121.af03.ask.candidate.climb.org.txt
.github/REPL/113.wasting.fix.org.txt
.github/REPL/130.cacl.engine.recalibration.model.free.rubric.org.txt
.github/REPL/58.service.repair.org.txt
.github/REPL/125.hc3b.climb.2.org.txt
.github/REPL/117.spec.hill.climb.org.txt
.github/REPL/112.h20.split.semantic.join.org.txt
.github/REPL/118.hc3b.ask.ctxcore.climb.org.txt
.github/REPL/119.spec.ask.query.audit.org.txt
.github/REPL/111.h110.34.case.review.org.txt
/workspace/cluster# find .github/REPL -mtime -7 -type f|grep org.txt|wc -l
32

we almost win in any hill climb task of af03, hc3b, h19, h117wide, rbcb164,
verify by 'cli eval --ls', now it is time to assign new org plan to 10
orchestrator  in the room wave, to step back, audit, retrospect and
explore new space:

### 139.bypass.sql.query.in.ask.org.txt 
the assumption like, large amount of regression bench and customer
bench has target single file, simple schema, officejs and formula can
do very well scenario, that means full ask + ctxcore pipeline help but
in most case, it is overkill.

if we can proof the assumption, then we need a decision making step in
intent step of ask, only parse by bin2md -> prg.jsonl, prg.md actually
enough for complete the task, schema discover, setup db, generate sql,
get answer.json and commits is unnecessary and just waste time, that
is why it is very hard to beat offp in latency.


### 140.parallel.batch.sql.query.org.txt
even 139 can save lots rbcb case sql generation and query time, but
there is case which ask full stage will win, we need sql, but we hope
the sql is correct, if we try some query but find we need regenerate
the sql very late, like push back by ctxcore, than it waste the most
part of time and token, proof the assumption: several very bad case
actually dramatically drag onx median latency, maybe due to large
table, wide table, complicated schema and join spec need fix. So can
we push in another direction: we parallel and batch (for those
dependencies) sql queries. Leverage our lightening tool bin2md, which support
concurrency read only SQLite db query.

use /frontier search in general database SQL plan optimiser by web
search first, not invent the wheel again, but /kiss the best feasible
and high efficient work

### 141.audit.ask.ctxcore.bin2md.org.txt
when we before the 139 and 140 work, maybe we need a massive audit
review on current implement, find potential bugs, fix them, clean the
code base toward the final goal: speed up and save token. And the most
important work is from our almost 1000 bench in
/workspace/askbench-eval, can we have a reasonable goal for our speed
up and save token on rbcb 164 bench? we can push hard, but a
reasonable goal maybe make the push further

### HARD RULE

But remember in all above org plan, any change need ensure the
accuracy gain we already achieve will not trade by latency gain, the
goal is clear: beat offp on rbcb on both accuracy and latency.

start /org_plan work on G1, G2, G3 of wave room immediately, and maybe
split the plan into 9 decoupled, isolate part. (in wave room, we have
9 orch) leverage the full capacity of whole cluster to run, reference
successful wave org sample like (link
"/workspace/cluster/.github/REPL/fix.archive/wave-orch.md" 6151) to
begin the wave 7
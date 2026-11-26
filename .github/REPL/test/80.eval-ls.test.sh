#!/usr/bin/env bash
# 80 A.2: eval-ls lists (+ impl/grade/data for wserver) a prg iter (numbers unchanged) and a wserver iter (2 shards, env/arm/set/boxes).
set -euo pipefail
H=$(cd "$(dirname "$0")/../../.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/gold.x.r1/shard.1" "$T/cihc.24.z.on.r1/shard.1" "$T/cihc.24.z.on.r1/shard.2"
echo '{"iter":"gold.x.r1","arm":"agent","source":"/x/gold250.jsonl","started_utc":"2026-10-01T00:00:00Z","prg_sha":"aaaaaaa","grade_sha":"bbbbbbb"}' > "$T/gold.x.r1/meta.json"
printf '%s\n' '{"case":"c1","q":1,"verdict":"PASS","box":"cj01"}' '{"case":"c1","q":2,"verdict":"FAIL","box":"cj01"}' \
  '{"case":"c2","q":1,"verdict":"ERROR","box":"cj01"}' > "$T/gold.x.r1/shard.1/ledger.jsonl"
echo '{"iter":"cihc.24.z.on.r1","env":"wserver","arm":"on","set":"cihc.24","started_utc":"2026-10-02T00:00:00Z","boxes":["cj02","cj03"]}' > "$T/cihc.24.z.on.r1/meta.json"
echo '{"case":"k1","q":1,"verdict":"PASS","box":"cj02","scen":"s","lane":"on","tok":1}' > "$T/cihc.24.z.on.r1/shard.1/ledger.jsonl"
echo '{"case":"k2","q":1,"verdict":"PASS","box":"cj03","scen":"s","lane":"on","tok":1}' > "$T/cihc.24.z.on.r1/shard.2/ledger.jsonl"
o=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py"); echo "$o"
fail=0; ck(){ if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
ck "2 rows"           '[ "$(echo "$o" | wc -l)" = 3 ]'
ck "prg row numbers"  'echo "$o" | grep -Eq "gold\.x\.r1 +prg +agent +- +gold250 +1/3 +33\.3 +1 +- +prg:aaaaaaa +bbbbbbb$"'
ck "wserver row"      'echo "$o" | grep -Eq "cihc\.24\.z\.on\.r1 +wserver +on +[^ ]+ +cihc\.24 +2/2 +100\.0 +0 .* cj02,cj03$"'
w=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" --env wserver)
ck "--env wserver"    '[ "$(echo "$w" | wc -l)" = 2 ] && echo "$w" | grep -q cihc.24.z.on.r1'
p=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" --env prg 'gold*')
ck "--env prg + glob" '[ "$(echo "$p" | wc -l)" = 2 ] && echo "$p" | grep -q gold.x.r1'
rm "$T/cihc.24.z.on.r1/meta.json"; echo '{"env":"wserver","arm":"on","set":"cihc.24"}' > "$T/cihc.24.z.on.r1/meta.json"
b=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 'cihc*')
ck "boxes from ledger" 'echo "$b" | grep -q "cj02,cj03$"'
# impl = OA sha for wserver (ctxcore), grade = evn grader name, cases = cd_sha or -, run = <box>:<dir> raw run path (ssg-sim; graded rows are askbench-eval)
echo '{"env":"wserver","arm":"on","set":"cihc.24","oa_sha":"a908993xx","prg_sha":"77f3caf","source":"/workspace/.cihc79/on-r1.jsonl@cj05"}' > "$T/cihc.24.z.on.r1/meta.json"
mkdir -p "$T/cihc.24.z.on.r1/evn"; echo '[{"grader":{"name":"cihc-bench"}}]' > "$T/cihc.24.z.on.r1/evn/x_kusto.json"
d=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 'cihc*')
ck "wserver impl/grade/data" 'echo "$d" | grep -Eq " OA:a908993 +cihc-bench +- +cj05:/workspace/\.cihc79$"'
echo '{"env":"wserver","arm":"onx","set":"cihc.24","oa_sha":"fc3344fxx","al_sha":"13db4021f","cd_sha":"98d61b8d62"}' > "$T/cihc.24.z.on.r1/meta.json"
c=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 'cihc*' 2>&1)
ck "cases col + run from ledger" 'echo "$c" | grep -Eq " AL:13db4021f +CD:98d61b8d62 +cj02,cj03$"'
# orch 090110Z-2e04fa: warn when the askbench-eval clone is behind origin (stale numbers); quiet when current
O=$(mktemp -d); git init -q --bare -b main "$O/o.git"; git -C "$T" init -q -b main 2>/dev/null; git -C "$T" add -A
git -C "$T" -c user.email=t@t -c user.name=t commit -qm a; git -C "$T" remote add origin "$O/o.git"; git -C "$T" push -q -u origin main 2>/dev/null
w0=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 2>&1 >/dev/null)
git clone -q "$O/o.git" "$O/w" 2>/dev/null; git -C "$O/w" -c user.email=t@t -c user.name=t commit -q --allow-empty -m b; git -C "$O/w" push -q 2>/dev/null
w1=$(ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 2>&1 >/dev/null)
ck "behind-origin warning" '! echo "$w0" | grep -q "behind" && echo "$w1" | grep -q "STALE: .* 1 behind"'
rm -rf "$O"
# 53/R.9: meta n_expected/status/runs[] (ssg 0f0a4ed) -> st column; partial never looks complete
echo '{"env":"wserver","arm":"onx","set":"cihc.24","n_expected":5,"status":"partial","runs":["/workspace/ssg-sim/pair_q_1@cj09"]}' > "$T/cihc.24.z.on.r1/meta.json"
q=$(EVAL_LS_NOFETCH=1 ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 'cihc*' 2>&1)
ck "st=part + runs[]" 'echo "$q" | grep -Eq " 2/2<5 +100\.0 +0 part " && echo "$q" | grep -q "cj09:/workspace/ssg-sim/pair_q_1"'
echo '{"env":"wserver","arm":"onx","set":"cihc.24","n_expected":2,"status":"complete"}' > "$T/cihc.24.z.on.r1/meta.json"
q=$(EVAL_LS_NOFETCH=1 ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" 'cihc*' 2>&1)
ck "st=ok complete" 'echo "$q" | grep -Eq " 2/2 +100\.0 +0 ok " && ! echo "$q" | grep -q "st=part"'
# 53/S.5: --fails / --md = session_dir per FAIL/ERROR row (session.json, else response.json aserver + arm root)
echo '{"case":"k3","q":1,"verdict":"FAIL","box":"cj03","run":"/workspace/ssg-sim/pair_q_1@cj03"}' >> "$T/cihc.24.z.on.r1/shard.2/ledger.jsonl"
echo '{"case":"S1/k4","q":1,"verdict":"ERROR","box":"cj02"}' >> "$T/cihc.24.z.on.r1/shard.1/ledger.jsonl"
D="$T/cihc.debug/24.z.on.r1"; mkdir -p "$D/k3/prg/files-1/ask/9/officejs" "$D/S1__k4"
echo '{"box":"cj03","session_dir":"/root/.officeagent-on/copilot/session-state/sid3"}' > "$D/k3/session.json"
touch "$D/k3/prg/files-1/ask/9/01.sql" "$D/k3/prg/files-1/ask/9/officejs/w-000.js"
echo '{"ssg_sim":{"traces":{"aserver":["sid4"]}}}' > "$D/S1__k4/x.response.json"
f=$(EVAL_LS_NOFETCH=1 ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" --fails 'cihc*' 2>&1); echo "$f"
ck "--fails session_dir" 'echo "$f" | grep -Eq "k3 +FAIL +cj03 +1 +1 +1  cj03:/root/.officeagent-on/copilot/session-state/sid3$" && echo "$f" | grep -Eq "S1/k4 +ERROR +cj02 .*cj02:/root/.officeagent-on/copilot/session-state/sid4$" && [ "$(echo "$f" | grep -c "PASS")" = 0 ]'
m=$(EVAL_LS_NOFETCH=1 ASKBENCH_EVAL=$T python3 "$H/bin/eval-ls.py" --md)
ck "--md sessions.md" 'echo "$m" | grep -q "rows: \*\*2\*\*" && echo "$m" | grep -q "| \`cj03:/root/.officeagent-on/copilot/session-state/sid3\` | \[dir\](24.z.on.r1/k3/) |"'
[ $fail = 0 ] && echo "PASS 80.eval-ls" || { echo "FAIL 80.eval-ls"; exit 1; }

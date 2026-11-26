#!/usr/bin/env bash
# 58 (topic f7f563): `cli eval --once` + `cli eval --ls --live` show the bench box's ledger pass/total
# without a git pull.  Offline: a fake `ssh` runs the remote command locally against a fixture
# "bench box" askbench-eval; the local clone is stale (no such iter).  Asserts: same pass/total as
# the box ledger, ledger rides the existing per-shard ssh call (no extra call), mux opts kept,
# /tmp cache fallback when ssh dies.
set -euo pipefail
H=$(cd "$(dirname "$0")/../../.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
B=$T/box; mkdir -p "$B/z9.onx.r1/shard.1" "$T/local/old.r1/shard.1" "$T/bin"
echo '{"iter":"z9.onx.r1","env":"wserver","arm":"onx","set":"h4","started_utc":"2026-10-10T06:00:00Z"}' > "$B/z9.onx.r1/meta.json"
printf '%s\n' '{"schema":1,"ts":"2026-10-10T06:00:00Z","iter":"z9.onx.r1","shard":1,"box":"bx","seq":1,"event":"start","total":4}' \
  '{"schema":1,"ts":"2026-10-10T06:01:00Z","iter":"z9.onx.r1","shard":1,"box":"bx","seq":2,"event":"question","case":"a","qid":"q1","verdict":"PASS","calls":2}' \
  > "$B/z9.onx.r1/shard.1/progress.jsonl"
printf '%s\n' '{"iter":"z9.onx.r1","case":"a","q":"q1","verdict":"PASS","recall":1.0,"run":"/w/pair_z9_1@bx"}' \
  '{"iter":"z9.onx.r1","case":"b","q":"q1","verdict":"FAIL","recall":0.5,"why_class":"wrong_range","run":"/w/pair_z9_1@bx"}' \
  '{"iter":"z9.onx.r1","case":"c","q":"q1","verdict":"PASS","recall":1.0,"run":"/w/pair_z9_1@bx"}' > "$B/z9.onx.r1/shard.1/ledger.jsonl"
echo '{"iter":"old.r1"}' > "$T/local/old.r1/meta.json"; echo '{"case":"x","q":1,"verdict":"PASS"}' > "$T/local/old.r1/shard.1/ledger.jsonl"
cat > "$T/bin/ssh" <<SH
#!/usr/bin/env bash
echo "\$*" | tr "\\n" " " >> "$T/ssh.log"; echo >> "$T/ssh.log"; [ -e "$T/ssh.down" ] && exit 255
while [ "\$1" = -o ]; do shift 2; done; shift   # drop -o opts + host
ASKBENCH_EVAL=$B exec bash -c "\$1"
SH
chmod +x "$T/bin/ssh"
export PATH="$T/bin:$PATH" EVAL_WATCH_BOXES=bx ASKBENCH_EVAL=$T/local EVAL_WATCH_CACHE=$T/cache EVAL_LS_NOFETCH=1
fail=0; ck(){ if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
o=$(python3 "$H/bin/fleet.py" eval-watch live --once); echo "$o"
ck "--once = shard table + curves only (f25e76: no ledger section, no run rows)" '! echo "$o" | grep -Eq "^-- ledger|^    run |2/3 PASS" && echo "$o" | grep -q z9.onx.r1'
ck "ssh calls: 2 discover + 1 per shard (ledger rides it)" '[ "$(wc -l < "$T/ssh.log")" = 3 ]'
ck "every call on the mux" '[ "$(grep -c "ControlPath=/tmp/ew-mux-%C" "$T/ssh.log")" = 3 ]'
ck "cached under EVAL_WATCH_CACHE" '[ "$(wc -l < "$T/cache/bxwsl/z9.onx.r1/shard.1/ledger.jsonl")" = 3 ]'
# fallback: transport dies after discovery -> cached ledger, same numbers
f=$(python3 - "$H/bin/fleet.py" "$B" <<'PY'
import sys, importlib.util
s = importlib.util.spec_from_file_location("f", sys.argv[1]); m = importlib.util.module_from_spec(s); sys.argv[1:] = sys.argv[1:]; s.loader.exec_module(m)
v = m.EvalView(None); m._ew_ledger(v, f"bxwsl:{sys.argv[2]}/z9.onx.r1/shard.1/progress.jsonl", None); print("\n".join(v.grades()))
PY
); echo "$f"
ck "ssh down -> /tmp cache" 'echo "$f" | grep -q "z9.onx.r1 2/3 PASS"'
l0=$(python3 "$H/bin/eval-ls.py" 2>/dev/null)
l=$(python3 "$H/bin/eval-ls.py" --live 2>/dev/null); echo "$l"
ck "eval-ls stale clone lacks iter" '! echo "$l0" | grep -q z9.onx.r1'
ck "eval-ls --live = box ledger" 'echo "$l" | grep -Eq "z9\.onx\.r1 +wserver +onx +h4 +2/3 +66\.7" && echo "$l" | grep -q old.r1'
fl=$(python3 "$H/bin/eval-ls.py" --live --fails 'z9*' 2>/dev/null)
ck "eval-ls --live --fails" 'echo "$fl" | grep -Eq "z9\.onx\.r1 +b +FAIL"'
touch "$T/ssh.down"; d=$(python3 "$H/bin/eval-ls.py" --live 2>/dev/null)
ck "eval-ls --live, ssh down -> local" 'echo "$d" | grep -q old.r1 && ! echo "$d" | grep -q z9.onx.r1'
[ $fail = 0 ] && echo "PASS 58.eval-ledger" || { echo "FAIL 58.eval-ledger"; exit 1; }

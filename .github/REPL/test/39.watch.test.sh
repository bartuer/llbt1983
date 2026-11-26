#!/usr/bin/env bash
# 39.watch.test.sh -- :test_tool: for plan 39 A.3 (orch-collect.py --watch).
# Driver = this shell; target = <box> over ssh (or `local`).  The collector is
# ALWAYS shipped on stdin (39-D2), so the target's checkout HEAD is irrelevant.
#   a  `ssh box python3 - --watch < bin/orch-collect.py | head -1` is a snap
#      whose doc validates against bin/sessions.schema.json (jsonschema is
#      test-only, on the DRIVER), and the remote watcher exits on EPIPE.
#   b  scratch session (ORCH_STATE_GLOBS override, fake pid whose cmdline has
#      "copilot"): append assistant.turn_end -> snap with WAIT within 2s;
#      append tool.execution_start -> BUSY within 2s.
#   c  kill the fake pid -> DEAD within 2s.
#   d  60s idle after that: exactly 0 snap lines, 4 hb lines.
#   e  cost: a second watcher on the REAL session-state, CPU after 60s < 0.6s
#      (utime+stime from /proc, not `ps -o cputime`: that has 1s resolution).
# Waits are event waits (tail -f | grep -m1 under timeout), not sleep+poll;
# only (d)/(e) sleep, because "60s of nothing" is the thing being measured.
# Usage: .github/REPL/39.watch.test.sh [box ...]    default: c01 cj07
set -uo pipefail
cd "$(dirname "$0")/../../.."
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=20 -o ControlMaster=no -o ControlPath=none)
SCHEMA=bin/sessions.schema.json COL=bin/orch-collect.py
F=0
boxes=("$@"); [ ${#boxes[@]} -gt 0 ] || boxes=(c01 cj07)

on() { if [ "$1" = local ]; then shift; bash -c "$*"; else local b=$1; shift; "${SSH[@]}" "${b}wsl" "$@"; fi; }

# Remote half of b..e.  $1 = base64 of orch-collect.py.  Prints PASS/FAIL rows.
REMOTE=$(cat <<'EOS'
set -uo pipefail
FP= W1= W2=; W=$(mktemp -d /tmp/39watch.XXXX); trap 'kill $FP $W1 $W2 2>/dev/null; rm -rf "$W"' EXIT
echo "$1" | base64 -d > "$W/c.py"
ok() { echo "PASS $*"; }; no() { echo "FAIL $*"; }
S="$W/state"; U=00000000-0000-4000-8000-000000000039; D="$S/$U"; mkdir -p "$D" "$W/lp"
bash -c 'exec -a copilot-fake-39 sleep 600' & FP=$!
now=$(date -u +%FT%T.000Z)
printf '{"type":"session.start","timestamp":"%s","data":{"startTime":"%s","selectedModel":"fake","context":{"cwd":"/tmp"}}}\n{"type":"user.message","timestamp":"%s","data":{}}\n' "$now" "$now" "$now" > "$D/events.jsonl"
echo "name: fake-39" > "$D/workspace.yaml"; touch "$D/inuse.$FP.lock"
export ORCH_STATE_GLOBS="$S" L_PROMPT_DIR="$W/lp" ORCH_INDEX="$W/idx.json"
python3 -u - --watch < "$W/c.py" > "$W/o1" 2>"$W/e1" & W1=$!
# real-state watcher for (e): real globs + real L-server dir, index kept private
( unset ORCH_STATE_GLOBS L_PROMPT_DIR; ORCH_INDEX="$W/idx2.json"; cp /run/orch/lserver-index.json "$W/idx2.json" 2>/dev/null
  exec python3 -u - --watch < "$W/c.py" > "$W/o2" 2>"$W/e2" ) & W2=$!
await() {  # await <file> <regex> <secs> -> 0 when a NEW line matching arrives
  # grep reads a process substitution, NOT a pipe: under pipefail, tail's
  # SIGPIPE after grep -m1 would turn every match into a failure.
  local n; n=$(wc -l < "$1"); grep -q -m1 -E "$2" < <(timeout "$3" tail -n +"$((n+1))" -f "$1" 2>/dev/null); }
grep -q -m1 '"t":"snap"' < <(timeout 10 tail -f "$W/o1") || { no "b first snap never came: $(head -c300 "$W/e1")"; exit; }
grep -q '"state":"BUSY"' "$W/o1" && ok "b0 initial row BUSY (last=user.message)" || no "b0 initial: $(tail -c 300 "$W/o1")"
ev() { printf '{"type":"%s","timestamp":"%s","data":%s}\n' "$1" "$(date -u +%FT%T.000Z)" "$2" >> "$D/events.jsonl"; }
t=$(date +%s.%N); ( sleep 0.05; ev assistant.turn_end '{}' ) &
await "$W/o1" '"state":"WAIT"' 2 && ok "b WAIT snap in $(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)s" || no "b no WAIT snap within 2s"
t=$(date +%s.%N); ( sleep 0.05; ev tool.execution_start '{"toolName":"bash","toolCallId":"x1"}' ) &
await "$W/o1" '"state":"BUSY"' 2 && ok "b BUSY snap in $(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)s" || no "b no BUSY snap within 2s"
# partial line held back: half a line must not change the row, completing it must
printf '{"type":"assistant.turn_end","timest' >> "$D/events.jsonl"
await "$W/o1" '"state":"WAIT"' 2 && no "b partial line was folded" || ok "b partial line held back (no WAIT for 2s)"
printf 'amp":"x","data":{}}\n' >> "$D/events.jsonl"
await "$W/o1" '"state":"WAIT"' 2 && ok "b completed line folded -> WAIT" || no "b completed line not folded"
t=$(date +%s.%N); ( sleep 0.05; kill $FP ) &
await "$W/o1" '"state":"DEAD"' 2 && ok "c DEAD snap in $(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)s" || no "c no DEAD within 2s"
n0=$(wc -l < "$W/o1"); c0=$(awk '{print $14+$15}' /proc/$W2/stat)
sleep 62
new=$(tail -n +"$((n0+1))" "$W/o1"); s=$(grep -c '"t":"snap"' <<<"$new"); h=$(grep -c '"t":"hb"' <<<"$new")
[ "$s" = 0 ] && [ "$h" = 4 ] && ok "d 62s idle: snap=$s hb=$h" || no "d 62s idle: snap=$s hb=$h (want 0/4)"
tk=$(getconf CLK_TCK); c1=$(awk '{print $14+$15}' /proc/$W2/stat)
tot=$(echo "scale=2; $c1/$tk" | bc); ss=$(echo "scale=2; ($c1-$c0)/$tk" | bc)
nl=$(ls /root/.copilot/session-state/*/inuse.*.lock /home/*/.copilot/session-state/*/inuse.*.lock 2>/dev/null | wc -l)
mb=$(du -cm /root/.copilot/session-state/*/events.jsonl /home/*/.copilot/session-state/*/events.jsonl 2>/dev/null | tail -1 | cut -f1)
snaps=$(grep -c '"t":"snap"' "$W/o2")
[ "$(echo "$tot < 0.6" | bc)" = 1 ] && ok "e real watcher cpu=${tot}s total (steady 62s=${ss}s) locks=$nl events=${mb}MB snaps=$snaps" \
  || no "e real watcher cpu=${tot}s total (steady 62s=${ss}s) locks=$nl events=${mb}MB snaps=$snaps (want <0.6s)"
head -1 "$W/o2" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["t"]=="snap"; print("PASS e2 real watcher first line is a snap,", len(d["doc"]["sessions"]), "rows")' || no "e2 real first line"
EOS
)

B64=$(base64 -w0 "$COL")
for b in "${boxes[@]}"; do
  echo "== $b"
  # ---- a: the real transport, real state, EPIPE exit --------------------
  line=$(on "$b" "python3 - --watch" < "$COL" | head -1)
  if printf '%s' "$line" | python3 -c '
import json,sys,jsonschema
l=json.load(sys.stdin); assert l["t"]=="snap", l["t"]
jsonschema.validate(l["doc"], json.load(open(sys.argv[1])))
print("PASS a", sys.argv[2], "snap host=%s rows=%d schema-valid" % (l["host"], len(l["doc"]["sessions"])))' "$SCHEMA" "$b"
  then :; else echo "FAIL a $b first line not a valid snap: ${line:0:200}"; F=1; fi
  # head exited after line 1; the watcher dies on its NEXT write (hb <=15s)
  left=$(on "$b" 'for i in $(seq 20); do pgrep -f "^python3 - --watch$" >/dev/null || { echo 0; exit; }; sleep 1; done; pgrep -fc "^python3 - --watch$"')
  [ "$left" = 0 ] && echo "PASS a $b remote watcher exited on EPIPE" || { echo "FAIL a $b $left watcher(s) left running"; F=1; }
  # ---- b..e -------------------------------------------------------------
  out=$(on "$b" "bash -s -- $B64" <<<"$REMOTE" 2>&1)
  printf '%s\n' "$out" | sed "s/^\(PASS\|FAIL\) \([a-e][0-9]*\) /\1 \2 $b /"
  grep -q '^FAIL' <<<"$out" && F=1
  grep -q '^PASS d' <<<"$out" || F=1
done
[ $F = 0 ] && echo "GREEN 39/A ${boxes[*]}" || echo "RED 39/A"
exit $F

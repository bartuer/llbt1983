#!/usr/bin/env bash
# 39.top.test.sh -- :test_tool: for plan 39 B.2 (bin/fleet-top.py viewer).
# Driver = this shell; targets over ssh.  The collector is shipped on stdin by
# the viewer itself (39-D2), so target HEADs do not matter.
#   a  `fleet-top.py --json -b c00,c01,c05` = exactly 3 keys, each doc valid
#      against bin/sessions.schema.json (jsonschema: driver-side, test-only)
#      or {"down": why}.
#   b  same run + a deliberately bad alias: the bad key is {"down":...} and
#      the 3 real boxes still return docs (DOWN does not block the others).
#      CONTROL for the negative: the real boxes in the SAME run are valid.
#   c  fake live lock on c05 (`sleep 300` renamed copilot-*, in a scratch
#      state dir APPENDED to the real globs -- the real session-state is never
#      written): its row appears on the viewer's --stream within 2s; `kill`
#      -> DEAD within 2s.  Latency is measured from the write into a
#      persistent ssh control shell (no ssh setup in the number), so it is an
#      upper bound on change -> viewer.
#   g1 (39 G1.3, `39.top.test.sh g1`, local only, no ssh): a fake events.jsonl
#      whose last NON-EMPTY assistant.message is known -> one-shot -p row has
#      that last_msg (<=160, a JWT scrubbed, a later tool-only "" message
#      does not blank it, user prompt text never appears), doc still valid;
#      a stub room dir (ROOM_HUBS=<this box>, ROOM_DIR=scratch) -> `room.sh
#      last` = one row per sender with its latest progress/done/hitl, a later
#      finding/ack ignored, and -c narrows to one channel.
# Waits are event waits on the viewer's stream (grep -m1 under timeout).
# Usage: .github/REPL/39.top.test.sh [c-box]     default c05
#        COLLECTOR=path  collector to ship (default bin/orch-collect.py)
set -uo pipefail
cd "$(dirname "$0")/../../.."
if [ "${1:-}" = g1 ]; then
  F=0; ok() { echo "PASS $*"; }; no() { echo "FAIL $*"; F=1; }
  W=$(mktemp -d); trap 'kill $SP 2>/dev/null; rm -rf "$W"' EXIT
  U=00000000-0000-4000-8000-0000000039f1; D=$W/state/$U; mkdir -p "$D"
  # JWT-shaped, assembled at runtime so no literal token sits in git (push scan).
  JWT="ey""J$(printf 'A%.0s' $(seq 24)).ey""J$(printf 'B%.0s' $(seq 24)).sig"
  LONG=$(printf 'x%.0s' $(seq 300))
  python3 - "$D/events.jsonl" "$JWT" "$LONG" <<'PY'
import json, sys
p, jwt, long = sys.argv[1:]
ev = [("session.start", {"startTime": "2026-09-27T05:00:00.000Z", "context": {"cwd": "/tmp"}}),
      ("user.message", {"content": "PROMPT-SECRET-g1 do not show"}),
      ("assistant.message", {"content": "first answer"}),
      ("assistant.message", {"content": f"final g1 answer token {jwt} tail {long}"}),
      ("assistant.message", {"content": "", "toolRequests": [{"name": "bash"}]}),
      ("assistant.turn_end", {})]
open(p, "w").writelines(json.dumps({"type": t, "timestamp": "2026-09-27T05:00:01.000Z", "data": d}) + "\n" for t, d in ev)
PY
  bash -c 'exec -a copilot-fake-g1 sleep 600' & SP=$!; touch "$D/inuse.$SP.lock"
  ORCH_STATE_GLOBS=$W/state ORCH_OUT=$W/s.json ORCH_INDEX=$W/none.json python3 bin/orch-collect.py -p > "$W/p.json" 2>"$W/p.err"
  python3 - "$W/p.json" "$U" "$JWT" <<'PY' && ok "g1 last_msg: last non-empty text, <=160, JWT scrubbed, no prompt, schema-valid" || no "g1 last_msg: $(head -c 300 "$W/p.err")"
import json, sys, jsonschema
doc, u, jwt = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
jsonschema.validate(doc, json.load(open("bin/sessions.schema.json")))
r = [s for s in doc["sessions"] if s["uuid"] == u]
assert len(r) == 1, r
m = r[0]["last_msg"]; print("   last_msg =", m[:70] + "...", len(m))
assert m.startswith("final g1 answer token [redacted]") and len(m) == 160, m
assert jwt not in json.dumps(doc) and "PROMPT-SECRET-g1" not in json.dumps(doc)
PY
  # ---- room.sh last on a stub room (local hub, scratch dir) -------------
  export ROOM_HUBS=$(python3 -c 'import sys;sys.path.insert(0,"bin");import room;print(room.me_box())')wsl ROOM_DIR=$W/room
  mkdir -p "$ROOM_DIR"
  python3 - "$ROOM_DIR" <<'PY'
import json, sys
d = sys.argv[1]
def w(chan, *rows):
    open(f"{d}/{chan}.jsonl", "w").writelines(json.dumps(dict(zip(("ts", "from", "kind", "wi", "body"), r))) + "\n" for r in rows)
w("ga", ("2026-09-27T05:00:01Z", "sA", "progress", "39/D", "a prog"),
         ("2026-09-27T05:00:03Z", "sA", "done", "39/D", "a done"),
         ("2026-09-27T05:00:04Z", "sA", "finding", "39/D", "a finding ignored"),
         ("2026-09-27T05:00:02Z", "sB", "hitl", None, "b asks?"))
w("gb", ("2026-09-27T05:00:05Z", "sB", "progress", "39/E", "b prog in gb"),
         ("2026-09-27T05:00:06Z", "sC", "ack", None, "ack only -> no row"))
PY
  bin/room.sh last > "$W/l.all" 2>"$W/l.err"; bin/room.sh -c ga last > "$W/l.ga" 2>>"$W/l.err"
  sed 's/^/   /' "$W/l.all"
  python3 - "$W/l.all" "$W/l.ga" <<'PY' && ok "g1 room.sh last: 1 row/sender, latest of progress|done|hitl across channels; -c narrows" || no "g1 room.sh last: $(head -c 300 "$W/l.err")"
import json, sys
a = {r["from"]: r for r in map(json.loads, open(sys.argv[1]))}
g = {r["from"]: r for r in map(json.loads, open(sys.argv[2]))}
assert sorted(a) == ["sA", "sB"], a
assert (a["sA"]["kind"], a["sA"]["wi"], a["sA"]["chan"]) == ("done", "39/D", "ga"), a["sA"]
assert (a["sB"]["kind"], a["sB"]["wi"], a["sB"]["chan"]) == ("progress", "39/E", "gb"), a["sB"]
assert g["sB"]["kind"] == "hitl" and g["sB"]["chan"] == "ga", g
PY
  [ $F = 0 ] && echo "ALL PASS" || { echo "SOME FAIL"; exit 1; }
  exit 0
fi
FB=${1:-c05}
COL=${COLLECTOR:-bin/orch-collect.py}
TOP=(python3 bin/fleet-top.py --collector "$COL")
F=0; ok() { echo "PASS $*"; }; no() { echo "FAIL $*"; F=1; }
W=$(mktemp -d); VP= CP=
cleanup() { [ -n "$VP" ] && kill "$VP" 2>/dev/null; [ -n "$CP" ] && { echo 'kill $FP 2>/dev/null; rm -rf "$S"; exit' >&"${CTL[1]}"; wait "$CP"; }; rm -rf "$W"; }
trap cleanup EXIT
grep -q -- '--watch' "$COL" || { no "0 $COL has no --watch (39/A not landed)"; exit 1; }

check() {  # check <json-file> <want-keys-csv> <want-down-csv>
  python3 - "$1" "$2" "$3" <<'PY'
import json, sys, jsonschema
m = json.load(open(sys.argv[1])); keys = sys.argv[2].split(","); down = set(filter(None, sys.argv[3].split(",")))
sch = json.load(open("bin/sessions.schema.json")); bad = 0
if sorted(m) != sorted(keys):
    print(f"FAIL keys {sorted(m)} != {sorted(keys)}"); bad = 1
for k in keys:
    v = m.get(k)
    if v is None:
        continue
    if "down" in v:
        tag = "FAIL" if down and k not in down else "PASS"   # (a): down is allowed; (b): only the bad alias
        print(f"{tag} {k} down: {v['down']}"); bad |= tag == "FAIL"
        continue
    v.pop("_viewer", None)
    try:
        jsonschema.validate(v, sch)
        tag = "FAIL" if k in down else "PASS"
        print(f"{tag} {k} valid doc host={v['host']} sessions={len(v['sessions'])}"); bad |= tag == "FAIL"
    except jsonschema.ValidationError as e:
        print(f"FAIL {k} schema: {e.message[:120]}"); bad = 1
sys.exit(bad)
PY
}

# ---- a --------------------------------------------------------------------
t=$(date +%s.%N)
"${TOP[@]}" --json -b c00,c01,c05 > "$W/a.json" 2>"$W/a.err"; rc=$?
dt=$(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)
if [ $rc = 0 ] && check "$W/a.json" c00,c01,c05 "" | sed 's/^/   /' | tee "$W/a.rows" && ! grep -q '^   FAIL' "$W/a.rows"; then
  ok "a --json 3 keys, each valid-or-down (${dt}s)"
else no "a rc=$rc $(head -c 300 "$W/a.err")"; fi

# ---- b --------------------------------------------------------------------
t=$(date +%s.%N)
"${TOP[@]}" --json -b c00,c01,c05,nosuchbox39 > "$W/b.json" 2>"$W/b.err"; rc=$?
dt=$(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)
if [ $rc = 0 ] && check "$W/b.json" c00,c01,c05,nosuchbox39 nosuchbox39 | sed 's/^/   /' | tee "$W/b.rows" \
   && ! grep -q '^   FAIL' "$W/b.rows" && [ "$(grep -c 'valid doc' "$W/b.rows")" = 3 ]; then
  ok "b bad alias DOWN, 3 real boxes still valid in the same run (${dt}s)"
else no "b rc=$rc $(head -c 300 "$W/b.err")"; fi

# ---- c --------------------------------------------------------------------
U=00000000-0000-4000-8000-0000000039b0
S=/tmp/39top.$$; SG="/root/.copilot/session-state:/home/*/.copilot/session-state:$S"
coproc CTL { ssh -o BatchMode=yes -T "${FB}wsl" bash 2>&1; }; CP=$CTL_PID
cat >&"${CTL[1]}" <<EOS
S=$S; D=\$S/$U; mkdir -p "\$D"; echo "name: fake-39top" > "\$D/workspace.yaml"
now=\$(date -u +%FT%T.000Z)
printf '{"type":"session.start","timestamp":"%s","data":{"startTime":"%s","selectedModel":"fake","context":{"cwd":"/tmp"}}}\n{"type":"user.message","timestamp":"%s","data":{}}\n' "\$now" "\$now" "\$now" > "\$D/events.jsonl"
echo READY
EOS
read -r -u "${CTL[0]}" l; [ "$l" = READY ] || no "c control shell: $l"
"${TOP[@]}" --stream -b "$FB" --remote-env "ORCH_STATE_GLOBS=$SG" > "$W/c.ndjson" 2>"$W/c.err" & VP=$!
grep -q -m1 . < <(timeout 30 tail -f "$W/c.ndjson") || no "c viewer never produced a map: $(head -c 300 "$W/c.err")"
grep -q "$U" "$W/c.ndjson" && no "c fake row present before the lock exists"
await() {  # await <jq-predicate> <secs>: a NEW stream line where the fake row matches
  local n; n=$(wc -l < "$W/c.ndjson")
  timeout "$2" tail -n +"$((n+1))" -f "$W/c.ndjson" | while read -r line; do
    jq -e --arg u "$U" --arg b "$FB" "(.boxes[\$b].sessions // [] | map(select(.uuid==\$u)) | first) | $1" <<<"$line" >/dev/null 2>&1 && { echo hit; break; }
  done | grep -q -m1 hit; }
t=$(date +%s.%N)
echo 'bash -c "exec -a copilot-fake-39top sleep 300" & FP=$!; touch "$S/'$U'/inuse.$FP.lock"' >&"${CTL[1]}"
await '.live==true and .state=="BUSY"' 2 && ok "c live fake lock row on viewer in $(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)s" \
  || no "c fake row not on viewer within 2s: $(tail -c 300 "$W/c.ndjson")"
t=$(date +%s.%N)
echo 'kill $FP' >&"${CTL[1]}"
await '.state=="DEAD"' 2 && ok "c kill -> DEAD on viewer in $(echo "$(date +%s.%N)-$t" | bc | cut -c1-5)s" \
  || no "c no DEAD within 2s: $(tail -c 300 "$W/c.ndjson")"
kill "$VP" 2>/dev/null; wait "$VP" 2>/dev/null; VP=

[ $F = 0 ] && echo "ALL PASS" || { echo "SOME FAIL"; exit 1; }

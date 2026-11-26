#!/usr/bin/env bash
# 36.u2.next.test.sh -- :test_tool: for plan 36 B.1/B.3 (unit u2): `room.sh next`
# claim race, gate refusal, derived state, ROOM_BRIDGE.  SCRATCH room file on
# the hub; a clean --shared clone so the gate's dirty/ahead check can admit.
# No sleep, no timeout: the race is two background `next`s joined by `wait`.
# Usage: .github/REPL/36.u2.next.test.sh [ROUNDS]   (default 5)
set -uo pipefail
cd "$(dirname "$0")/../../.."
N=${1:-5}
export ROOM_FILE=/var/lib/agent-room/u2-next-test.$$.jsonl
WS=$(mktemp -d); export ROOM_WS=$WS
GIT_LFS_SKIP_SMUDGE=1 git clone -q --shared . "$WS/cluster"   # LFS remote lacks objects (measured)
R="python3 bin/room.py"
F=0; ok() { echo "PASS $*"; }; no() { echo "FAIL $*"; F=1; }
trap 'rm -rf "$WS"; python3 -c "import sys,subprocess;sys.path.insert(0,\"bin\");import room;subprocess.run(room.hub_argv(\"rm -f $ROOM_FILE $ROOM_FILE.lock\"))"' EXIT
task() { ROOM_FROM=author $R post task "$1" --ref .github/REPL/36.agent.room.org.txt@HEAD \
           --repo cluster@master --needs "$2" --done-when true "${@:3}"; }
lines() { $R read --all --peek | jq -c --arg t "$1" "select(.reply_to==\$t)"; }

# 1 schema: a task missing a required field never enters the room
ROOM_FROM=author $R post task "no ref" --repo cluster@master --needs '{"tier":"wsl"}' --done-when true 2>/dev/null \
  && no "1 task without --ref was accepted" || ok "1 task without --ref refused"

# 2 race, N rounds: exactly 1 ack wins, the other posts pass why=lost|none
RACED=0
for i in $(seq "$N"); do
  T=$(task "race $i" '{"tier":"wsl"}')
  ROOM_FROM=wA $R next >"$WS/a" & ROOM_FROM=wB $R next >"$WS/b" & wait
  W=$($R tasks | awk -F'\t' -v t="$T" '$1==t{print $2, $6}')
  L=$(lines "$T"); acks=$(jq -s 'map(select(.kind=="ack"))|length' <<<"$L"); lost=$(jq -s 'map(select(.why=="lost"))|length' <<<"$L")
  got=$(cat "$WS/a" "$WS/b" | grep -c "\"id\": \"$T\"")
  [ "$acks" = 2 ] && RACED=$((RACED+1))
  if [[ $W == "claimed by=w"[AB] ]] && [ "$got" = 1 ] && { [ "$acks" = 1 ] || [ "$lost" = 1 ]; }; then
    ok "2.$i one winner ($W) acks=$acks lost=$lost; exactly 1 shell printed the task"
  else no "2.$i state='$W' acks=$acks lost=$lost printed=$got"; fi
  ROOM_FROM=${W#claimed by=} $R post done "race $i" --reply-to "$T" --ref deadbeef >/dev/null
done
[ "$RACED" -ge 1 ] && ok "2 true races observed (both acked): $RACED/$N" || no "2 no round had both shells ack -- race never exercised"

# 3 gate: needs a tier I am not -> pass why=<gate>, and the task stays open
T=$(task "ctr only" '{"tier":"ctr"}')
out=$(ROOM_FROM=wA $R next)
why=$(lines "$T" | jq -r 'select(.kind=="pass").why')
[ "$out" = none ] && [ "$why" = "tier ctr!=wsl" ] && ok "3 tier gate -> pass why='$why'" || no "3 out=$out why=$why"
T=$(task "needs wserver+excel" '{"tier":"wsl","excel":true}')
echo x >>"$WS/cluster/bin/room.py"   # make the clone dirty
why=$(ROOM_FROM=wA $R next >/dev/null; lines "$T" | jq -r 'select(.kind=="pass").why')
[[ $why == checkout* ]] && ok "3b fleet._refuse gate -> pass why='$why'" || no "3b why=$why"
git -C "$WS/cluster" checkout -q bin/room.py
ROOM_FROM=wB $R next | jq -e '.title=="needs wserver+excel"' >/dev/null && ok "3c clean again -> claimed" || no "3c not claimed once clean"
ROOM_FROM=wB $R post done "x" --reply-to "$T" --ref ccc >/dev/null

# 4 deps + review + human close
A=$(task "dep A" '{"tier":"wsl"}'); B=$(task "dep B" '{"tier":"wsl"}' --deps "$A" --review)
$R tasks --open | grep -q "$B" && no "4 B open before A done" || ok "4 B not claimable before A is done"
ROOM_FROM=wA $R next >/dev/null; ROOM_FROM=wA $R post done "A" --reply-to "$A" --ref aaa >/dev/null
ROOM_FROM=wA $R next | jq -e --arg b "$B" '.id==$b' >/dev/null && ok "4 B claimed after A done" || no "4 B not claimed"
ROOM_FROM=wA $R post done "B" --reply-to "$B" --ref bbb >/dev/null
[ "$($R tasks | awk -F'\t' -v t="$B" '$1==t{print $2}')" = review ] && ok "4 review:true done -> review" || no "4 not review"
ROOM_FROM=human $R post ack reviewed --reply-to "$B" >/dev/null
[ "$($R tasks | awk -F'\t' -v t="$B" '$1==t{print $2}')" = closed ] && ok "4 human ack closes review" || no "4 not closed"

# 5 B.3: bridge sees exactly review/hitl/to=human; tail shows review
ROOM_FROM=wA $R post review "look at B" --reply-to "$B" >/dev/null   # ignored for state (not claimed), still bridged
ROOM_FROM=wA $R post hitl "q?" >/dev/null; ROOM_FROM=wA $R post finding "f" --to human >/dev/null
ROOM_FROM=wA $R post finding "not for human" >/dev/null
BR=$(ROOM_BRIDGE=cat $R bridge --replay | jq -r '.kind+":"+.to' | sort | tr '\n' ' ')
[ "$BR" = "finding:human hitl:all review:all " ] && ok "5 ROOM_BRIDGE=cat got exactly: $BR" || no "5 bridge got: $BR"
$R bridge --replay 2>/dev/null && no "5 bridge ran with ROOM_BRIDGE unset" || ok "5 bridge off by default (33-D3)"
python3 -c "import sys;sys.path.insert(0,'bin');import room;assert 'review' in room.HUMAN_KINDS" && ok "5 tail shows review" || no "5 tail"

# 7 54 F.1: `next TID` claims only TID -- a gated offer must not fall through to another open task
T1=$(task "open other" '{"tier":"wsl"}'); T2=$(task "offered, ctr" '{"tier":"ctr"}')
out=$(ROOM_FROM=wS $R next "$T2")
s1=$($R tasks | awk -F'\t' -v t="$T1" '$1==t{print $2}')
[ "$out" = none ] && [ "$s1" = open ] && ok "7 next T2 (gated) -> none, T1 still open" || no "7 out=$out T1=$s1"
ROOM_FROM=wS $R next "$T1" | jq -e --arg t "$T1" '.id==$t' >/dev/null && ok "7b next T1 -> claimed T1" || no "7b"
ROOM_FROM=wS $R post done "x" --reply-to "$T1" --ref eee >/dev/null
ROOM_FROM=author $R post failed "test" --reply-to "$T2" >/dev/null

# 6 R-AWAIT on the new code
grep -nE '\bsleep\b|timeout' bin/room.py "$0" | grep -v 'no timeout\|grep -nE' && no "6 sleep/timeout in new code" || ok "6 no sleep/timeout"
[ $F = 0 ] && echo "ALL PASS" || { echo "SOME FAIL"; exit 1; }

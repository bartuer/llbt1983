#!/usr/bin/env bash
# plan 36 u3 B.2t -- room-dispatch.py on a SCRATCH channel (R-REPEATABLE).
#   A: 1 task + 1 joined WAIT session  -> exactly 1 `woken`, 0 `dispatched`
#   C: kill the dispatcher mid-offer, restart -> reattach, 0 new placements
#   B: 1 task, no joined session, --boxes cj01 -> exactly 1 `slot start`
#      (a REAL GHCP CLI slot claims it, posts done, the slot is released)
# No sleep/timeout (R-AWAIT): every wait is `tail -F | grep -m1` on a log.
set -u
cd "$(dirname "$0")/../../.."
N=$$ S=/tmp/u3test.$N; mkdir -p "$S"
export ROOM_FILE=/var/lib/agent-room/u3test.$N.jsonl
export ORCH_REGISTRY=/var/lib/orch/u3test.$N.jsonl
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
FAKE=u3fake-$N BOX=cj01
fails=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
await() { grep -m1 -q -- "$2" < <(tail -n +1 -F "$1" 2>/dev/null); }   # event, no clock
reg() { ssh -o BatchMode=yes "${HUBS%%,*}" "cat $ORCH_REGISTRY" | grep "\"unit\": \"$1\"" | grep -c "\"event\": \"$2\""; }
post() { ROOM_FROM=u3test-human bin/room.sh post "$@"; }
task() {   # title ref -> task id
    post task "$1" --ref "$2" --repo cluster@master --needs '{"tier":"wsl"}' --done-when true
}
disp() { setsid bin/room-dispatch.py u3test --watch --boxes "$BOX" >"$1" 2>&1 & echo $!; }
cleanup() {
    [ -n "${DP:-}" ] && kill -- -"$DP" 2>/dev/null
    tmux kill-session -t "=$FAKE:" 2>/dev/null
    [ -n "${T3:-}" ] && bin/plan-route.sh slot stop "$(bin/plan-route.sh slot name $BOX cluster 36.u3.noop "$T3")" >/dev/null 2>&1
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f $ROOM_FILE $ROOM_FILE.lock $ORCH_REGISTRY $ORCH_REGISTRY.lock" ; done
    pkill -f "tail -n +1 -F $S" 2>/dev/null
    rm -rf "$S" ~/.copilot/session-state/"${FSID:-none}"
}
trap cleanup EXIT

# the fake joined session: posts its join from INSIDE its tmux pane
tmux new-session -d -s "$FAKE" -c "$PWD" -e ROOM_FILE="$ROOM_FILE" -e ROOM_FROM="$FAKE" \
    "bin/room.sh post join 'u3 fake up' --tier wsl --repos cluster >/dev/null; FAKE_GO=$S/go exec python3 .github/REPL/test/36.u3.fake-copilot.py > $S/fake.out 2>&1"
await "$S/fake.out" "FAKE sid="
FSID=$(sed -n 's/^FAKE sid=//p' "$S/fake.out")
echo "fake $FAKE sid=$FSID"

# ---- A
touch "$S/go"
DP=$(disp "$S/d1.log")
T1=$(task "u3 test A: no-op" none)
await "$S/d1.log" "final	$T1"
ok "A one wake"          '[ "$(reg "$T1" woken)" = 1 ]'
ok "A no spawn"          '[ "$(reg "$T1" dispatched)" = 0 ]'
ok "A done by the fake"  'grep -q "final	$T1	done by=$FAKE" "$S/d1.log"'

# ---- C: restart mid-offer
rm "$S/go"
T2=$(task "u3 test C: no-op" none)
await "$S/fake.out" "GOT prompt 2"; await "$S/d1.log" "woken.*$T2"
kill -- -"$DP"; DP=
DP=$(disp "$S/d2.log")
await "$S/d2.log" "reattach	$T2"
touch "$S/go"
await "$S/d2.log" "final	$T2"
ok "C still one wake"    '[ "$(reg "$T2" woken)" = 1 ]'
ok "C 0 new placements"  '[ "$(reg "$T2" dispatched)" = 0 ]'
ok "C done by the fake"  'grep -q "final	$T2	done by=$FAKE" "$S/d2.log"'
ok "C T1 not re-driven"  '! grep -qE "(woken|candidate).*$T1" "$S/d2.log"'

# ---- B: no joined session -> one slot start (a real CLI)
ROOM_FROM=$FAKE bin/room.sh post leave "u3 fake down" >/dev/null
T3=$(task "u3 test B: no-op" .github/REPL/36.u3.noop.org.txt)
await "$S/d2.log" "final	$T3"
await "$S/d2.log" "released.*$T3"
ok "B one slot start"    '[ "$(reg "$T3" dispatched)" = 1 ]'
ok "B no wake"           '[ "$(reg "$T3" woken)" = 0 ]'
ok "B slot released"     '[ "$(reg "$T3" released)" = 1 ]'
ok "B done by the slot"  'grep -q "final	$T3	done by=$BOX+cluster+36,u3,noop+$T3" "$S/d2.log"'

echo "--- d1"; cat "$S/d1.log"; echo "--- d2"; cat "$S/d2.log"
[ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }

#!/usr/bin/env bash
# plan 42 A.2: `room wait ID --final` on a scratch `*.test` channel.
#   1. post task T; start `wait T --final`; post ack T, then done T.
#      The wait must print the DONE line, not the ack (42-F1).
#   2. split: task T2 + task I; `wait T2 --final`; done T2 ref=split:I,
#      then done I.  The wait must print I's done.
#   3. control: plain `wait T` still returns the FIRST reply (the ack).
# No sleep/timeout (R-AWAIT): the waiter is a background job we `wait` on;
# the stream replays the channel from the start, so post order is safe.
set -u
cd "$(dirname "$0")/../../.."
N=$$ C=s42.$N.test S=/tmp/s42test.$N; mkdir -p "$S"
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
export ROOM_FROM=s42test-$N
cleanup() {
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/$C.jsonl*" 2>/dev/null; done
    rm -rf "$S"
}
trap cleanup EXIT
fails=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
R() { bin/room.sh -c "$C" "$@"; }
task() { R post task "$1" --ref none --repo cluster@master --needs '{"tier":"wsl"}' --done-when true; }
kind() { python3 -c 'import json,sys; m=json.loads(sys.stdin.read() or "{}"); print(m.get("kind"), m.get("reply_to"), m.get("body"))' < "$1"; }

T=$(task "s42 T")
R wait "$T" --final > "$S/final.out" & W1=$!
R wait "$T" > "$S/plain.out" & W0=$!
R post ack "claim $T" --reply-to "$T" >/dev/null
R post progress "working $T" --reply-to "$T" >/dev/null
R post done "T finished" --reply-to "$T" --ref abc1234 >/dev/null
wait $W1; wait $W0
ok "final: done line, not the ack"   '[ "$(kind $S/final.out)" = "done $T T finished" ]'
ok "plain: first reply (ack) as before" '[ "$(kind $S/plain.out)" = "ack $T claim $T" ]'

T2=$(task "s42 T2") I=$(task "s42 integrate")
R wait "$T2" --final > "$S/split.out" & W2=$!
R post ack "claim $T2" --reply-to "$T2" >/dev/null
R post done "split -> $I" --reply-to "$T2" --ref "split:$I" >/dev/null
R post ack "claim $I" --reply-to "$I" >/dev/null
R post done "I finished" --reply-to "$I" --ref def5678 >/dev/null
wait $W2
ok "split: follows on to I's done"   '[ "$(kind $S/split.out)" = "done $I I finished" ]'

T3=$(task "s42 T3")
R wait "$T3" --final > "$S/fail.out" & W3=$!
R post pass "gate" --reply-to "$T3" --why gate >/dev/null
R post failed "broke" --reply-to "$T3" --why broke >/dev/null
wait $W3
ok "failed ends a --final wait"      '[ "$(kind $S/fail.out)" = "failed $T3 broke" ]'

echo "fails=$fails"
[ $fails -eq 0 ] && echo "ALL PASS"
exit $fails

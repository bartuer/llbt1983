#!/usr/bin/env bash
# plan 52r C.1: `room ls --todo` + `room recover` on a scratch `s52.$$.test` chan.
#   1. task T by s52-author, claimed (ack) by s52-ghost.
#   2. `room ls --todo` lists the chan with claimed=1.
#   3. recover, registry stub WITHOUT ghost, ROOM_DEAD_AFTER=0 -> REOPENED; tasks: T open.
#   4. re-claim; recover with ghost IN the stub -> LIVE; T still claimed.
#   5. a --review task in review -> HUMAN, untouched.
#   6. (54 C.2) ghost live but ERR in $REG.state: --dry-run -> RESCUE?, nothing run;
#      ROOM_RESCUE_CMD prints RESCUED -> RESCUED, T claimed; prints FAILED -> REOPENED, T open.
#   7. (54 H.3a) case member: joined live + dead -> --dry-run posts 0; recover posts
#      exactly 1 leave from=dead, members() drops it, the live one stays.
# No sleep (R-AWAIT): every step is a synchronous post/read.
set -u
cd "$(dirname "$0")/../../.."
N=$$ C=s52.$N.test S=/tmp/s52test.$N; mkdir -p "$S"
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
cleanup() {
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/s52.$N.test.jsonl* /var/lib/agent-room/s52m.$N.test.jsonl*" 2>/dev/null; done
    rm -rf "$S"
}
trap cleanup EXIT
fails=0
ok() { if eval "$2"; then echo "ok    $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
R() { python3 bin/room.py -c "$C" "$@"; }
state() { R tasks | awk -F'\t' -v t="$1" '$1==t{print $2}'; }
export ROOM_FROM=s52-author
T=$(R post task "s52 T" --ref none --repo cluster@master --needs '{"tier":"wsl"}' --done-when true)
ROOM_FROM=s52-ghost R post ack "claim $T" --reply-to "$T" >/dev/null

ok "ls --todo: chan with claimed=1" \
   'ROOM_TODO_SKIP="^\$" python3 bin/room.py ls --todo | grep -F "$C" | grep -q "claimed=1"'

: > "$S/reg"                                     # ghost absent
ROOM_LIVE_REG=$S/reg ROOM_DEAD_AFTER=0 python3 bin/room.py recover "$C" > "$S/r1"
ok "dead ghost -> REOPENED, T open" \
   'grep -qP "^$C\tREOPENED\t$T\t" "$S/r1" && [ "$(state $T)" = open ]'

ROOM_FROM=s52-ghost R post ack "claim $T" --reply-to "$T" >/dev/null
echo "c01|s52-ghost|-|m|x|$C" > "$S/reg"          # ghost live
R2=$(R post task "s52 R" --ref none --repo cluster@master --needs '{"tier":"wsl"}' --done-when true --review)
ROOM_FROM=s52-worker R post ack "claim $R2" --reply-to "$R2" >/dev/null
ROOM_FROM=s52-worker R post done "for review" --reply-to "$R2" --ref abc1234 >/dev/null
ROOM_LIVE_REG=$S/reg ROOM_DEAD_AFTER=0 python3 bin/room.py recover "$C" > "$S/r2"
ok "live ghost -> LIVE, T still claimed" \
   'grep -qP "^$C\tLIVE\t$T\t" "$S/r2" && [ "$(state $T)" = claimed ]'
ok "review task -> HUMAN, untouched" \
   'grep -qP "^$C\tHUMAN\t$R2\t" "$S/r2" && [ "$(state $R2)" = review ]'

# 54 C.2: an ERR claimant is rescued, never LIVE
echo "c01|s52-ghost|ERR 3m|1|-" > "$S/reg.state"
printf '#!/bin/sh\necho "rescue c01/$1"\necho "RESCUED rung=2 class=wlock sid=x pane=$1"\n' > "$S/ok.sh"
printf '#!/bin/sh\necho "FAILED rung=3 no good turn to rewind to"; exit 1\n' > "$S/bad.sh"
chmod +x "$S/ok.sh" "$S/bad.sh"
ROOM_LIVE_REG=$S/reg ROOM_DEAD_AFTER=0 ROOM_RESCUE_CMD="$S/bad.sh" python3 bin/room.py recover "$C" --dry-run > "$S/r3"
ok "ERR ghost --dry-run -> RESCUE?, T still claimed" \
   'grep -qP "^$C\tRESCUE\?\t$T\t" "$S/r3" && [ "$(state $T)" = claimed ]'
ROOM_LIVE_REG=$S/reg ROOM_DEAD_AFTER=0 ROOM_RESCUE_CMD="$S/ok.sh" python3 bin/room.py recover "$C" > "$S/r4"
ok "ERR ghost, rescue RESCUED -> RESCUED, T still claimed, rescued=1" \
   'grep -qP "^$C\tRESCUED\t$T\t" "$S/r4" && [ "$(state $T)" = claimed ] && grep -q "rescued=1" "$S/r4" && ! grep -qP "\tLIVE\t$T\t" "$S/r4"'
ROOM_LIVE_REG=$S/reg ROOM_DEAD_AFTER=0 ROOM_RESCUE_CMD="$S/bad.sh" python3 bin/room.py recover "$C" > "$S/r5"
ok "ERR ghost, rescue FAILED -> REOPENED, T open" \
   'grep -qP "^$C\tREOPENED\t$T\t" "$S/r5" && [ "$(state $T)" = open ]'

# 54 H.3a: case member
C=s52m.$N.test
ROOM_FROM=s52-live R post join "serving" >/dev/null
ROOM_FROM=s52-dead R post join "serving" >/dev/null
echo "c01|s52-live|-|m|x|$C" > "$S/regm"; : > "$S/regm.state"
mem() { python3 -c 'import sys; sys.path.insert(0,"bin"); import room; room.CHAN, room.FILE = sys.argv[1], room.chan_file(sys.argv[1]); print(" ".join(sorted(room.members(room._all()))))' "$C"; }
nleave() { python3 -c 'import sys; sys.path.insert(0,"bin"); import room; room.CHAN, room.FILE = sys.argv[1], room.chan_file(sys.argv[1]); print(sum(1 for m in room._all() if m.get("kind")=="leave" and m.get("from")=="s52-dead" and m.get("why")=="dead"), sum(1 for m in room._all() if m.get("kind")=="leave"))' "$C"; }
ROOM_LIVE_REG=$S/regm ROOM_DEAD_AFTER=0 python3 bin/room.py recover "$C" --dry-run > "$S/m1"
ok "member --dry-run: MEMBER LEFT s52-dead printed, 0 leaves posted" \
   'grep -qP "^$C\tMEMBER\tLEFT\ts52-dead\t" "$S/m1" && [ "$(nleave)" = "0 0" ]'
ROOM_LIVE_REG=$S/regm ROOM_DEAD_AFTER=0 python3 bin/room.py recover "$C" > "$S/m2"
ok "member: exactly 1 leave from=s52-dead why=dead, live not left" \
   'grep -qP "^$C\tMEMBER\tLEFT\ts52-dead\t" "$S/m2" && ! grep -q "s52-live" "$S/m2" && [ "$(nleave)" = "1 1" ]'
ok "member: members() = s52-live only" '[ "$(mem)" = "s52-live" ]'
ROOM_LIVE_REG=$S/regm ROOM_DEAD_AFTER=0 python3 bin/room.py recover "$C" > "$S/m3"
ok "member: second recover posts no new leave" '! grep -q MEMBER "$S/m3" && [ "$(nleave)" = "1 1" ]'

echo "fails=$fails"
[ $fails -eq 0 ] && echo "ALL PASS"
exit $fails

#!/usr/bin/env bash
# 41.g.test.sh -- plan 41 Phase G, offline: trailing session.* is not BUSY,
# IDLE = free and in no room, `cli --enlist` joins exactly those.
#   bash .github/REPL/test/41.g.test.sh
export CLI_FEED=0 LC_ALL=C
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CLI=$R/bin/cli-sessions.sh
PASS=0 FAIL=0
ok()  { PASS=$((PASS + 1)); echo "PASS $*"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL $*"; }
check() { local n=$1; shift; if "$@"; then ok "$n"; else bad "$n"; fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
now=$(date +%s)

# g1: the two classifiers ------------------------------------------------
ev() { printf '{"type":"%s","data":{}}\n' "$@"; }
probe_state() {   # <events file> -> PROBE's STATE word, run on the case block alone
    sed -n '/^  if \[ -n "${l:-}" \] && \[ -f "$e" \]; then/,/^  fi/p' "$CLI" > "$T/blk"
    bash -c 'e=$1; l=x; st=-; . "$2"; echo "${st%% *}"' _ "$1" "$T/blk"
}
ev assistant.turn_start assistant.message assistant.turn_end session.task_complete \
   assistant.turn_end session.compaction_start session.compaction_complete > "$T/ev1"
touch -d @$((now - 900)) "$T/ev1"
check "g1 PROBE: turn_end + compaction (aged 15m) -> WAIT" test "$(probe_state "$T/ev1")" = WAIT
ev assistant.turn_end session.error > "$T/ev2"
check "g1 PROBE: session.error last -> ERR" test "$(probe_state "$T/ev2")" = ERR
ev assistant.turn_start tool.execution_start > "$T/ev3"; touch -d @$((now - 900)) "$T/ev3"
check "g1 PROBE: real work aged 15m -> STALL" test "$(probe_state "$T/ev3")" = STALL
fold() { python3 - "$1" <<'EOF'
import importlib.util, os, sys
sp = importlib.util.spec_from_file_location("oc", os.environ["OC"])
oc = importlib.util.module_from_spec(sp); sp.loader.exec_module(oc)
ev = {"start": None, "last": None}
for l in open(sys.argv[1], "rb"): oc._fold(ev, l)
print(ev["last"])
EOF
}
export OC=$R/bin/orch-collect.py
check "g1 orch-collect: last = assistant.turn_end" test "$(fold "$T/ev1")" = assistant.turn_end
check "g1 orch-collect: session.error stays last" test "$(fold "$T/ev2")" = session.error

# g2: IDLE = WAIT > CLI_FREE_S, GROUP -, owes nothing --------------------
for x in free joined fresh owes busy; do
    g=-; [ $x = joined ] && g=G
    echo "bx|$x|-|m|2026-09-27T05:00:00Z|$g"; done > "$T/reg"
for x in free joined fresh owes busy; do echo "bx|$x|- 1s|1"; done > "$T/reg.state"
{ echo "bx|free|-|done|WAIT|$((now - 900))|"
  echo "bx|joined|-|done|WAIT|$((now - 900))|"
  echo "bx|fresh|-|done|WAIT|$((now - 300))|"
  echo "bx|owes|-|done|WAIT|$((now - 300))|1"
  echo "bx|busy|-|work|BUSY|$((now - 5))|"; } > "$T/reg.top"
cli() { env STUB="$T" PATH="$T/bin:$PATH" PLAN_REGISTRY="$T/reg" ROOM_SH="$T/room.sh" PLAN_SELF=none \
            COLUMNS=100 "$CLI" "$@"; }
cli -l > "$T/out"
a() { awk -v s="$1" '$3==s{print $1}' "$T/out"; }
check "g2 WAIT 15m, no room -> IDLE"      test "$(a free)" = IDLE
check "g2 WAIT 15m, in a room -> -"       test "$(a joined)" = -
check "g2 WAIT 5m, no room -> -"          test "$(a fresh)" = -
check "g2 owes a claim -> IDLE (39-D16)"  test "$(a owes)" = IDLE
check "g2 header IDLE 2" grep -q '^ASK 0 PERM 0 ERR 0 STALL 0 IDLE 2 ' "$T/out"
# no feed (.top empty): PROBE's "WAIT 59m" + GROUP - is IDLE too
: > "$T/reg.top"; printf '%s\n' 'bx|free|WAIT 59m|1' 'bx|joined|WAIT 59m|2' 'bx|fresh|WAIT 3m|3' \
    'bx|owes|WAIT 3m|4' 'bx|busy|BUSY 1s|5' > "$T/reg.state"
cli -l > "$T/out"
check "g2 no feed: WAIT 59m, no room -> IDLE" test "$(a free)|$(a joined)|$(a fresh)" = "IDLE|-|-"

# g3: --enlist -----------------------------------------------------------
mkdir -p "$T/bin"
cat > "$T/bin/ssh" <<'EOF'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do case $1 in -o) shift 2 ;; -*) shift ;; *) break ;; esac; done
b=$1; shift; case "$*" in *"tmux send-keys"*) echo "$b $*" >> "$STUB/sent" ;; esac
EOF
cat > "$T/room.sh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  rooms) printf '%s\n' '{"chan":"quiet","joined":["a","b","c"],"last_ts":"2026-09-27T11:00:00Z","dispatched":["h"]}' \
            '{"chan":"busy","joined":["a"],"last_ts":"2026-09-27T10:00:00Z","dispatched":["h"]}' \
            '{"chan":"nodisp","joined":[],"last_ts":"2026-09-27T12:00:00Z","dispatched":[]}' ;;
  "-c busy tasks")   printf 'T1\topen\tany\t41/X\tt\nT2\tclaimed\tany\t41/Y\tt\tby=a\n' ;;
  "-c quiet tasks")  printf 'T3\tdone\tany\t41/Z\tt\tby=a\n' ;;
  "-c nodisp tasks") printf 'T4\topen\tany\t41/Z\tt\nT5\topen\tany\t41/Z\tt\n' ;;
esac
EOF
chmod +x "$T/bin/ssh" "$T/room.sh"
cli --enlist -n > "$T/out" 2>&1
check "g3 -n picks the dispatched room with most open tasks" grep -qx 'enlist -> busy' "$T/out"
check "g3 -n lists only the IDLE groupless row" test "$(grep -c '^bx ' "$T/out")|$(awk '/^bx /{print $2}' "$T/out")" = "1|free"
check "g3 -n sends nothing" test ! -e "$T/sent"
cli --enlist > "$T/out" 2>&1
check "g3 sends one join prompt, to free only" test "$(grep -c . "$T/sent" 2>/dev/null)" = 1
check "g3 prompt joins busy then next" grep -q "send-keys -t 'free' -l -- room\\\\ -c\\\\ busy\\\\ post\\\\ join" "$T/sent"
cli --enlist quiet -n > "$T/out" 2>&1
check "g3 explicit CHAN wins" grep -qx 'enlist -> quiet' "$T/out"

echo "41.g: $PASS pass, $FAIL fail"
[ "$FAIL" = 0 ]

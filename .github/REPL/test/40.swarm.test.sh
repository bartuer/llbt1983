#!/usr/bin/env bash
# plan 40 tests.  bash .github/REPL/40.swarm.test.sh a
#   a: `room-dispatch.py --all --watch` (40-D1) on SCRATCH channels only
#      (ROOM_DISPATCH_SKIP='^(?!s40\.)'): a fake joined member gets a `to any`
#      task and posts done with no human typing; a channel created after the
#      supervisor started is picked up; a skip-matching channel gets no child.
#   b: split and join back (40-D2): 3 fakes; A claims `SPLIT x`, posts 2
#      children + integrate, done ref=split:I; B and C take the children;
#      integrate waits for both; a task with --deps ROOT waits for integrate.
#   a2: 40-D8 one fake joined in 2 chans, a task in each: exactly 1 wake
#      until its first turn ends; the 2nd ack comes after the 1st done.  A
#      control with 2 such fakes: both wakes in parallel.
#   d: b's tree with the 3 fakes joined --until ROOT: after integrate, rooms
#      shows joined=[]; exactly 1 `review` to=human summary, still 1 after a
#      dispatcher restart; no unreleased registry slot for the tree.
#   e3: 40-F9 lost Enter: a fake that drops the 1st Enter is re-Entered once
#      and does the task; a deaf fake gets nopost enter-lost and the task
#      falls through to the next candidate.
# No sleep/timeout (R-AWAIT): every wait is `tail -F | grep -m1` on a log.
set -u
cd "$(dirname "$0")/../../.."
CASE=${1:-a}
case "$CASE" in a|a2|b|c|d|e3) ;; *) echo "usage: $0 a|a2|b|c|d|e3"; exit 2;; esac
N=$$ S=/tmp/s40test.$N; mkdir -p "$S"
C1=s40.$N.test C2=s40b.$N.test C3=s40c.$N.test.skip   # C2 created later; C3 matches skip; ".test": the LIVE hub supervisors (40 A.3, default skip test|e2e) leave them alone
export ORCH_REGISTRY=/var/lib/orch/s40test.$N.jsonl
export ROOM_DISPATCH_SKIP="^(?!s40[bc]?\\.$N(\\.|\$))|\\.skip\$"   # only THIS run's (N=\$\$)
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
FAKE=s40fake-$N FAKE2=s40fake2-$N FAKE3=s40fake3-$N
fails=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
await() { grep -m1 -q -- "$2" < <(tail -n +1 -F "$1" 2>/dev/null); }
post() { ch=$1; shift; ROOM_FROM=s40test-human bin/room.sh -c "$ch" post "$@"; }
task() { post "$1" task "$2" --ref none --repo cluster@master --needs '{"tier":"wsl"}' --done-when true; }
fake() {   # tmux-name chan out [join flags]
    tmux new-session -d -s "$1" -c "$PWD" -e ROOM_FROM="$1" \
        "bin/room.sh -c $2 post join 's40 fake up' --tier wsl --repos cluster ${4:-} >/dev/null; exec python3 .github/REPL/test/36.u3.fake-copilot.py > $3 2>&1"
    await "$3" "FAKE sid="
}
cleanup_n() {   # N [SP]: every artifact of run N (live: EXIT trap; dead: sweep)
    local n=$1 sp=${2:-} h f s p
    [ -z "$sp" ] && for p in $(pgrep -f 'room-dispatch.py --all --watch'); do   # dead run: find its supervisor
        tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep -qx "ORCH_REGISTRY=/var/lib/orch/s40test.$n.jsonl" && sp=$(ps -o pgid= -p $p | tr -d ' '); done
    [ -n "$sp" ] && kill -- -"$sp" 2>/dev/null
    for f in s40fake s40fake2 s40fake3; do tmux kill-session -t "=$f-$n:" 2>/dev/null; done
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/{s40.$n.test,s40b.$n.test,s40c.$n.test.skip}.jsonl* /var/lib/orch/s40test.$n.jsonl /var/lib/orch/s40test.$n.jsonl.lock"; done
    for f in /tmp/s40test.$n/fake*.out; do s=$(sed -n 's/^FAKE sid=//p' "$f" 2>/dev/null); [ -n "$s" ] && rm -rf ~/.copilot/session-state/"$s"; done
    rm -f "${ROOM_DIR:-/var/lib/agent-room}"/.wake/s40fake*-"$n"
    pkill -f "tail -n +1 -F /tmp/s40test.$n/" 2>/dev/null
    rm -rf /tmp/s40test.$n
}
cleanup() { cleanup_n "$N" "${SP:-}"; }
sweep() {   # 40 A.6: a run killed -9 never ran its EXIT trap -- reap every dead N first
    local n
    for n in $( { tmux ls -F '#{session_name}' 2>/dev/null | sed -n 's/^s40fake[0-9]*-\([0-9]*\)$/\1/p'
                  ls -d /tmp/s40test.* 2>/dev/null | sed 's/.*\.//'; } | sort -u); do
        [ "$n" != "$N" ] && ! kill -0 "$n" 2>/dev/null && { echo "sweep: dead run $n"; cleanup_n "$n"; }
    done
}
sweep
trap cleanup EXIT
[ "$CASE" = a2 ] && {
    fake2() {   # tmux-name out: joined in C1 AND C2; the 1st turn blocks on $S/go
        tmux new-session -d -s "$1" -c "$PWD" -e ROOM_FROM="$1" -e FAKE_GO="$S/go" \
            "for c in $C1 $C2; do bin/room.sh -c \$c post join 's40 fake up' --tier wsl --repos cluster >/dev/null; done; exec python3 .github/REPL/test/36.u3.fake-copilot.py > $2 2>&1"
        await "$2" "FAKE sid="
    }
    ts() { python3 -c "import json;print(next(m['ts'] for m in map(json.loads,open('$1')) if m.get('kind')=='$2' and m.get('reply_to')=='$3'))"; }
    room() { ssh -o BatchMode=yes "${HUBS%%,*}" "cat /var/lib/agent-room/$1.jsonl" > "$S/$1"; }
    woken() { grep -c "	woken " "$S/sup.log"; }
    fake2 "$FAKE" "$S/fake1.out"
    setsid bin/room-dispatch.py --all --watch >"$S/sup.log" 2>&1 & SP=$!
    await "$S/sup.log" "\[$C1\].*supervise: start"; await "$S/sup.log" "\[$C2\].*supervise: start"
    T1=$(task "$C1" "s40 a2 x"); T2=$(task "$C2" "s40 a2 y")
    await "$S/sup.log" "claimed in another room"      # barrier: the loser tried
    await "$S/sup.log" "	woken "                     # the winner's record (ssh) may lag the lock
    cp "$S/sup.log" "$S/sup1.log"
    ok "a2 exactly 1 wake while claimed" '[ "$(woken)" = 1 ]'
    touch "$S/go"
    await "$S/sup.log" "\[$C1\].*final	$T1"; await "$S/sup.log" "\[$C2\].*final	$T2"
    room "$C1"; room "$C2"
    # the room that woke first: sup1.log is the log at its first woken line
    if grep -q "\[$C1\].*woken" "$S/sup1.log"; then A=$C1 TA=$T1 B=$C2 TB=$T2; else A=$C2 TA=$T2 B=$C1 TB=$T1; fi
    ok "a2 both done by the one fake" 'grep -q "final	$T1	done by=$FAKE" "$S/sup.log" && grep -q "final	$T2	done by=$FAKE" "$S/sup.log"'
    ok "a2 2nd ack after 1st done"    '[[ ! "$(ts "$S/$B" ack "$TB")" < "$(ts "$S/$A" done "$TA")" ]]'
    ok "a2 fake got 2 prompts serially" '[ "$(grep -c "^GOT prompt" "$S/fake1.out")" = 2 ]'
    # control: 2 fakes in both chans -> 2 wakes in parallel (before go)
    echo "--- sup (1 fake)"; cat "$S/sup.log"
    tmux kill-session -t "=$FAKE:"; kill "$SP"; wait "$SP" 2>/dev/null
    rm -f "$S/go"; : > "$S/sup.log"
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/{$C1,$C2}.jsonl*"; done
    fake2 "$FAKE2" "$S/fake2.out"; fake2 "$FAKE3" "$S/fake3.out"
    setsid bin/room-dispatch.py --all --watch >"$S/sup.log" 2>&1 & SP=$!
    await "$S/sup.log" "\[$C1\].*supervise: start"; await "$S/sup.log" "\[$C2\].*supervise: start"
    T1=$(task "$C1" "s40 a2c x"); T2=$(task "$C2" "s40 a2c y")
    grep -m2 "	woken " < <(tail -n +1 -F "$S/sup.log") >/dev/null
    ok "a2c 2 wakes in parallel" '[ "$(woken)" = 2 ]'
    touch "$S/go"
    await "$S/sup.log" "\[$C1\].*final	$T1"; await "$S/sup.log" "\[$C2\].*final	$T2"
    ok "a2c different fakes" '[ "$(grep -o "final	$T1	done by=[^ ]*" "$S/sup.log" | cut -d= -f2)" != "$(grep -o "final	$T2	done by=[^ ]*" "$S/sup.log" | cut -d= -f2)" ]'
    echo "--- sup"; cat "$S/sup.log"
    [ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }
    exit
}
[ "$CASE" = e3 ] && {
    export ROOM_WAKE_CONFIRM_S=3
    efake() { tmux new-session -d -s "$1" -c "$PWD" -e ROOM_FROM="$1" -e FAKE_ENTER="$3" \
        "bin/room.sh -c $2 post join 's40 fake up' --tier wsl --repos cluster >/dev/null; exec python3 .github/REPL/test/36.u3.fake-copilot.py > $4 2>&1"
        await "$4" "FAKE sid="; }
    efake "$FAKE" "$C1" drop "$S/fake1.out"
    setsid bin/room-dispatch.py --all --watch >"$S/sup.log" 2>&1 & SP=$!
    await "$S/sup.log" "\[$C1\].*supervise: start"
    T1=$(task "$C1" "s40 e3 drop")
    await "$S/sup.log" "\[$C1\].*\(final	$T1\|no worker for $T1\)"
    ok "e3 re-entered once"   'grep -q "re-enter	$T1	$FAKE" "$S/sup.log"'
    ok "e3 drop fake did it"  'grep -q "final	$T1	done by=$FAKE" "$S/sup.log"'
    efake "$FAKE2" "$C2" deaf "$S/fake2.out"
    await "$S/sup.log" "\[$C2\].*supervise: start"
    T2=$(task "$C2" "s40 e3 deaf")
    await "$S/sup.log" "\[$C2\].*\(final	$T2\|nopost	$T2\)"
    ok "e3 deaf nopost"       'grep -q "nopost	$T2	$FAKE2 enter-lost" "$S/sup.log"'
    ok "e3 deaf not done"     '! grep -q "final	$T2	done" "$S/sup.log" && ! grep -q "^GOT" "$S/fake2.out"'
    echo "--- sup"; cat "$S/sup.log"
    [ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }
    exit
}
[ "$CASE" = c ] && {   # 40-D4 placement: offline, fl stubbed, ROOM_GATE_STUB = load
    pick() { ROOM_GATE_STUB=$1 python3 - <<'PY'
import asyncio, importlib.util, sys
sys.path.insert(0, "bin"); import room
s = importlib.util.spec_from_file_location("rd", "bin/room-dispatch.py"); rd = importlib.util.module_from_spec(s)
s.loader.exec_module(rd)
class F:                                    # admits every box; records the spawn target
    SLOT_CAP = 4
    def _island_of(self): return {"bx1": "main", "bx2": "main"}
    GATE_SH = "cd /workspace/cluster\n"
    async def _gate(self, h, sh=GATE_SH): return {"reach": True}
    def _refuse(self, g, excel): return ""
    async def _on(self, h, c): return 0, "[]" if "sessions" in c else ""
    async def _pr(self, *a, env=None):
        if a[:2] == ("slot", "start"): print("PICK", a[2])
        return 1, ""
d = rd.Dispatcher(room, F(), ["bx1", "bx2"], False)
d.st = {"T": {"task": {"ref": ".github/REPL/40.swarm.self.org.txt@x", "repo": "cluster@master", "needs": {"tier": "wsl"}}}}
asyncio.run(d.spawn("T"))
PY
    }
    pick bx1:3:0,bx2:1:5 > "$S/c1"; pick bx1:2:4,bx2:2:1 > "$S/c2"; pick bx1:0:0,bx2:0:0 > "$S/c3"
    ok "c lower inflight wins"   'grep -q "^PICK bx2" "$S/c1" && grep -q "bx1	gate	T	admit.*lserver=3 busy=0" "$S/c1"'
    ok "c tie -> lower BUSY"     'grep -q "^PICK bx2" "$S/c2"'
    ok "c full tie -> name"      'grep -q "^PICK bx1" "$S/c3"'
    cat "$S"/c1 "$S"/c2 "$S"/c3
    [ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }
    exit
}
[ "$CASE" = b ] || [ "$CASE" = d ] && {
    setsid bin/room-dispatch.py --all --watch >"$S/sup.log" 2>&1 & SP=$!
    R=$(task "$C1" "SPLIT x")        # 0 members yet: no child until the joins
    for f in "$FAKE" "$FAKE2" "$FAKE3"; do
        fake "$f" "$C1" "$S/fake.$f.out" "$([ "$CASE" = d ] && echo "--until $R")"; done
    await "$S/sup.log" "\[$C1\].*supervise: start"
    [ "$CASE" = b ] && X=$(post "$C1" task "after root" --ref none --repo cluster@master --needs '{"tier":"wsl"}' --done-when true --deps "$R")
    grep -m1 -q "^SPLIT" < <(tail -n +1 -F "$S"/fake.*.out 2>/dev/null)
    read -r _ C1K C2K I < <(grep -h "^SPLIT" "$S"/fake.*.out); I=${I#split:}
    [ -n "$C1K" ] && [ -n "$C2K" ] && [ -n "$I" ] || { echo "FAIL  b split posted no children"; cat "$S"/fake.*.out; exit 1; }
    if [ "$CASE" = b ]; then await "$S/sup.log" "\[$C1\].*\(final	$X\|no worker for\)"
    else await "$S/sup.log" "\[$C1\].*\(summary	$R\|no worker for\)"; fi   # d: no X (0 members after ROOT)
    ssh -o BatchMode=yes "${HUBS%%,*}" "cat /var/lib/agent-room/$C1.jsonl" > "$S/room"
    line() { grep -n "$1" "$S/room" | head -1 | cut -d: -f1; }       # first line no.
    by() { python3 -c "import json,sys;print(next((m['from'] for m in map(json.loads,open('$S/room')) if m.get('kind')=='ack' and m.get('reply_to')=='$1'),'-'))"; }
    ok "b root split by one fake" '[ -n "$I" ] && grep -q "final	$R	split by=.* ref=split:$I" "$S/sup.log"'
    ok "b children by 2 other fakes" '[ "$(by $C1K)" != "$(by $C2K)" ] && [ "$(by $C1K)" != "$(by $R)" ] && [ "$(by $C2K)" != "$(by $R)" ]'
    d1=$(grep -n "\"kind\": \"done\".*\"reply_to\": \"$C1K\"" "$S/room" | cut -d: -f1)
    d2=$(grep -n "\"kind\": \"done\".*\"reply_to\": \"$C2K\"" "$S/room" | cut -d: -f1)
    ai=$(grep -n "\"kind\": \"ack\".*\"reply_to\": \"$I\"" "$S/room" | head -1 | cut -d: -f1)
    di=$(grep -n "\"kind\": \"done\".*\"reply_to\": \"$I\"" "$S/room" | cut -d: -f1)
    ax=$(grep -n "\"kind\": \"ack\".*\"reply_to\": \"$X\"" "$S/room" | head -1 | cut -d: -f1)
    ok "b integrate after both children" '[ -n "$ai" ] && [ "$ai" -gt "$d1" ] && [ "$ai" -gt "$d2" ]'
    [ "$CASE" = b ] && ok "b dep-on-root after integrate"   '[ -n "$ax" ] && [ "$ax" -gt "$di" ] && grep -q "final	$X	done" "$S/sup.log"'
    ok "b splitter not held"             '! grep -q "holding $R" "$S/room"'
    [ "$CASE" = d ] && {
        summ() { ssh -o BatchMode=yes "${HUBS%%,*}" "cat /var/lib/agent-room/$C1.jsonl" |
                 grep '"to": "human"' | grep -c '"kind": "review".*tree final'; }
        ok "d joined=[] after integrate" 'bin/room.sh rooms | grep "\"chan\": \"$C1\"" | grep -q "\"joined\": \[\]"'
        ok "d one summary"               '[ "$(summ)" = 1 ]'
        setsid bin/room-dispatch.py "$C1" --watch >"$S/d2.log" 2>&1 & RP=$!
        await "$S/d2.log" "live	$C1"; kill -- -"$RP"
        ok "d still one after restart"   '[ "$(summ)" = 1 ]'
        ok "d supervisor would skip now" 'bin/room-dispatch.py --all | grep -q "^$C1	0	"'
        reg=$(ssh -o BatchMode=yes "${HUBS%%,*}" "cat $ORCH_REGISTRY 2>/dev/null" | grep -c '"event": "dispatched"')
        rel=$(ssh -o BatchMode=yes "${HUBS%%,*}" "cat $ORCH_REGISTRY 2>/dev/null" | grep -c '"event": "released"')
        ok "d no unreleased slot"        '[ "$reg" = "$rel" ]'
    }
    echo "--- sup"; cat "$S/sup.log"
    [ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }
    exit
}

fake "$FAKE" "$C1" "$S/fake1.out"
setsid bin/room-dispatch.py --all --watch >"$S/sup.log" 2>&1 & SP=$!
await "$S/sup.log" "\[$C1\].*supervise: start"
ok "a1 only scratch channels" '! grep -qE "^\[(fleet|room_implment|session_top)\]" "$S/sup.log"'
T1=$(task "$C1" "s40 a: no-op")
await "$S/sup.log" "\[$C1\].*\(final	$T1\|no worker for $T1\)"
ok "a1 done by the fake"      'grep -q "final	$T1	done by=$FAKE" "$S/sup.log"'

# a2: a channel created AFTER the supervisor started
fake "$FAKE2" "$C2" "$S/fake2.out"
await "$S/sup.log" "\[$C2\].*supervise: start"
T2=$(task "$C2" "s40 a2: no-op")
await "$S/sup.log" "\[$C2\].*\(final	$T2\|no worker for $T2\)"
ok "a2 late channel done"     'grep -q "final	$T2	done by=$FAKE2" "$S/sup.log"'

# a3: a skip-matching channel with a member gets no child.  Barrier event:
# after C3's join, delete C2 -> its stop line proves C3's event was handled.
ROOM_FROM=s40x bin/room.sh -c "$C3" post join 's40 skip' >/dev/null
for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/$C2.jsonl"; done
await "$S/sup.log" "\[$C2\].*supervise: stop"
ok "a3 skip channel no child" '! grep -q "^\[$C3\]" "$S/sup.log"'
bin/room-dispatch.py --all | grep -E "^s40" > "$S/table"
ok "a3 table run/skip"        'grep -q "^$C1	1	run" "$S/table" && grep -q "^$C3	1	skip" "$S/table"'

echo "--- sup"; cat "$S/sup.log"; echo "--- table"; cat "$S/table"
[ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }

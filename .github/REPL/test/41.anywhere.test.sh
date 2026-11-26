#!/usr/bin/env bash
# plan 41 tests.  bash .github/REPL/41.anywhere.test.sh c3
#   c3: repo-agnostic dispatch (41-D3/D4).  A scratch repo /workspace/s41repo.$$
#       with a plan at x/p.org.txt; a fake joined from INSIDE it, no --repos.
#       A `to any` task repo=s41repo.$$@master ref=x/p.org.txt@<sha>:
#       join repos=[s41repo.$$], wake prompt names the repo dir, the fake's
#       `next` passes the gate there, done by=fake.  Then offline (fl stubbed,
#       ROOM_GATE_STUB as 40 test c): spawn's gate row + slot start name the dir.
# Reuses 40.swarm.test.sh's fake (36.u3.fake-copilot.py) and supervisor.
# No sleep/timeout (R-AWAIT): every wait is `tail -F | grep -m1` on a log.
set -u
cd "$(dirname "$0")/../../.."
CASE=${1:-c3}
case "$CASE" in c3) ;; *) echo "usage: $0 c3"; exit 2;; esac
N=$$ S=/tmp/s41test.$N; mkdir -p "$S"
C1=s41.$N R=s41repo.$N WS=${ROOM_WS:-/workspace} RD=${ROOM_WS:-/workspace}/s41repo.$N
export ORCH_REGISTRY=/var/lib/orch/s41test.$N.jsonl
export ROOM_DISPATCH_SKIP="^(?!s41\\.$N\$)"          # only THIS run's chan
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
FAKE=s41fake-$N CL=$PWD
fails=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
await() { grep -m1 -q -- "$2" < <(tail -n +1 -F "$1" 2>/dev/null); }
cleanup() {
    [ -n "${SP:-}" ] && kill -- -"$SP" 2>/dev/null
    tmux kill-session -t "=$FAKE:" 2>/dev/null
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/$C1.jsonl* $ORCH_REGISTRY $ORCH_REGISTRY.lock"; done
    s=$(sed -n 's/^FAKE sid=//p' "$S/fake.out" 2>/dev/null)
    [ -n "${S41KEEP:-}" ] && [ -n "$s" ] && cp ~/.copilot/session-state/"$s"/events.jsonl "$S/events.jsonl"
    [ -n "$s" ] && rm -rf ~/.copilot/session-state/"$s"
    rm -f "${ROOM_DIR:-/var/lib/agent-room}"/.wake/"$FAKE"
    pkill -f "tail -n +1 -F $S" 2>/dev/null
    [ -n "${S41KEEP:-}" ] && cp -r "$S" "$S41KEEP"
    rm -rf "$S" "$RD"
}
trap cleanup EXIT

# scratch task repo: one commit, one plan at a non-.github/REPL path
mkdir -p "$RD/x" && git -C "$RD" init -q -b master && echo '* p' > "$RD/x/p.org.txt"
git -C "$RD" add x/p.org.txt && git -C "$RD" -c user.name=s41 -c user.email=s41@x commit -qm p
SHA=$(git -C "$RD" rev-parse --short HEAD)

tmux new-session -d -s "$FAKE" -c "$RD" -e ROOM_FROM="$FAKE" \
    "room -c $C1 post join 's41 fake up' --tier wsl >/dev/null; exec python3 $CL/.github/REPL/test/36.u3.fake-copilot.py > $S/fake.out 2>&1"
await "$S/fake.out" "FAKE sid="
setsid bin/room-dispatch.py --all --watch >"$S/sup.log" 2>&1 & SP=$!
await "$S/sup.log" "\[$C1\].*supervise: start"
T=$(ROOM_FROM=s41test-human bin/room.sh -c "$C1" post task "s41 c3" --ref "x/p.org.txt@$SHA" \
    --repo "$R@master" --needs '{"tier":"wsl"}' --done-when true)
await "$S/sup.log" "\[$C1\].*\(final	$T\|no worker for $T\)"
ssh -o BatchMode=yes "${HUBS%%,*}" "cat /var/lib/agent-room/$C1.jsonl" > "$S/room"
ok "c3 join repos=[$R]"        'grep "\"kind\": \"join\"" "$S/room" | grep -q "\"repos\": \[\"$R\"\]"'
ok "c3 prompt names $RD"       'grep -q "In $RD run: room -c $C1 next" ~/.copilot/session-state/"$(sed -n "s/^FAKE sid=//p" "$S/fake.out")"/events.jsonl'
ok "c3 next returned the task" 'grep -q "^NEXT {.*\"id\": \"$T\"" "$S/fake.out"'
ok "c3 done by=fake"           'grep -q "final	$T	done by=$FAKE" "$S/sup.log"'

# 2nd run, offline: no joined member -> spawn; gate + slot start name RD
ROOM_GATE_STUB=bx1:0:0 RD=$RD R=$R SHA=$SHA python3 - > "$S/spawn" <<'PY'
import asyncio, importlib.util, os, sys
sys.path.insert(0, "bin"); import room
s = importlib.util.spec_from_file_location("rd", "bin/room-dispatch.py"); rd = importlib.util.module_from_spec(s)
s.loader.exec_module(rd)
class F:
    SLOT_CAP = 4
    GATE_SH = "cd /workspace/cluster 2>/dev/null || { echo repo=absent; exit 0; }\n"
    def _island_of(self): return {"bx1": "main"}
    async def _gate(self, h, sh=GATE_SH): print("GATESH", sh.split("\n")[0]); return {"reach": True}
    def _refuse(self, g, excel): return ""
    async def _on(self, h, c):
        if "git pull" in c: print("PULL", c)
        return 0, "[]" if "sessions" in c else ""
    async def _pr(self, *a, env=None):
        if a[:2] == ("slot", "start"): print("START", a[3], "PLAN_REPO=" + (env or {}).get("PLAN_REPO", "-"))
        if a[:2] == ("slot", "name"): print("NAME", *a[2:])
        return 1, ""
d = rd.Dispatcher(room, F(), ["bx1"], False)
d.st = {"T": {"task": {"ref": f"x/p.org.txt@{os.environ['SHA']}", "repo": os.environ["R"] + "@master",
                       "needs": {"tier": "wsl"}}}}
asyncio.run(d.spawn("T"))
PY
ok "c3 spawn gate row names $RD"  'grep -q "^bx1	gate	T	admit repo=$RD " "$S/spawn" && grep -q "^GATESH cd $RD " "$S/spawn"'
ok "c3 spawn pull+start in $RD"   'grep -q "^PULL cd $RD &&" "$S/spawn" && grep -q "^START x/p.org.txt PLAN_REPO=$RD$" "$S/spawn" && grep -q "^NAME bx1 $R p T$" "$S/spawn"'
echo "--- sup"; cat "$S/sup.log"; echo "--- spawn"; cat "$S/spawn"
[ "$fails" = 0 ] && echo "ALL PASS" || { echo "FAILED $fails"; exit 1; }

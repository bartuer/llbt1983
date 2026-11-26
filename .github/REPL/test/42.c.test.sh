#!/usr/bin/env bash
# plan 42 C.4: no orphans (G3).
#   c1  author `failed` on an OPEN task -> closed; its dependent unblocks.
#       Control: `failed` from a non-author non-claimant leaves it open.
#   c2  hold() on a fake: spawned to slot S, claimed by W -> stop_slot(T,"lost")
#       once; claimed by S -> no call.
#   c3  trailing compaction after turn_end, aged -> WAIT (41 G.1 test g1).
set -u
cd "$(dirname "$0")/../../.."
N=$$ C=s42c.$N.test
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
cleanup() { for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/$C.jsonl*" 2>/dev/null; done; }
trap cleanup EXIT
fails=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
R() { ROOM_FROM=${WHO:-s42c-author-$N} bin/room.sh -c "$C" "$@"; }
task() { R post task "$1" --ref none --repo cluster@master --needs '{"tier":"wsl"}' --done-when true "${@:2}"; }
state() { R tasks 2>/dev/null | awk -v t="$1" '$0 ~ t {print; exit}'; }

T=$(task "s42c T") D=$(task "s42c D" --deps "$T") X=$(task "s42c X")
R post failed "superseded" --reply-to "$T" >/dev/null
WHO=s42c-other-$N R post failed "not mine" --reply-to "$X" >/dev/null
ok "c1 author failed on open T -> closed"  'state "$T" | grep -qw closed'
ok "c1 dependent D no longer blocked"      '! state "$D" | grep -q "blocked"'
ok "c1 control: stranger failed -> open"   'state "$X" | grep -qw open'

python3 - <<'PY' > /tmp/s42c.$N.c2; c2=$?
import asyncio, importlib.util, sys
sys.path.insert(0, "bin"); import room
s = importlib.util.spec_from_file_location("rd", "bin/room-dispatch.py"); rd = importlib.util.module_from_spec(s)
s.loader.exec_module(rd)
class F:
    SLOT_CAP = 4
    def _island_of(self): return {"bx1": "main"}
class W:                              # a Watch whose session ends its turn at once
    def __init__(self, *a): self.q = asyncio.Queue(); self.sid = "sid"
    async def start(self): self.q.put_nowait("IDLE"); return {}
    def stop(self): pass
rd.Watch = W
def run(claimant):
    d = rd.Dispatcher(room, F(), ["bx1"], False)
    d.st = {"T": {"task": {"from": "a"}, "state": "claimed", "by": claimant}}
    d.reg_rows = [{"unit": "T", "event": "dispatched", "box": "bx1", "slot": "S", "sid": "sid"}]
    calls = []
    async def stop_slot(tid, why): calls.append((tid, why)); d.st["T"]["state"] = "done"
    async def reclaim(*a): d.st["T"]["state"] = "done"
    d.stop_slot, d.reclaim = stop_slot, reclaim
    d.joined = lambda: {claimant: {"tmux": claimant, "box": "bx1"}}
    d.host_of = lambda j: "bx1"
    d.lock = d.unlock = lambda *a: None
    d.refresh = lambda: None
    asyncio.run(d.hold("T"))
    return calls
print("W", run("W")); print("S", run("S"))
PY
ok "c2 foreign claimant -> stop_slot(T,lost) once" 'grep -qx "W \[('"'"'T'"'"', '"'"'lost'"'"')\]" /tmp/s42c.$N.c2'
ok "c2 own slot claimant -> no stop"               'grep -qx "S \[\]" /tmp/s42c.$N.c2'
[ $c2 = 0 ] || cat /tmp/s42c.$N.c2; rm -f /tmp/s42c.$N.c2

ok "c3 turn_end + compaction aged -> WAIT (41.g g1)" 'bash .github/REPL/test/41.g.test.sh 2>&1 | grep -q "^PASS.*g1 PROBE"'

echo "42.c: $fails fail(s)"; [ $fails = 0 ]

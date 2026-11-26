#!/usr/bin/env bash
# plan 54 :test_tool: -- cli-restore.py boot.heal, offline (scratch HOME + tmux).
#   54.boot.heal.sh [wlock] [heal] [lost] [lostall] [mark] [boot]   (no args = all)
#   wlock (A.2)  binding device+1 -> preflight moves lock+binding; matching
#                binding -> untouched; a live copilot of that HOME -> kept;
#                the two inlined copies (cli-restore / session-rescue) identical.
#   heal  (B.2)  fake copilot (52.fake-copilot.py) restored from a manifest
#                whose sid ends in session.error (502 retried) -> restore log
#                HEAL ... RESCUED; a FAKE_POISON sid with no good turn (ladder
#                cannot fix) -> HEAL ... FAILED and exactly ONE issue --to human
#                in scratch chan s54.$$.test (a second restore posts no second).
#   lost  (E.4)  CLI_RESTORE_BOOT fixed: last event boot-5s -> LOST; boot-2h ->
#                not; boot-5s held by a live process argv -> not; in manifest
#                -> not; no workspace.yaml (headless stub) -> not.  restore --lost --dry-run lists it; restore --lost
#                brings it into tmux (`--resume=SID`).
#   mark    (D.1) MARK older than btime (helix: /tmp on ext4, survives the
#                boot) -> save REFUSED, manifest kept; restore re-arms it.
#   lostall (E.3) `cli --all` (one-box CLI_IPS = PLAN_SELF, local probe): the
#                boot-5s sid's EXIT column reads LOST, boot-2h / manifest /
#                held do not; `room recover --dry-run` prints `-  LOST  box  1`
#                with the `cli-restore.py restore --lost` hint.
#   boot    (I.3) stub room (CLI_RESTORE_ROOM logs argv) + a stamp older than
#                btime: restore of 2 rows joined to 3 rooms -> exactly 1
#                `finding wsl-restart` to the reboot room + 1 `recover CHAN`
#                per joined room; a 2nd restore in the same boot -> 0 + 0;
#                --dry-run -> recover --dry-run, no finding, stamp untouched.
# Private HOME + TMUX_TMPDIR + PLAN_REGISTRY: touches no real session.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
CR="$R/bin/cli-restore.py" SR="$R/bin/session-rescue.py"
T=$(mktemp -d /tmp/54.XXXXXX) C=s54.$$.test
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
export HOME=$T TMUX_TMPDIR=$T SHELL=/bin/bash PLAN_REGISTRY=$T/reg \
       CLI_RESTORE_MARK=$T/mark CLI_RESTORE_CLI=/bin/true CLI_RESTORE_ROOM="$R/bin/room.sh" \
       CLI_RESTORE_RESCUE="$SR" RESCUE_WAIT_S=20 CLI_RESTORE_HEAL_S=20 CLI_ERR_CHAN=$C \
       CLI_RESTORE_BOOT_CHAN=$C CLI_RESTORE_STAMP=$T/stamp
unset TMUX
mkdir -p "$T/bin" "$T/.copilot/session-state"
: > "$T/stamp"   # I: other cases = same boot (no wsl-restart finding); case boot ages it
ln -s "$R/.github/REPL/test/52.fake-copilot.py" "$T/bin/copilot"
printf 'PS1="$ "\nexport PATH=%s/bin:$PATH\n' "$T" > "$T/.bashrc"
export PATH=$T/bin:$PATH
pass=0 fail=0 PIDS=
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
cleanup() {
    tmux kill-server 2>/dev/null
    [ -n "$PIDS" ] && kill $PIDS 2>/dev/null
    case " $* $CASES " in *heal*)
        for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/$C.jsonl*" 2>/dev/null; done ;; esac
    rm -rf "$T"; }
CASES=${*:-wlock heal lost lostall mark boot}
trap cleanup EXIT
newsid() { python3 -c 'import uuid;print(uuid.uuid4())'; }
# fx SID AGE_S_BEFORE_EPOCH EPOCH LASTTYPE [MSG] [CODE] [POISON]
fx() {
    mkdir -p "$T/.copilot/session-state/$1"
    python3 - "$T/.copilot/session-state/$1" "$@" <<'EOF'
import json, sys, time, uuid
d, sid, age, ep, last = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
msg = sys.argv[6] if len(sys.argv) > 6 else "boom"
code = int(sys.argv[7]) if len(sys.argv) > 7 and sys.argv[7] else None
poison = len(sys.argv) > 8 and sys.argv[8] == "1"
t = ep - age
ts = lambda x: time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(x)) + ".000Z"
ev, prev = [], None
def e(ty, **data):
    global prev
    i = str(uuid.uuid4()); ev.append({"type": ty, "data": data, "id": i, "parentId": prev, "timestamp": ts(t - 10 + len(ev))}); prev = i
e("session.start", sessionId=sid, selectedModel="fake-model")
if poison:
    e("user.message", content="POISON"); e("assistant.turn_start")
    e("assistant.message", content="", toolRequests=[]); e("assistant.turn_end")
else:
    e("user.message", content="work")
if last == "session.error":
    e("session.error", errorType="query", message=msg, statusCode=code)
else:
    e(last)
ev[-1]["timestamp"] = ts(t)
open(d + "/events.jsonl", "w").write("".join(json.dumps(x) + "\n" for x in ev))
open(d + "/workspace.yaml", "w").write("id: %s\ncwd: %s\nname: lost.%s:x\n" % (sid, "/tmp", sid[:8]))
EOF
}

# ---------------------------------------------------------------- wlock (A.2)
case_wlock() {
    local d=$T/.copilot dev ino lino o
    a=$(sed -n '/^# ---- wlock/,/^# ---- end wlock/p' "$CR" | md5sum) b=$(sed -n '/^# ---- wlock/,/^# ---- end wlock/p' "$SR" | md5sum)
    ok wlock-one-function "$a" "$b"
    plant() {  # plant DELTA -> lock + binding pinning (dev+DELTA)
        rm -f "$d"/.mcp-writer.*; : > "$d/.mcp-writer.lock"
        read -r dev ino < <(stat -c '%d %i' "$d"); lino=$(stat -c %i "$d/.mcp-writer.lock")
        printf '{"root":{"platform":"unix","device":%d,"inode":%d},"lock":{"platform":"unix","device":%d,"inode":%d}}' \
            $((dev+$1)) "$ino" $((dev+$1)) "$lino" > "$d/.mcp-writer.binding"; }
    plant 1
    o=$(python3 "$CR" wlock)
    ok wlock-stale-moved "$(grep -c "stale dev=$((dev+1))->$dev .*-> moved .mcp-writer.lock .mcp-writer.binding" <<<"$o")" 1
    ok wlock-stale-both-gone "$(ls -A "$d" | grep -c '^\.mcp-writer\.\(lock\|binding\)$')" 0
    ok wlock-stale-aside "$(ls -A "$d" | grep -c '^\.mcp-writer\..*\.stale\.')" 2
    plant 0
    ok wlock-match-ok "$(python3 "$CR" wlock | awk '{print $2}')" ok
    ok wlock-match-untouched "$(ls -A "$d" | grep -c '^\.mcp-writer\.\(lock\|binding\)$')" 2
    plant 1
    tail -f /dev/null | copilot --model m >/dev/null 2>&1 & PIDS="$PIDS $!"
    for _ in $(seq 50); do pgrep -f "$T/bin/copilot" >/dev/null && break; inotifywait -qq -t 1 -r "$d/session-state" 2>/dev/null; done
    o=$(python3 "$CR" wlock)
    ok wlock-live-kept "$(grep -c 'stale .* -> kept: copilots alive' <<<"$o")" 1
    ok wlock-live-untouched "$(ls -A "$d" | grep -c '^\.mcp-writer\.\(lock\|binding\)$')" 2
    pkill -f "$T/bin/copilot"; wait 2>/dev/null
    plant 1
    ok rescue-uses-preflight "$(grep -c 'say(wlock_preflight(HOME' "$SR")" 1
    rm -f "$d"/.mcp-writer.*
}

# ---------------------------------------------------------------- heal (B.2)
restore_one() {  # restore_one NAME SID [ENV...] -> restore log on stdout
    local n=$1 s=$2; shift 2
    printf '%s|/tmp|%s|fake-model|-|ghe\n' "$n" "$s" > "$T/manifest.$n"
    tmux kill-server 2>/dev/null
    env "$@" CLI_RESTORE_MANIFEST="$T/manifest.$n" python3 "$CR" restore 2>&1
}
case_heal() {
    local now s1 s2 o n
    now=$(date +%s)
    s1=$(newsid); fx "$s1" 0 "$now" session.error 'Failed to get response from the AI model; retried 5 times' 502
    o=$(restore_one h1 "$s1")
    ok heal-wlock-first "$(grep -m1 -o '^WLOCK\|^RESTORE' <<<"$o")" WLOCK
    ok heal-rescued "$(grep -c '^HEAL .*h1 last=session.error -> RESCUED rung=1' <<<"$o")" 1
    ok heal-result "$(grep -o 'heal=[^ ]*' <<<"$o")" "heal=RESCUED:1"
    s2=$(newsid); fx "$s2" 0 "$now" session.error 'No response was returned. Send your message again' '' 1
    o=$(restore_one h2 "$s2" FAKE_POISON=1)
    ok heal-poison-failed "$(grep -c '^HEAL .*h2 last=session.error -> FAILED' <<<"$o")" 1
    ok heal-issue-posted "$(grep -c "^ROOM .*h2 issue $C rc=0" <<<"$o")" 1
    o=$(restore_one h2 "$s2" FAKE_POISON=1)     # same ERR episode: no 2nd issue
    ok heal-issue-dedup "$(grep -c "already posted" <<<"$o")" 1
    n=$(ROOM_FROM=s54-reader python3 "$R/bin/room.py" -c "$C" read --all 2>/dev/null |
        python3 -c 'import sys,json;print(sum(1 for l in sys.stdin if (m:=json.loads(l))["kind"]=="issue" and m["to"]=="human" and "cli h2 --rescue" in m["body"]))')
    ok heal-exactly-one-issue "$n" 1
}

# ---------------------------------------------------------------- lost (E.4)
case_lost() {
    local B=1790000000 a b c m o st
    export CLI_RESTORE_BOOT=$B CLI_RESTORE_MANIFEST=$T/manifest.lost CLI_RESTORE_HEAL_S=2
    a=$(newsid) b=$(newsid) c=$(newsid) m=$(newsid)
    fx "$a" 5 $B session.shutdown; fx "$b" 7200 $B session.shutdown
    fx "$c" 5 $B assistant.turn_end; fx "$m" 5 $B session.shutdown
    printf 'x|/tmp|%s|fake-model|-|ghe\n' "$m" > "$CLI_RESTORE_MANIFEST"
    st=$(newsid); fx "$st" 5 $B session.shutdown; rm "$T/.copilot/session-state/$st/workspace.yaml"   # headless stub (cj06)
    python3 -c 'import time;time.sleep(1e5)' "$c" & PIDS="$PIDS $!"
    o=$(python3 "$CR" lost)
    ok lost-boot-5s "$(grep -c "^root $a lost_${a:0:8}_x /tmp fake-model$" <<<"$o")" 1
    ok lost-boot-2h-not "$(grep -c "$b" <<<"$o")" 0
    ok lost-held-not "$(grep -c "$c" <<<"$o")" 0
    ok lost-manifest-not "$(grep -c "$m" <<<"$o")" 0
    ok lost-stub-not "$(grep -c "$st" <<<"$o")" 0
    ok lost-count "$(grep -o '^LOST *[0-9]*' <<<"$o" | awk '{print $2}')" 1
    ok lost-window "$(python3 "$CR" lost --window 3 | grep -c "$a")" 0
    o=$(python3 "$CR" restore --lost --dry-run)
    ok lost-dry "$(grep -c "^DRY .*restore lost_${a:0:8}_x cwd=/tmp sid=$a" <<<"$o")" 1
    ok lost-dry-no-tmux "$(tmux has-session -t "=lost_${a:0:8}_x" 2>/dev/null && echo yes || echo no)" no
    tmux kill-server 2>/dev/null
    o=$(CLI_RESTORE_LOST_LAUNCHER=ghe python3 "$CR" restore --lost)
    ok lost-restored "$(grep -c "^RESTORE .*lost_${a:0:8}_x cwd=/tmp sid=$a" <<<"$o")" 1
    ok lost-in-tmux "$(pgrep -f "copilot.*--resume=$a" >/dev/null && tmux has-session -t "=lost_${a:0:8}_x" && echo yes)" yes
    ok lost-then-not-lost "$(python3 "$CR" lost | grep -c "$a")" 0
    unset CLI_RESTORE_BOOT CLI_RESTORE_MANIFEST
}

# ---------------------------------------------------------------- lostall (E.3)
case_lostall() {
    local B a b c m o bx=s54box
    a=$(newsid) b=$(newsid) c=$(newsid) m=$(newsid)
    B=$(( $(date +%s) - 60 ))         # inside CLI_ALL_DAYS: find -mmin sees the fixture mtime (now)
    fx "$a" 5 $B session.shutdown; fx "$b" 7200 $B session.shutdown
    fx "$c" 5 $B assistant.turn_end; fx "$m" 5 $B session.shutdown
    printf 'x|/tmp|%s|fake-model|-|ghe\n' "$m" > "$T/manifest.all"
    python3 -c 'import time;time.sleep(1e5)' "$c" & PIDS="$PIDS $!"
    printf '{"regions":{"r":{"boxes":{"%s":"127.0.0.1"}}}}\n' "$bx" > "$T/ips.json"
    o=$(CLI_RESTORE_BOOT=$B CLI_RESTORE_MANIFEST=$T/manifest.all CLI_IPS=$T/ips.json PLAN_SELF=$bx \
        ROOMS_JSON=/dev/null bash "$R/bin/cli-sessions.sh" --all)
    ok all-lost "$(grep -c "^$bx  *lost\.${a:0:8}:x .* LOST " <<<"$o")" 1
    ok all-lost-f9 "$(grep -c "|lost\.${a:0:8}:x|.*|LOST$" "$T/reg.all")|$(grep -c "|LOST$" "$T/reg.all")" "1|1"
    ok all-2h-exit "$(grep "lost\.${b:0:8}:x" <<<"$o" | grep -c LOST)" 0
    ok all-manifest-exit "$(grep "lost\.${m:0:8}:x" <<<"$o" | grep -c LOST)" 0
    ok all-held-exit "$(grep "lost\.${c:0:8}:x" <<<"$o" | grep -c LOST)" 0
    o=$(ROOM_LIVE_REG=$T/reg "$R/bin/room.sh" recover "$C" --dry-run 2>&1)
    ok recover-lost "$(grep -cP "^-\tLOST\t$bx\t1\t.*cli-restore.py restore --lost" <<<"$o")" 1
}

# ---------------------------------------------------------------- mark (D.1)
case_mark() {
    local m=$T/manifest.mark o
    export CLI_RESTORE_MANIFEST=$m
    printf 'keep|/tmp|-|-|-|h\n' > "$m"
    touch -d '2 hours ago' "$CLI_RESTORE_MARK"
    o=$(CLI_RESTORE_BOOT=$(date -d '1 hour ago' +%s) python3 "$CR" save)
    ok mark-stale-refused "$(grep -c REFUSED <<<"$o")|$(cat "$m")" "1|keep|/tmp|-|-|-|h"
    o=$(CLI_RESTORE_BOOT=$(date -d '3 hours ago' +%s) python3 "$CR" save)
    ok mark-this-boot-saves "$(grep -c REFUSED <<<"$o")" 0
    unset CLI_RESTORE_MANIFEST
}

# ---------------------------------------------------------------- boot (I.3)
case_boot() {
    local L=$T/room.log st=$T/stamp o
    printf '#!/bin/sh\necho "$ROOM_FROM|$*" >> %s\ncase "$1" in recover) printf "%%s\\trecover: reopened=0 rescued=0\\n" "$2";; esac\n' "$L" > "$T/room-stub"
    chmod +x "$T/room-stub"
    export CLI_RESTORE_ROOM=$T/room-stub CLI_RESTORE_STAMP=$st CLI_RESTORE_BOOT_CHAN=reboot CLI_RESTORE_MANIFEST=$T/manifest.boot \
           CLI_RESTORE_BOOT=$(date -d '1 hour ago' +%s)
    printf 'b1|/tmp|-|-|ra,rb|h\nb2|/tmp|-|-|rb,rc|h\n' > "$CLI_RESTORE_MANIFEST"
    touch -d '2 hours ago' "$st"
    : > "$L"; tmux kill-server 2>/dev/null
    o=$(python3 "$CR" restore --dry-run 2>&1)
    ok boot-dry-recover "$(grep -c '^|recover r[abc] --dry-run$' "$L")|$(grep -c finding "$L")" "3|0"
    ok boot-dry-stamp-kept "$(find "$st" -mmin +60 | wc -l)" 1
    : > "$L"; tmux kill-server 2>/dev/null
    o=$(python3 "$CR" restore 2>&1)
    ok boot-1-finding "$(grep -c '^cli-restore@.*|-c reboot post finding wsl-restart box=.* up=.* restored=2 recovered=3$' "$L")" 1
    ok boot-finding-total "$(grep -c ' post finding' "$L")" 1
    ok boot-recover-per-room "$(grep '^|recover ' "$L" | sort | tr '\n' ' ')" "|recover ra |recover rb |recover rc "
    ok boot-log "$(grep -c "^RECOVER *ra recover: reopened=0" <<<"$o")" 1
    : > "$L"; tmux kill-server 2>/dev/null
    o=$(python3 "$CR" restore 2>&1)
    ok boot-2nd-run-0 "$(grep -c ' post finding' "$L")|$(grep -c '^|recover ' "$L")|$(grep -c "^BOOT *same boot" <<<"$o")" "0|0|1"
    unset CLI_RESTORE_ROOM CLI_RESTORE_STAMP CLI_RESTORE_MANIFEST CLI_RESTORE_BOOT
}

for c in $CASES; do echo "== $c"; "case_$c"; done
echo "54.boot.heal: $pass PASS $fail FAIL"
[ $fail = 0 ] && echo "ALL PASS"
exit $fail

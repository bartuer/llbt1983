#!/usr/bin/env bash
# plan 50 E.1 -- a box survives `wsl --shutdown` with NO RestartManager event.
#   usage: 50.reboot.survive.sh BOX      (run from ANOTHER box: BOX dies mid-test)
# PASS prints `PASS 50 BOX back=<s>s sessions=n/n hubs=equal`.
#   G.1 back   : ssh BOX true within 8 min (only the fleet-vm-boot tick revives it)
#   G.3 sessions: every tmux session (name|sid) in the pre-shutdown manifest is
#                back, sid re-derived by `cli-restore.py save` from the live pane
#   G.2 hubs   : the 3 island hubs hold the same id set for channel t50
set -u
BOX=${1:?usage: $0 BOX}
CH=t50
HUBS="cj00wsl c00wsl c16wsl"
CR=/usr/local/sbin/cli-restore.py
S() { timeout 60 ssh -o ConnectTimeout=10 -o BatchMode=yes "$BOX" "$@"; }
fail() { echo "FAIL 50 $BOX $*"; exit 1; }
[ "$(hostname)" != "$(S hostname 2>/dev/null)" ] || fail "run from another box"
# MEASURED c13 2026-10-01: a FAILED run left t50-cop holding a real session's
# sid; cli-restore then restored it as `t50-cop` (room identity lost).  Kill the
# test sessions on EVERY exit, not only on PASS (the sid's state survives).
trap "S 'tmux kill-session -t =t50-sh; tmux kill-session -t =t50-cop' >/dev/null 2>&1" EXIT

#   54 D.2 env: T50_SID=<sid> resume THAT sid in t50-cop (default: newest --
#     which on a box with a live copilot is ITS sid: two CLIs on one session);
#     T50_STALE_BINDING=1 plant ~/.copilot/.mcp-writer.{lock,binding} pinning
#     device+1 just before the shutdown, then require `WLOCK stale .. -> moved`
#     in this boot's cli-restore.service journal.
# 1. record: a shell session + (if any sid exists) an idle copilot, then save
sid=${T50_SID:-$(S 'ls -t /root/.copilot/session-state 2>/dev/null | head -1')}
S "tmux has-session -t =t50-sh 2>/dev/null || tmux new-session -d -s t50-sh -c /tmp
   if [ -n '$sid' ] && ! tmux has-session -t =t50-cop 2>/dev/null; then
     tmux new-session -d -s t50-cop -c /tmp
     tmux send-keys -t t50-cop: 'copilot --model claude-opus-5-5 --allow-all --resume=$sid' Enter; sleep 20; fi
   python3 $CR save-all >/dev/null" || fail "setup"
before=$(S "for m in /root/.copilot/tmux-manifest /home/*/.copilot/tmux-manifest; do
   [ -s \$m ] && cut -d'|' -f1,3 \$m | sed \"s|^|\$m:|\"; done | sort")
n=$(printf '%s\n' "$before" | grep -c .)
[ "$n" -gt 0 ] || fail "empty manifest"
printf '%s\n' "$before" | grep -q 't50-cop|[0-9a-f]\{8\}-' || fail "t50-cop has no copilot sid (copilot did not start)"
S "room -c $CH post progress 't50 pre-shutdown $(date -u +%FT%TZ)'" >/dev/null || fail "room post"

if [ "${T50_STALE_BINDING:-0}" = 1 ]; then
  S 'd=/root/.copilot; [ -e $d/.mcp-writer.lock ] || : > $d/.mcp-writer.lock
     read -r dev ino < <(stat -c "%d %i" $d); lino=$(stat -c %i $d/.mcp-writer.lock)
     printf "{\"root\":{\"platform\":\"unix\",\"device\":%d,\"inode\":%d},\"lock\":{\"platform\":\"unix\",\"device\":%d,\"inode\":%d}}" \
       $((dev+1)) $ino $((dev+1)) $lino > $d/.mcp-writer.binding' || fail "plant binding"
fi
# 59 B.3: announce the planned disruption BEFORE it happens, so svc-reconcile
# posts no repair task for this box while it is down (the c07 04:04Z incident).
# Posted from THIS (surviving) box: the box under test is about to die.
MB=${BOX%wsl}; MB=${MB%u}
room -c repair post maint "box=$MB until=+15m t50 wsl --shutdown" >/dev/null || fail "room post maint"
# the reboot room owns boot/session incidents: tell it too (c13 05:14Z went unseen)
room -c reboot post maint "box=$MB until=+15m t50 wsl --shutdown (planned)" >/dev/null || fail "room post maint reboot"
boot0=$(S 'cat /proc/sys/kernel/random/boot_id') && [ -n "$boot0" ] || fail "boot_id read"  # empty boot0 = false 'back' at +20s
# 2. shutdown from Windows: no RestartManager 10003 -> only the tick revives it
S '/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -c "Start-Process wsl.exe --shutdown"' >/dev/null 2>&1
t0=$(date +%s); sleep 20
# control = a NEW boot_id, not "unreachable at +20s": MEASURED c13 2026-10-01
# down 05:14:41 -> booted 05:15:06 (25s), so the +20s probe raced the revive.
# 3. poll every 15s for a new boot_id, FAIL after 8 min                 -> G.1
until b=$(S 'cat /proc/sys/kernel/random/boot_id' 2>/dev/null) && [ -n "$b" ] && [ "$b" != "$boot0" ]; do
  [ $(( $(date +%s) - t0 )) -gt 480 ] && fail "not back in 8 min"
  sleep 15
done
back=$(( $(date +%s) - t0 ))

# 4. wait for restore (marker), re-derive name|sid from live panes       -> G.3
for i in $(seq 1 40); do S 'ls /tmp/cli-restore-0.done' >/dev/null 2>&1 && break; sleep 15; done
sleep 30   # copilot start + L-server wait; argv sid is enough (no turn needed)
after=$(S "python3 $CR save-all >/dev/null; for m in /root/.copilot/tmux-manifest /home/*/.copilot/tmux-manifest; do
   [ -s \$m ] && cut -d'|' -f1,3 \$m | sed \"s|^|\$m:|\"; done | sort")
k=$(comm -12 <(printf '%s\n' "$before") <(printf '%s\n' "$after") | grep -c .)
[ "$k" -eq "$n" ] || { comm -23 <(printf '%s\n' "$before") <(printf '%s\n' "$after") | sed 's/^/  lost /'; fail "sessions=$k/$n back=${back}s"; }

# 5. id sets on the 3 hubs equal                                         -> G.2
sums=$(for h in $HUBS; do timeout 60 ssh "$h" "f=/var/lib/agent-room/$CH.jsonl; [ -f \$f ] && python3 -c 'import json,sys;print(\"\\n\".join(sorted(json.loads(l)[\"id\"] for l in open(sys.argv[1]) if l.strip())))' \$f | md5sum | cut -c1-8"; done | sort -u)
[ "$(printf '%s\n' "$sums" | grep -c .)" -eq 1 ] || fail "hubs differ: $(echo $sums)"

# 6. plain `cli` knows the restored copilot without a manual --refresh  -> C.7
S 'cli --list' 2>/dev/null | grep -q 't50-cop' || fail "cli registry lacks t50-cop (C.7)"

# 7. :trap: restore is still HEALing (<= CLI_RESTORE_HEAL_S per sid) here.
# Killing t50-cop before its RESULT line makes heal see `nosession` -> FAILED
# -> a false `issue --to human` (MEASURED c07 2026-10-01T04:13Z, 20261001T041315Z-f4761a).
# journalctl -f is the event, not a clock (R-AWAIT).
S 'timeout 400 journalctl -b -u cli-restore.service -f -n all --no-pager 2>/dev/null | grep -m1 -q "RESULT"' \
  || echo "  (no RESULT in cli-restore journal within 400s)"
# 8. 54 D.2: the restore cleared the planted stale binding before any resume
wl=-
if [ "${T50_STALE_BINDING:-0}" = 1 ]; then
  wl=$(S 'journalctl -b -u cli-restore.service --no-pager 2>/dev/null | grep -m1 "WLOCK *stale .*-> moved"')
  [ -n "$wl" ] || fail "no 'WLOCK stale -> moved' in this boot's cli-restore journal"
  echo "  $wl"
  S 'journalctl -b -u cli-restore.service --no-pager 2>/dev/null | grep -E "HEAL|RESULT" | sed "s/^/  /"'
fi
S 'tmux kill-session -t =t50-sh; tmux kill-session -t =t50-cop' 2>/dev/null
echo "PASS 50 $BOX back=${back}s sessions=$k/$n hubs=equal cli=ok"

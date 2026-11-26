#!/usr/bin/env bash
# 34.session.fabric.test.sh -- plan 34 item 2.3 :test_tool:
#   start 5 slots on BOX, 6th REFUSED with a why-row; attach each from PEER
#   (shared, proven by list-clients on BOX); kill one CLI, `ls` says EXITED
#   by pane-read; G4 join both ways.  Cleans up its own slots.
# Usage: 34.session.fabric.test.sh <box> <peer>     (box = where slots run)
set -uo pipefail
BOX="${1:?box}"; PEER="${2:?peer}"
R=/workspace/cluster; S="$R/bin/orch-slot.sh"; PLAN=34.session.fabric.org.txt
export PLAN_MODEL="${PLAN_MODEL:-gpt-54-mini}" ORCH_PROMPT="${ORCH_PROMPT:-reply with only ANS= immediately followed by the product of 6 and 7}"
fail=0; ok() { printf 'PASS  %s\n' "$*"; }; bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
on() { ssh -o BatchMode=yes "$BOX" "$*"; }
# The PEER runs the tools from a /tmp copy: its checkout must stay clean
# (plan-route's dirty-tree guard) and this code may not be pushed yet.
ssh -o BatchMode=yes "$PEER" 'mkdir -p /tmp/orch34' && scp -q "$R/bin/plan-route.sh" "$R/bin/orch-slot.sh" "$PEER:/tmp/orch34/" \
  || { bad "ship tools to $PEER"; exit 1; }
PS=/tmp/orch34/orch-slot.sh
names=(); for i in 1 2 3 4 5 6; do names+=("$("$S" name "$BOX" cluster "${PLAN%.org.txt}" "t.$i")"); done
cleanup() { for n in "${names[@]}"; do on "tmux kill-session -t '=$n:'" 2>/dev/null; done; }
trap cleanup EXIT; cleanup

pre=$(on "tmux ls -F '#{session_name}' 2>/dev/null" | awk -F+ 'NF==4' | wc -l)
[ "$pre" -eq 0 ] || { bad "precondition: $BOX already holds $pre slot(s)"; exit 1; }

for i in 1 2 3 4 5; do "$S" start "$BOX" "$PLAN" "t.$i" || bad "start t.$i"; done
out=$("$S" start "$BOX" "$PLAN" t.6); rc=$?; echo "$out"
[ "$rc" -eq 1 ] && grep -q 'REFUSED.*5/5' <<<"$out" && ok "6th refused with reason" || bad "6th not refused (rc=$rc)"

# R-AWAIT: arm an EVENT before looking -- pipe-pane greps new output and
# signals `tmux wait-for`; the capture after arming closes the gap where
# READY printed before the pipe existed.  No clock anywhere.
for n in "${names[@]:0:5}"; do
  ch="r$RANDOM"
  on "tmux pipe-pane -o -t '=$n:' 'grep -m1 -q ANS=42 && tmux wait-for -S $ch';
      tmux capture-pane -p -t '=$n:' | grep -q ANS=42 && tmux wait-for -S $ch &
      tmux wait-for $ch; tmux pipe-pane -t '=$n:'" && ok "cli answered in $n"
done

"$S" ls "$BOX" | tee /tmp/34ls.$$
[ "$(grep -c ' running ' /tmp/34ls.$$)" -eq 5 ] && ok "ls: 5 running" || bad "ls: not 5 running"

# G4 both ways, for every slot.
for n in "${names[@]:0:5}"; do
  u=$("$S" sid "$n"); back=$(ssh -o BatchMode=yes "$PEER" "$PS who $u $BOX")
  [ "$back" = "$n" ] && ok "G4 $n <-> $u" || bad "G4 $n -> $u -> '$back'"
done

# Attach from PEER, shared: a client-attached hook signals each slot.
for n in "${names[@]:0:5}"; do
  ch="a$RANDOM"; on "tmux set-hook -t '=$n:' client-attached 'wait-for -S $ch'"
  ssh -o BatchMode=yes "$PEER" "tmux -L t34att new -d -s \"a\$RANDOM\" \"$PS attach '$n'\""
  on "tmux wait-for $ch; tmux set-hook -u -t '=$n:' client-attached"
  c=$(on "tmux list-clients -t '=$n:' -F '#{client_pid}' | wc -l")
  [ "$c" -ge 1 ] && ok "attached from $PEER: $n clients=$c" || bad "no client on $n"
done
ssh -o BatchMode=yes "$PEER" 'tmux -L t34att kill-server' 2>/dev/null

# Kill ONE CLI (not the session): ls must say EXITED by pane-read.
victim="${names[2]}"
pid=$(on "tmux display -p -t '=$victim:' '#{pane_pid}'")
cli=$(on "pgrep -P $pid")
on "kill -TERM $cli; tail --pid=$cli -f /dev/null"   # await the exit event
# the prompt returning is the pane-level event ls reads; await it too.
on "tmux capture-pane -p -t '=$victim:' | grep -qE '@.*:.*[#\\$]\$' || { ch=p\$RANDOM;
    tmux pipe-pane -o -t '=$victim:' \"grep -m1 -qE '@.*:' && tmux wait-for -S \$ch\"; tmux wait-for \$ch; tmux pipe-pane -t '=$victim:'; }"
"$S" ls "$BOX" | tee /tmp/34ls.$$
grep -F "$victim" /tmp/34ls.$$ | grep -q ' EXITED ' && ok "killed CLI -> EXITED ($victim)" || bad "victim not EXITED"
[ "$(grep -c ' running ' /tmp/34ls.$$)" -eq 4 ] && ok "others still running (4)" || bad "collateral"
on "tmux ls" | grep -qF "$victim" && ok "tmux ls still lists victim (why ls must pane-read)"
rm -f /tmp/34ls.$$
[ "$fail" -eq 0 ] && echo "VERDICT PASS" || echo "VERDICT FAIL"
exit "$fail"

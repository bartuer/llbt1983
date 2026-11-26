#!/usr/bin/env bash
# 37.cserver.service.test.sh -- :test_tool: for plan 37 4.4 (cserver as a service).
#   A  per box (R-FLEET): `copilot mcp get cserver` from cwd / is Source: User
#      for root AND the human (R-IDENTITY: two ~/.copilot).  One row per box.
#   B  LIVE: a BYOK `copilot -p` in a NON-cluster repo (no .github/mcp.json)
#      calls community_post and the id is on the primary hub.
#   C  hub: room-dispatch is active/enabled; kill -9 its MainPID -> systemd
#      restarts it (new pid), and the registry gains 0 `dispatched` rows.
# No sleep, no poll: C awaits systemd's own "Started" journal line (R-AWAIT).
# Usage: .github/REPL/37.cserver.service.test.sh [box ...]   (default: every
#        box in bin/fleet-ips.json)      LIVE=0 skips B.
set -uo pipefail
cd "$(dirname "$0")/../../.."
F=0; ok() { echo "PASS $*"; }; no() { echo "FAIL $*"; F=1; }
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=20 -o ControlMaster=no -o ControlPath=none)
HUBS="${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}"; HUB="${HUBS%%,*}"
boxes=("$@"); [ ${#boxes[@]} -gt 0 ] || mapfile -t boxes < <(
  jq -r '.regions[].boxes|to_entries[]|select(.value!=null and .value!="")|.key' bin/fleet-ips.json | sort -V)

# ---- A: per-box user-scope registration --------------------------------
PROBE='g() { "$@" bash -lc "cd / && copilot mcp get cserver" 2>/dev/null | grep -q "Source: User" && echo ok || echo NO; }
echo "root=$(g env) human=$(g runuser -u bazhou --)"'
row() {
  local b=$1 t="m${1#[cm]}wsl" out
  "${SSH[@]}" "$t" true 2>/dev/null || t="${b}wsl"
  out=$("${SSH[@]}" "$t" "$PROBE" 2>/dev/null) || out="UNREACHABLE"
  printf '%s\t%s\n' "$b" "$out"
}
export -f row; export PROBE; export SSH_S="${SSH[*]}"
A=$(printf '%s\n' "${boxes[@]}" | xargs -P8 -I{} bash -c 'SSH=($SSH_S); row {}' | sort -V)
printf '%s\n' "$A" | while IFS=$'\t' read -r b r; do
  case "$r" in "root=ok human=ok") echo "PASS A $b $r" ;; *) echo "FAIL A $b $r" ;; esac
done
n=$(printf '%s\n' "$A" | grep -c $'\troot=ok human=ok$')
[ "$n" = "${#boxes[@]}" ] && ok "A $n/${#boxes[@]} boxes root+human" || no "A $n/${#boxes[@]} boxes root+human"

# ---- B: LIVE post from a non-cluster cwd --------------------------------
if [ "${LIVE:-1}" = 1 ]; then
  # plan text names /workspace/dot-emacs; MEASURED 2026-09-26 it is on no box
  # probed (cj07 cj10 cj06), so take the first non-cluster repo present.
  for W in /workspace/dot-emacs /workspace/wwwrootsdx /workspace/lserver /tmp; do [ -d "$W" ] && break; done
  [ -e "$W/.github/mcp.json" ] || [ -e "$W/.mcp.json" ] && no "B $W has a workspace mcp.json -- not a user-scope test"
  src=$(cd "$W" && copilot mcp get cserver 2>/dev/null | sed -n 's/^ *Source: //p')
  [ "$src" = User ] && ok "B mcp get in $W -> Source: User" || no "B mcp get in $W -> Source: ${src:-none}"
  body="37.4.4 live $(date -u +%H%M%S)-$$"
  (cd "$W" && ROOM_FROM=cserver-svc-test bash -ic 'eval "$(grep -E "^export COPILOT_PROVIDER_(TYPE|BASE_URL|API_KEY)=" ~/.bashrc)"
    copilot --model claude-opus-5-5 --allow-all-tools -p "Call the cserver tool community_post with kind=finding, body=\"'"$body"'\", plan=37, wi=4.4. Do nothing else."' >/dev/null 2>&1)
  hit=$(ROOM_HUBS="$HUB" python3 bin/room.py read --all --peek 2>/dev/null | jq -r --arg b "$body" 'select(.body==$b) | .id')
  [ -n "$hit" ] && ok "B LIVE copilot -p in $W posted $hit via user-scope cserver (on $HUB)" || no "B LIVE: '$body' not on $HUB"
fi

# ---- C: the dispatcher survives kill -9 with 0 new placements -----------
C=$("${SSH[@]}" "$HUB" 'bash -s' 2>&1 <<'SH'
R=/var/lib/orch/registry.jsonl
d() { grep -c "\"event\": \"dispatched\"" "$R" 2>/dev/null || echo 0; }
st="$(systemctl is-active room-dispatch)/$(systemctl is-enabled room-dispatch)"
p0=$(systemctl show -p MainPID --value room-dispatch); n0=$(systemctl show -p NRestarts --value room-dispatch); d0=$(d)
cur=$(journalctl -u room-dispatch -n0 --show-cursor --no-pager | sed -n 's/^-- cursor: //p')
kill -9 "$p0"
grep -m1 -q "Started room-dispatch" < <(journalctl -u room-dispatch --after-cursor="$cur" -f --no-pager 2>/dev/null)
p1=$(systemctl show -p MainPID --value room-dispatch); n1=$(systemctl show -p NRestarts --value room-dispatch)
echo "state=$st pid=$p0->$p1 restarts=$n0->$n1 active=$(systemctl is-active room-dispatch) placements=$(( $(d) - d0 ))"
SH
)
echo "C $HUB $C"
case "$C" in state=active/enabled*) ok "C room-dispatch active/enabled on $HUB" ;; *) no "C state: $C" ;; esac
p0=$(sed -n 's/.*pid=\([0-9]*\)->.*/\1/p' <<<"$C"); p1=$(sed -n 's/.*pid=[0-9]*->\([0-9]*\) .*/\1/p' <<<"$C")
[ -n "$p1" ] && [ "$p1" != 0 ] && [ "$p1" != "$p0" ] && [[ $C == *active=active* ]] \
  && ok "C kill -9 $p0 -> systemd restarted it as $p1" || no "C not back: $C"
[[ $C == *placements=0 ]] && ok "C reattach: 0 new placements" || no "C placements: $C"
# the secondary hub must NOT run a second dispatcher (double placement)
s2=$("${SSH[@]}" "${HUBS#*,}" 'systemctl is-active room-dispatch' 2>/dev/null)
[ "$s2" != active ] && ok "C secondary hub ${HUBS#*,} has no dispatcher ($s2)" || no "C a 2nd dispatcher is active on ${HUBS#*,}"

[ "$F" = 0 ] && echo "ALL PASS" || echo "SOME FAIL"
exit "$F"

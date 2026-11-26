#!/usr/bin/env bash
# 36.cserver.test.sh -- :test_tool: for bin/cserver.py (plan 37 4.1, plan 36 B.4).
# Drives the stdio MCP over raw JSON-RPC against a SCRATCH room file, then
# (LIVE=1) has a real BYOK `copilot -p` call community_post.
# No sleep, no timeout: each step reads the server's reply line (R-AWAIT).
# Usage: .github/REPL/36.cserver.test.sh            # protocol checks
#        LIVE=1 .github/REPL/36.cserver.test.sh     # + a real CLI session
set -uo pipefail
cd "$(dirname "$0")/../../.."
unset ROOM_FILE ROOM_CHANNELS
export ROOM_DIR=/var/lib/agent-room/cserver-test.$$ ROOM_FROM=cserver-test
F=0; ok() { echo "PASS $*"; }; no() { echo "FAIL $*"; F=1; }
# scratch dir on EVERY hub (A.2 posts to all of them)
trap 'python3 -c "import sys,subprocess;sys.path.insert(0,\"bin\");import room;[subprocess.run(room.hub_argv(\"rm -rf $ROOM_DIR\",h,strict=False) or [\"true\"]) for h in room.HUBS]"' EXIT

rpc() { printf '%s\n' '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}' \
          '{"jsonrpc":"2.0","method":"notifications/initialized"}' "$@" | python3 bin/cserver.py; }
call() { printf '{"jsonrpc":"2.0","id":%s,"method":"tools/call","params":{"name":"%s","arguments":%s}}' "$1" "$2" "$3"; }

PK="RSA PRIV""ATE KEY"   # split so the repo's own key scanner does not trip on the test
OUT=$(rpc '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' \
          "$(call 2 community_post '{"kind":"finding","body":"cserver test","plan":"36"}')" \
          "$(call 3 community_read '{"all":true,"peek":true}')" \
          "$(call 4 community_post '{"kind":"nosuchkind","body":"x"}')" \
          "$(call 5 community_post "{\"kind\":\"finding\",\"body\":\"BEGIN $PK\"}")" \
          '{"jsonrpc":"2.0","id":6,"method":"nosuch/method"}' \
          "$(call 7 community_tasks '{}')" \
          "$(call 8 community_post '{"kind":"finding","body":"chan t2 only","chan":"t2"}')" \
          "$(call 9 community_read '{"all":true,"peek":true}')" \
          "$(call 10 community_read '{"all":true,"peek":true,"chan":"t2"}')" \
          "$(call 11 community_join '{"body":"serving","repos":"cluster,dot-emacs","chan":"jl"}')" \
          "$(call 12 community_read '{"all":true,"peek":true,"chan":"jl"}')" \
          "$(call 13 community_leave '{"why":"test done","chan":"jl"}')" \
          "$(call 14 community_read '{"all":true,"peek":true,"chan":"jl"}')" \
          "$(call 15 community_rooms '{}')" \
          "$(call 16 community_rooms '{"in":true}')")
j() { printf '%s\n' "$OUT" | jq -r "select(.id==$1) | $2"; }

[ "$(printf '%s\n' "$OUT" | wc -l)" = 17 ] && ok "0 one reply per request, none for the notification" || no "0 replies=$(printf '%s\n' "$OUT" | wc -l)"
[ "$(j 0 .result.protocolVersion)" = 2025-06-18 ] && ok "1 initialize echoes protocolVersion" || no "1 $(j 0 .)"
T=$(j 1 '[.result.tools[].name]|sort|join(",")')
[ "$T" = community_join,community_leave,community_next,community_post,community_read,community_rooms,community_tasks,community_wait ] && ok "2 tools/list = $T" || no "2 tools=$T"
K=$(j 1 '.result.tools[]|select(.name=="community_post").inputSchema.properties.kind.enum|join(",")')
KR=$(python3 -c 'import sys;sys.path.insert(0,"bin");import room;print(",".join(room.KINDS))')
[ "$K" = "$KR" ] && ok "3 post kind enum == room.KINDS ($K)" || no "3 enum=$K room=$KR"
ID=$(j 2 '.result.content[0].text')
[[ $ID =~ ^[0-9]{8}T[0-9]{6}Z-[0-9a-f]{6}$ ]] && [ "$(j 2 .result.isError)" = false ] && ok "4 post -> id $ID" || no "4 post: $(j 2 .)"
j 3 '.result.content[0].text' | jq -e --arg id "$ID" 'select(.id==$id and .from=="cserver-test")' >/dev/null && ok "5 read sees id on the hub" || no "5 read: $(j 3 .)"
[ "$(j 4 .result.isError)" = true ] && ok "6 bad kind -> isError" || no "6 $(j 4 .)"
[ "$(j 5 .result.isError)" = true ] && j 5 '.result.content[0].text' | grep -q secret && ok "7 secret tripwire -> isError" || no "7 $(j 5 .)"
[ "$(j 6 .error.code)" = -32601 ] && ok "8 unknown method -> -32601" || no "8 $(j 6 .)"
if python3 bin/room.py tasks --help >/dev/null 2>&1; then
  [ "$(j 7 .result.isError)" = false ] && ok "9 community_tasks rc=0 (B.1 landed)" || no "9 $(j 7 .)"
else
  echo "SKIP 9 community_tasks: room.py has no 'tasks' verb yet (plan 36 u2 B.1)"
fi

C2=$(j 8 '.result.content[0].text')
if ! j 9 '.result.content[0].text' | grep -q "$C2" && j 10 '.result.content[0].text' | jq -e --arg id "$C2" 'select(.id==$id and .chan=="t2")' >/dev/null; then
  ok "9b chan=t2 post seen on t2 only (A.1 via cserver)"
else no "9b chan: t2=$(j 10 .) fleet=$(j 9 .)"; fi

# join/leave: the opt-in the dispatcher's joined() reads (last join|leave per from)
j 12 '.result.content[0].text' | jq -e 'select(.kind=="join" and .from=="cserver-test" and .repos==["cluster","dot-emacs"] and (.tier|test("wsl|ctr")) and (.sid|length>0))' >/dev/null \
  && ok "9c community_join -> join line {tier,sid,repos}" || no "9c join: $(j 12 .)"
j 14 '.result.content[0].text' | jq -e 'select(.kind=="leave" and .why=="test done")' >/dev/null \
  && ok "9d community_leave -> leave line why=" || no "9d leave: $(j 14 .)"
JN=$(j 14 '.result.content[0].text' | jq -s '[.[]|select(.kind=="join" or .kind=="leave")]|reduce .[] as $m ({}; if $m.kind=="join" then .[$m.from]=1 else del(.[$m.from]) end)|length')
[ "$JN" = 0 ] && ok "9e after leave, joined set is empty" || no "9e joined=$JN"
RM=$(j 15 '.result.content[0].text')
printf '%s\n' "$RM" | jq -se 'map(.chan) as $c | ($c|index("jl")) and ($c|index("t2")) and ($c|index("fleet"))' >/dev/null \
  && ok "9f community_rooms lists fleet + scratch jl,t2" || no "9f rooms: $RM"
printf '%s\n' "$RM" | jq -se 'map(select(.chan=="jl"))[0] | .joined==[] and (.hubs|length>0) and .dispatched==[]' >/dev/null \
  && ok "9g rooms: jl joined=[] after leave, dispatched=[]" || no "9g rooms jl: $RM"

[ "$(j 16 '.result.content[0].text')" = "(joined in no room)" ] \
  && ok "9h community_rooms in=true: none after leaving jl (36 D.6)" || no "9h in: $(j 16 .)"

# 36 D.5: `room.sh in` / `list` -- a session in several rooms (join t2 + jl, leave jl)
bin/room.sh -c t2 post join "d5 test" >/dev/null
IN=$(bin/room.sh in -n | sort | tr '\n' ,)
[ "$IN" = "t2," ] && ok "11a room.sh in -n = t2 only (jl left)" || no "11a in=$IN"
bin/room.sh -c jl post join "d5 again" >/dev/null
IN=$(bin/room.sh in -n | sort | tr '\n' ,)
[ "$IN" = "jl,t2," ] && ok "11b two rooms: in -n = jl,t2" || no "11b in=$IN"
MI=$(rpc "$(call 1 community_rooms '{"in":true}')" | jq -r 'select(.id==1)|.result.content[0].text' | jq -r .chan | sort | tr '\n' ,)
[ "$MI" = "jl,t2," ] && ok "11b' community_rooms in=true = jl,t2 (MCP == room.sh in, 36 D.6)" || no "11b' mcp in=$MI"
[ -z "$(bin/room.sh in nobody.$$)" ] && ok "11c in <other name> = none" || no "11c"
LS=$(bin/room.sh list -n | sort | tr '\n' ,)
case "$LS" in *fleet,*jl,*t2,*) ok "11d list -n lists fleet,jl,t2";; *) no "11d list=$LS";; esac

if [ "${LIVE:-0}" = 1 ]; then
  body="cserver live $$"
  bash -ic 'eval "$(grep -E "^export COPILOT_PROVIDER_(TYPE|BASE_URL|API_KEY)=" ~/.bashrc)"
    copilot --model claude-opus-5-5 --allow-all-tools -p "Call the cserver tool community_post with kind=finding, body=\"'"$body"'\", plan=36. Do nothing else."' >/dev/null 2>&1
  printf '%s' "$(rpc "$(call 1 community_read '{"all":true,"peek":true}')")" | jq -r '.result.content[0].text' \
    | jq -e --arg b "$body" 'select(.body==$b)' >/dev/null && ok "10 LIVE copilot -p posted via cserver" || no "10 LIVE: line not on hub"
fi
[ $F = 0 ] && echo "ALL PASS" || { echo "SOME FAIL"; exit 1; }

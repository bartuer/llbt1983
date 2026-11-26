#!/usr/bin/env bash
# plan 52 A.2 + B.3 + G.3: session-rescue.py classify + rescue ladder (+content),
# and cli-sessions.sh err_report auto-rescue (stubbed), offline.
# Private HOME + tmux socket dir: touches no real session.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
SR="$R/bin/session-rescue.py"
T=$(mktemp -d /tmp/52.XXXXXX)
export HOME=$T TMUX_TMPDIR=$T RESCUE_WAIT_S=20
unset TMUX
mkdir -p "$T/bin" "$T/.copilot/session-state"
ln -s "$R/.github/REPL/test/52.fake-copilot.py" "$T/bin/copilot"
printf 'PS1="$ "\nexport PATH=%s/bin:$PATH\nh() { local m=$1; shift; copilot --model "$m" "$@"; }\n' "$T" > "$T/rc"
pass=0 fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
cleanup() { tmux kill-server 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT

# --- A.2 classify: census messages (plan 52 MEASURED) -> CLASS
fx() {  # fx NAME CODE MSG -> sid of a fixture whose last event is that error
    local s; s=$(python3 -c 'import uuid;print(uuid.uuid4())'); mkdir -p "$T/.copilot/session-state/$s"
    python3 - "$T/.copilot/session-state/$s/events.jsonl" "$2" "$3" <<'EOF'
import json, sys
p, code, msg = sys.argv[1], sys.argv[2], sys.argv[3]
with open(p, "w") as f:
    for e in ({"type": "session.start"}, {"type": "user.message"},
              {"type": "session.error", "data": {"message": msg, "statusCode": int(code) if code else None}},
              {"type": "session.info"}):
        f.write(json.dumps(e) + "\n")
EOF
    echo "$s"; }
cls() { python3 "$SR" classify "$1" | cut -d' ' -f1; }
ok host-ack   "$(cls "$(fx a '' 'session event delivery failed: session host did not acknowledge the assistant.usage event within 120s')")" HOST
ok send-fail  "$(cls "$(fx a '' 'Execution failed: Error: Request session.send failed')")" HOST
ok 502        "$(cls "$(fx a 502 'Failed to get response from the AI model; retried 5 times')")" TRANSIENT
ok 429        "$(cls "$(fx a 429 'Failed to get response from the AI model; retried 5 times (rate_limit)')")" TRANSIENT
ok noresp     "$(cls "$(fx a '' 'No response was returned. Send your message again')")" TRANSIENT
ok 400-ids    "$(cls "$(fx a 400 'tool_call_ids did not have response messages')")" FORMAT
ok 400-empty  "$(cls "$(fx a '' 'Assistant message must have either content, tool_calls, or function_call')")" FORMAT
ok 502-inner-400 "$(cls "$(fx a 502 'Failed to get response from the AI model; retried 5 times Last error: 502 Error: HTTP 400: {"error":{"code":"invalid_request_error","message":"messages.88.assistant: Assistant message must have either content"}}')")" FORMAT
# 52 G.1: CONTENT before FORMAT (Azure sends the filter as a 400)
ok content-400 "$(cls "$(fx a 400 'The response was filtered due to the prompt triggering Azure OpenAI content management policy')")" CONTENT
ok content-rai "$(cls "$(fx a '' 'ResponsibleAIPolicyViolation: code=content_filter')")" CONTENT
s=$(fx a '' x); echo '{"type":"assistant.turn_end"}' >> "$T/.copilot/session-state/$s/events.jsonl"
ok ok-after   "$(cls "$s")" OK

# --- B.3 ladder on a fake CLI in a real tmux pane
pane() {  # pane NAME ENV... -> starts fake copilot erroring, waits for its lock
    local n=$1; shift
    tmux new-session -d -s "$n" -x 200 -y 50 "bash --rcfile $T/rc -i"
    tmux send-keys -t "=$n:" "export $*; h fake-model --autopilot --add-dir /tmp" Enter
    for _ in $(seq 50); do python3 "$SR" classify "$n" >/dev/null 2>&1 && return; inotifywait -qq -t 1 -r "$T/.copilot/session-state" 2>/dev/null; done; }
res() { python3 "$SR" rescue "$1" 2>&1 | tail -1 | cut -d' ' -f1-2; }

pane t1 FAKE_CODE=502 FAKE_ERR=retried
ok rung1-transient "$(res t1)" "RESCUED rung=1"

touch "$T/sticky"
pane t2 FAKE_ERR_STICKY=$T/sticky "FAKE_ERR='session host did not acknowledge'"
# restart is what fixes HOST: the sticky error clears when the CLI is gone
p2=$(python3 "$SR" classify t2 | grep -o 'pid=[0-9]*' | cut -d= -f2)
( tail --pid="$p2" -f /dev/null; rm -f "$T/sticky" ) &
ok rung1-err-rung2 "$(res t2)" "RESCUED rung=2"
sid2=$(python3 "$SR" classify t2 | grep -o 'sid=[^ ]*' | cut -d= -f2)
ok same-sid "$(grep -c '"session.resume"' "$T/.copilot/session-state/$sid2/events.jsonl")" 1

pane t3 FAKE_CODE=400 "FAKE_ERR='tool_call_ids did not have response messages'"
out=$(python3 "$SR" rescue t3 2>&1)
ok format-rung2 "$(tail -1 <<<"$out" | cut -d' ' -f1-2)" "RESCUED rung=2"
ok format-repair-ran "$(grep -c '^repair rc=0' <<<"$out")" 1
ok format-no-rung1 "$(grep -c 'rung=1' <<<"$out")" 0

pane t5 FAKE_POISON=1 "FAKE_ERR='No response was returned. Send your message again'"
out=$(python3 "$SR" rescue t5 2>&1)
ok poison-rung3 "$(tail -1 <<<"$out" | cut -d' ' -f1-2)" "RESCUED rung=3"
ok poison-rewind "$(grep -c '^rewind cut=' <<<"$out")" 1

# 52 G.1 content: rung 1 = /compact then a reworded nudge, never the raw prompt
pane t6 "FAKE_ERR='code=content_filter: ResponsibleAIPolicyViolation'"
sid6=$(python3 "$SR" classify t6 | grep -o 'sid=[^ ]*' | cut -d= -f2)
out=$(python3 "$SR" rescue t6 2>&1)
ok content-rung1 "$(tail -1 <<<"$out" | cut -d' ' -f1-3)" "RESCUED rung=1 class=CONTENT"
ok content-compact "$(grep -c '^rung=1 compact OK' <<<"$out")" 1
ok content-nudge "$(python3 -c 'import json,sys
u=[json.loads(l)["data"].get("content") for l in open(sys.argv[1]) if "\"user.message\"" in l]
print(u[-1].startswith("continue the current WI") and "work" not in u[1:])' "$T/.copilot/session-state/$sid6/events.jsonl")" True
# --only (err_report's auto-rescue scope): another class is skipped, rc 3, pane untouched
pane t7 FAKE_CODE=400 "FAKE_ERR='tool_call_ids did not have response messages'"
python3 "$SR" rescue t7 --only TRANSIENT,HOST > "$T/o7" 2>&1; ok only-skip "$?:$(tail -1 "$T/o7" | cut -d' ' -f1-2)" "3:SKIP class=FORMAT"
tmux kill-session -t =t7   # left in ERR on purpose; sweep-dry below counts only t4

ok dry-run "$(python3 "$SR" rescue "$(fx a 502 retried)" --dry-run | tail -1 | cut -d' ' -f1)" FAILED   # no pane
pane t4 FAKE_CODE=502 FAKE_ERR=retried
ok sweep-dry "$(python3 "$SR" sweep --dry-run | tail -1)" "SWEEP err=1"

# 52 G.2 autorescue: err_report from cli-sessions.sh, rescue + room stubbed
CS=$R/bin/cli-sessions.sh
sed -n '/^err_report() {/,/^}/p' "$CS" > "$T/er.sh"
printf '#!/bin/sh\necho "$*" >> %s/posts\n' "$T" > "$T/room.sh"; chmod +x "$T/room.sh"
er() {   # er STATE... -> one refresh's err_report on a REG.state of bx|s1|STATE
    printf 'bx|s1|%s|1\n' "$1" > "$T/reg.state"; echo 'bx|s1|-|m|t|grp' > "$T/reg"
    REG=$T/reg ROOM_SH=$T/room.sh RRC=${RRC:-1} TT=$T bash -c '. "$1"
        rescue() { echo "$*" >> "$TT/rescues"; echo "FAILED rung=2 stub"; return $RRC; }
        err_report; wait' _ "$T/er.sh"; }
cnt() { [ -f "$1" ] && grep -c . "$1" || echo 0; }
rm -f "$T/posts" "$T/rescues"
er "ERR 1m"
ok autorescue-1st-rescue "$(cnt "$T/rescues"):$(cnt "$T/posts")" "1:0"
ok autorescue-scope "$(cat "$T/rescues")" "s1 --only TRANSIENT,HOST"
er "ERR 2m"
ok autorescue-2nd-issue "$(cnt "$T/rescues"):$(cnt "$T/posts")" "1:1"
ok autorescue-issue-why "$(grep -c 'auto-rescue rc=1' "$T/posts")" 1
er "ERR 3m"
ok autorescue-once "$(cnt "$T/rescues"):$(cnt "$T/posts")" "1:1"
er "WAIT 1m"; RRC=0 er "ERR 1s"   # a new episode rescues again; fixed -> next refresh not ERR -> no issue
er "WAIT 5s"
ok autorescue-new-episode "$(cnt "$T/rescues"):$(cnt "$T/posts")" "2:1"
rm -f "$T/posts" "$T/rescues" "$T/reg.err"; rm -rf "$T/reg.err.d"
CLI_ERR_RESCUE=0 er "ERR 1m"
ok autorescue-off "$(cnt "$T/rescues"):$(cnt "$T/posts")" "0:1"

echo "52.rescue: $pass PASS $fail FAIL"
[ $fail = 0 ] && echo "ALL PASS"

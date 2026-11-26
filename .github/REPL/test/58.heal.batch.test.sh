#!/usr/bin/env bash
# plan 58 F.1 :test_tool: -- room.py heal --all, batched (one gzip'd ssh per hub).
# Scratch ROOM_DIR on the real hubs; divergent + torn + empty channels.
#   58.heal.batch.test.sh            -> PASS 58F ... / FAIL ...
set -u
cd "$(dirname "$0")/../../.."
H=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
D=/tmp/heal58.$$
IFS=, read -ra HS <<<"$H"
ln() { printf '{"id":"%s","body":"x"}\n' "$1"; }
for i in "${!HS[@]}"; do
    h=${HS[$i]}
    { echo "mkdir -p $D"
      echo "printf '%s' '$(ln a1; ln "h$i")' > $D/c1.jsonl"            # c1: a1 + one id per hub
      [ "$i" = 0 ] && echo "printf '%s\n{\"id\":\"to' '$(ln b1)' > $D/c2.jsonl"  # c2: only hub0, torn tail
      echo ": > $D/empty.jsonl"
    } | ssh -o BatchMode=yes "$h" bash -s 2>/dev/null || { echo "FAIL 58F setup $h"; exit 1; }
done
s=$(date +%s.%N)
out=$(ROOM_HUBS=$H ROOM_DIR=$D python3 bin/room.py heal --all 2>&1); rc=$?
t=$(echo "$(date +%s.%N) - $s" | bc)
ok=1
for i in "${!HS[@]}"; do
    got=$(ssh "${HS[$i]}" "cat $D/c1.jsonl; echo; cat $D/c2.jsonl; rm -rf $D" 2>/dev/null \
          | grep -o '"id":"[a-z0-9]*"' | sort -u | tr -d '\n')
    want=$( { echo '"id":"a1"' '"id":"b1"'; for j in "${!HS[@]}"; do echo "\"id\":\"h$j\""; done; } \
            | tr ' ' '\n' | sort -u | tr -d '\n')
    [ "$got" = "$want" ] || { echo "FAIL 58F ${HS[$i]} got=$got want=$want"; ok=0; }
done
n=$(grep -c 'had=' <<<"$out")
[ "$rc" = 0 ] || { echo "FAIL 58F rc=$rc"; echo "$out"; ok=0; }
[ "$n" = $(( 3 * ${#HS[@]} )) ] || { echo "FAIL 58F rows=$n"; echo "$out"; ok=0; }
[ "$ok" = 1 ] && echo "PASS 58F heal --all hubs=${#HS[@]} rows=$n union=ok torn=ok ${t}s"

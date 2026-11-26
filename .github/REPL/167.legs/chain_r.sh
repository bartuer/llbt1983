#!/bin/bash
# 167 R.3: on one box run ARMS in order (default "d12 ctl") for shard $1, 192 x2; retry an arm whose
# lane relaunch missed (aserver-dev rc=1, 169 lesson); restore DELIV a1233a91 before d12 and at the end.
S=$1; ARMS=${2:-"d12 ctl"}; L=/tmp/launch_r167.sh
done_ok(){ grep -a -q "dshc.dshc192.sol-$1.off.r2 status=complete" /tmp/167r.dshc192.sol-$1.log 2>/dev/null; }
for a in $ARMS; do
  for t in 1 2 3 4; do
    [ $a = d12 ] && bash $L restore >/dev/null 2>&1
    bash $L $a $S; sleep 30
    while ps -eo args | grep -q "[s]erver.py bench.*dshc192.sol-$a "; do sleep 60; done
    grep -a -q "rc=1 server exited" /tmp/167r.dshc192.sol-$a.log && ! grep -a -q "^r1 " /tmp/167r.dshc192.sol-$a.log && { echo "$a relaunch miss, retry $t"; sleep 20; continue; }
    break
  done
done
bash $L restore; echo "chain done $(date -u +%FT%TZ)"

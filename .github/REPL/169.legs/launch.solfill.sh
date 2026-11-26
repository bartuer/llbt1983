#!/bin/bash
# 169 report: fill missing gpt-6.1-sol (GHE) rows of dshc192.sol-<ARM>.off.r<REP> (plan 167 R runs only 3 boxes).
# usage (on the target box): launch.solfill.sh d12|ctl REP SHARD   e.g. launch.solfill.sh ctl 1 2/3
#   ids = 169.legs/solfill/sol-<ARM>.r<REP>.ids; rows land in the SAME iter (--repeat 1 --repeat-offset REP-1).
#   d12: D12 flights + FG fc265db1 + DELIV a1233a91 (166.legs/deliverable.D9.liquid); ctl: no flights + STOCK DELIV (.orig).
#   Same agent as 167 launch_r.sh (omni Gpt5Slot1 gpt-6.1-sol).  restore: launch.solfill.sh restore (puts the box's old DELIV back)
H=$(cd "$(dirname "$0")" && pwd); ARM=$1; REP=$2; SHARD=${3:-1/1}
#   SOLFILL_IDS=a,b,c overrides the ids file (split a slow shard onto another box)
D=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/dshc; G=/workspace/OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py
DL=/app/api/node_modules/@officeagent-agent/office-agent/dist/src/apps/excel/prompts/partials/_deliverable.liquid
FG=/app/api/node_modules/@officeagent-plugins/xlsx_js/dist/src/prompts/excel-interact-document/_failure-guidance.liquid
md5(){ docker exec officeagent-dev md5sum "$1" | cut -c1-8; }
[ -f /tmp/deliv.before-solfill ] || docker exec officeagent-dev cat $DL > /tmp/deliv.before-solfill
docker exec officeagent-dev sh -c "test -f $DL.orig || cp $DL $DL.orig"
# 167 launch_r live copy: omni needs the slot pin + router, else it resolves gpt-56-reasoning-sol (ModelNotAvailable -> leg idles 613 s)
RT="OfficeAgent.OfficeAgent.RouterModel:gpt-54-mini;OfficeAgent.OfficeAgent.Gpt5Slot1ModelId:gpt-6.1-sol"
case $ARM in
  d12) FL="OfficeAgent.Excel.EnableMinimizeToolCalls:true;OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance:true;OfficeAgent.XlsxJs.OfficeJsFailureGuidance:true;$RT"
       [ "$(md5 $FG)" = fc265db1 ] || { echo "FG $(md5 $FG) != fc265db1: run fix.archive/fg-deploy.sh with 166.legs/fg.D12.liquid"; exit 3; }
       docker cp $H/../166.legs/deliverable.D9.liquid officeagent-dev:$DL; W=a1233a91 ;;
  ctl) FL="$RT"; docker exec officeagent-dev cp $DL.orig $DL; W=712151cf ;;
  restore) docker exec -i officeagent-dev sh -c "cat > $DL" < /tmp/deliv.before-solfill && rm /tmp/deliv.before-solfill; md5 $DL; exit 0 ;;
  *) echo "arm d12|ctl|restore"; exit 2 ;;
esac
[ "$(md5 $DL)" = $W ] || { echo "DELIV $(md5 $DL) != $W"; exit 3; }
IDS=${SOLFILL_IDS:-$(cat $H/solfill/sol-$ARM.r$REP.ids)}; [ -n "$IDS" ] || { echo "no ids"; exit 0; }
export WSERVER_AGENT=omni WSERVER_OMNI_MODEL=Gpt5Slot1 WSERVER_OMNI_AVAIL=gpt-6.1-sol
cd /workspace/ssg_agent && git pull -q --ff-only; git merge-base --is-ancestor 2a7d01f HEAD || { echo "ssg_agent < 2a7d01f"; exit 3; }
AE_SYNC_TRIES=${AE_SYNC_TRIES:-3} WSERVER_ARM_FLIGHTS="$FL" setsid nohup python3 .github/skills/ssg-sim/server.py bench --pair --arm wserver --arms off \
  --model gpt61sol --cases-from $D --only "$IDS" --grade $G --repeat 1 --repeat-offset $((REP-1)) --shard $SHARD --tag dshc192.sol-$ARM \
  > /tmp/solfill.$ARM.r$REP.log 2>&1 < /dev/null &
echo "launched dshc192.sol-$ARM r$REP shard $SHARD DELIV=$(md5 $DL) log /tmp/solfill.$ARM.r$REP.log"

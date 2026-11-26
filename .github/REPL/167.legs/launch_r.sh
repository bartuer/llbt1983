#!/bin/bash
# 167 R: gpt-6.1-sol (GHE) on the full dshc set (192, no --only), x2.  usage (target box): launch_r.sh d12|ctl SHARD [ONLY] [REPEAT]
#   d12: D12 flights + container prompt state FG fc265db1 / DELIV a1233a91 (as 169 dshc192.D12)
#   ctl: no flights + STOCK DELIV 712151cf (restored from .orig for the run; put back with `restore`)
#   restore: put DELIV a1233a91 back after a ctl run
ARM=$1; SHARD=${2:-1/1}; ONLY=${3:-}; REP=${4:-2}
D=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/dshc; G=/workspace/OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py
DL=/app/api/node_modules/@officeagent-agent/office-agent/dist/src/apps/excel/prompts/partials/_deliverable.liquid
md5(){ docker exec officeagent-dev md5sum "$1" | cut -c1-8; }
# omni router default nano-luna has no lserver route (400 Unknown model -> pane hangs, smoke 23:59Z);
# pin it like the dsf arm does (wserver_leg MODEL_EXTRA_FLIGHTS["dsf"]).  Same in both arms.
RT="OfficeAgent.OfficeAgent.RouterModel:gpt-54-mini;OfficeAgent.OfficeAgent.Gpt5Slot1ModelId:gpt-6.1-sol"   # + slot pin: without it omni resolves gpt-56-reasoning-sol (ModelNotAvailable, smoke 00:16Z)
case $ARM in
  d12) FL="OfficeAgent.Excel.EnableMinimizeToolCalls:true;OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance:true;OfficeAgent.XlsxJs.OfficeJsFailureGuidance:true;$RT"
       [ "$(md5 $DL)" = a1233a91 ] || { echo "DELIV not a1233a91 (run: launch_r.sh restore)"; exit 3; } ;;
  ctl) FL="$RT"
       [ "$(md5 $DL.orig)" = 712151cf ] || { echo "no stock .orig"; exit 3; }
       [ -f /tmp/deliv.D9.bak ] || docker exec officeagent-dev cat $DL > /tmp/deliv.D9.bak
       docker exec officeagent-dev cp $DL.orig $DL; [ "$(md5 $DL)" = 712151cf ] || exit 3 ;;
  restore) docker exec -i officeagent-dev sh -c "cat > $DL" < /tmp/deliv.D9.bak; md5 $DL; exit 0 ;;
  *) echo "arm d12|ctl|restore"; exit 2 ;;
esac
# Same agent as the 169 dshc192 DSF runs (omni, office-agent: where FG + _deliverable live); only the slot model differs.
# Without this, --model gpt61sol runs the legacy excel-agent (no FG, stock prompt) -- R.2 smoke 23:38Z proved it.
export WSERVER_AGENT=omni WSERVER_OMNI_MODEL=Gpt5Slot1 WSERVER_OMNI_AVAIL=gpt-6.1-sol
cd /workspace/ssg_agent && git merge-base --is-ancestor 2a7d01f HEAD || { echo "ssg_agent < 2a7d01f"; exit 3; }
TAG=dshc192.sol-$ARM; [ "$REP" = 1 ] && TAG=$TAG.smoke
OPT=(); [ -n "$ONLY" ] && OPT=(--only "$ONLY")
AE_SYNC_TRIES=${AE_SYNC_TRIES:-3} WSERVER_ARM_FLIGHTS="$FL" setsid nohup python3 .github/skills/ssg-sim/server.py bench --pair --arm wserver --arms off \
  --model gpt61sol --cases-from $D "${OPT[@]}" --grade $G --repeat $REP --tag $TAG --shard $SHARD > /tmp/167r.$TAG.log 2>&1 < /dev/null &
echo "launched $TAG shard=$SHARD pid=$! DELIV=$(md5 $DL)"

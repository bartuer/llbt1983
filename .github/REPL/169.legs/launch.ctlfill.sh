#!/bin/bash
# 169 report: fill the missing dshc192.ctl rows (stopped early).  usage (target box): launch.ctlfill.sh REP IDS SHARD
#   REP=1|2 -> rows land in dshc.dshc192.ctl.off.r<REP> (--repeat 1 --repeat-offset REP-1); IDS comma list; SHARD i/n
# control = no flights + STOCK _deliverable (712151cf, kept as .orig); the box keeps stock after the run.
D=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/dshc; G=/workspace/OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py
DL=/app/api/node_modules/@officeagent-agent/office-agent/dist/src/apps/excel/prompts/partials/_deliverable.liquid
docker exec officeagent-dev cp $DL.orig $DL; m=$(docker exec officeagent-dev md5sum $DL | cut -c1-8); [ "$m" = 712151cf ] || { echo "DELIV $m not stock"; exit 3; }
cd /workspace/ssg_agent && git pull -q --ff-only; git merge-base --is-ancestor 2a7d01f HEAD || { echo "ssg_agent < 2a7d01f"; exit 3; }
AE_SYNC_TRIES=${AE_SYNC_TRIES:-3} WSERVER_ARM_FLIGHTS="" setsid nohup python3 .github/skills/ssg-sim/server.py bench --pair --arm wserver --arms off --model dsf --cases-from $D --grade $G --repeat 1 --repeat-offset $(($1-1)) --only "$2" --shard $3 --tag dshc192.ctl > /tmp/dshc192.ctlfill.r$1.log 2>&1 < /dev/null &
echo "launched ctl fill r$1 shard $3 DELIV=$m"

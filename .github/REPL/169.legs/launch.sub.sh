#!/bin/bash
# 169 D (subset rule): run on the target box.  usage: launch.sub.sh ARM 'FLIGHTS' [EXTRA_IDS,comma]
# ONLY_IDS=a,b,c launch.sub.sh ... runs exactly those ids instead of the subset (bucket e reruns)
# 31-case signal subset (subset.signal.json) + optional bucket ids, x2 reps, one box, tag dshc192.sub.ARM
# D12 flights: OfficeAgent.Excel.EnableMinimizeToolCalls:true;OfficeAgent.XlsxJs.OfficeJsReliabilityGuidance:true;OfficeAgent.XlsxJs.OfficeJsFailureGuidance:true
H=$(cd "$(dirname "$0")" && pwd); D=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/dshc; G=/workspace/OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py
ONLY=${ONLY_IDS:-}; [ -n "$ONLY" ] || ONLY=$(python3 -c "import json,sys;c=json.load(open('$H/subset.signal.json'))['cases'];c+=[x for x in sys.argv[1].split(',') if x and x not in c];print(','.join(c))" "$3")
cd /workspace/ssg_agent && git pull -q --ff-only; git merge-base --is-ancestor 2a7d01f HEAD || { echo "ssg_agent < 2a7d01f"; exit 3; }
WSERVER_ARM_FLIGHTS="$2" setsid nohup python3 .github/skills/ssg-sim/server.py bench --pair --arm wserver --arms off --model dsf --cases-from $D --grade $G --repeat 2 --only "$ONLY" --tag dshc192.sub.$1 > /tmp/dshc192.sub.$1.log 2>&1 < /dev/null &
echo "launched dshc192.sub.$1 ($(echo $ONLY | tr , '\n' | wc -l) cases x2) log /tmp/dshc192.sub.$1.log"

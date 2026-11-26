#!/bin/bash
# 169 B/D: full dshc set (192 cases, no --only).  usage (on the target box): launch.sh ARM FLIGHTS SHARD
D=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/dshc; G=/workspace/OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py
cd /workspace/ssg_agent && git pull -q --ff-only; git merge-base --is-ancestor 2a7d01f HEAD || { echo "ssg_agent < 2a7d01f"; exit 3; }
# 169: 20 shards x per-case push to askbench-eval collide; a lost push keeps its commit and the next
# case push carries it, so cap the jittered retry loop (12 tries ~= 2 min per case) at 3.
AE_SYNC_TRIES=${AE_SYNC_TRIES:-3} WSERVER_ARM_FLIGHTS="$2" setsid nohup python3 .github/skills/ssg-sim/server.py bench --pair --arm wserver --arms off --model dsf --cases-from $D --grade $G --repeat 2 --tag dshc192.$1 --shard $3 > /tmp/dshc192.$1.log 2>&1 < /dev/null &

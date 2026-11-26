#!/bin/bash
# 167 F: gpt-5.6-luna (GHE) on the 166 57-case set, omni agent; compared with 166's DSF best arm.
# (user 11:04Z: no DSF run; luna only, 57 cases.)
# usage (on the target odsp box): launch_f.sh dsf|luna SHARD [ONLY] [REPEAT]
#   dsf  -> --model dsf, Gpt5Slot2ReasoningEffort:xhigh (dsf 'max' measured < 'low'; ints rejected)
#   luna -> --model luna on omni, Gpt5Slot1 = gpt-5.6-luna effort max (GHE account backend)
ARM=$1; SHARD=${2:-1/1}; REP=${4:-2}
ONLY=${3:-analyze-data_525,formula-sof_74,collection-coverage_2,analyze-data_120,analyze-data_429,analyze-data_415,analyze-data_314,analyze-data_293,analyze-data_46,collection-coverage_5,formula-hard_14,analyze-data_484,analyze-data_130,analyze-data_382,collection-coverage_71,formula-hard_30,analyze-data_447,analyze-data_76,analyze-data_96,commanding_6,analyze-data_209,analyze-data_411,analyze-data_242,analyze-data_177,analyze-data_392,analyze-data_440,formula-hard_47,moonshot-basic_36,analyze-data_203,analyze-data_235,analyze-data_148,analyze-data_138,formula-sof_93,analyze-data_70,formula-sof_6,analyze-data_159,formula-sof_47,formula-hard_65,analyze-data_42,formula-sof_63,collection-coverage_51,collection-coverage_34,collection-coverage_61,baseline-compete_7,formula-sof_72,collection-coverage_28,commanding_55,formula-hard_6,analyze-data_13,moonshot-basic_132,formula-hard_55,collection-coverage_44,collection-coverage_79,analyze-data_301,formula-hard_2,commanding_66,commanding_54}
D=/workspace/datasets/CopilotDatasets/evaluation/excel-copilot/suites/shared-tests/test/dshc
G=/workspace/OfficeAgent/agents/excel-agent/eval/cihc/cihc-bench.py
cd /workspace/ssg_agent && git pull -q --ff-only || exit 3
git merge-base --is-ancestor 6212380 HEAD || { echo "ssg_agent < 6212380"; exit 3; }
case $ARM in
  dsf)  export WSERVER_ARM_FLIGHTS="OfficeAgent.OfficeAgent.Gpt5Slot2ReasoningEffort:xhigh"; M=dsf; TAG=dshc57.dsf-UNUSED ;;
  luna) export WSERVER_AGENT=omni WSERVER_OMNI_MODEL=Gpt5Slot1 WSERVER_OMNI_AVAIL=gpt-5.6-luna
        export WSERVER_ARM_FLIGHTS="OfficeAgent.OfficeAgent.Gpt5Slot1ModelId:gpt-5.6-luna;OfficeAgent.OfficeAgent.Gpt5Slot1ReasoningEffort:max;OfficeAgent.OfficeAgent.RouterModel:gpt-54-mini"
        M=luna; TAG=dshc57.luna ;;
  mai)  export WSERVER_AGENT=omni WSERVER_OMNI_MODEL=MAISlot1 WSERVER_OMNI_AVAIL=mai-code-1-flash
        export WSERVER_ARM_FLIGHTS="OfficeAgent.OfficeAgent.MAISlot1ModelId:mai-code-1-flash;OfficeAgent.OfficeAgent.MAISlot1ReasoningEffort:medium;OfficeAgent.OfficeAgent.RouterModel:gpt-54-mini"
        M=mai; TAG=dshc57.mai ;;   # 167 H: user 11:59Z "choose mai medium"
  *) echo "arm dsf|luna|mai"; exit 2 ;;
esac
[ "$REP" = 1 ] && TAG=$TAG.smoke
LOG=/tmp/167f.$TAG.log
setsid nohup python3 .github/skills/ssg-sim/server.py bench --pair --arm wserver --arms off --model $M \
  --cases-from $D --only "$ONLY" --grade $G --repeat $REP --tag $TAG --shard $SHARD > $LOG 2>&1 < /dev/null &
echo "launched $ARM tag=$TAG shard=$SHARD pid=$! log=$LOG"

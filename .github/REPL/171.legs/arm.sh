#!/usr/bin/env bash
# 171.legs/arm.sh BOX HOST PLAYBOOK MODEL -- one arm, driven from the backend (helix):
#   1. on BOX: lane-model.sh MODEL -- (hold the lane on that model) waiting for this arm's PLAYBOOK line
#   2. post ONE `follow playbook` line to 48:notes for field@HOST with PLAYBOOK_MODEL=MODEL (the field runs it)
#   3. the hold ends when the field's run log prints `PLAYBOOK ... live` (or after 3 h), then the lane is restored.
set -uo pipefail
BOX=$1 HOST=$2 PB=$3 MODEL=$4
LOG=/tmp/pb171-$PB-$MODEL.log
ssh "${BOX}wsl" "docker exec officeagent-on rm -f $LOG; tmux kill-session -t arm171-$PB 2>/dev/null; \
  tmux new -d -s arm171-$PB \"bash /workspace/cluster/bin/lane-model.sh $MODEL -- bash /workspace/cluster/.github/REPL/171.legs/hold.sh $LOG 2>&1 | tee /tmp/arm171-$PB-$MODEL.log\""
for i in $(seq 1 40); do sleep 15; ssh "${BOX}wsl" "grep -q 'LANE-MODEL on=' /tmp/arm171-$PB-$MODEL.log" && break; done
ssh "${BOX}wsl" "grep -E 'LANE-MODEL' /tmp/arm171-$PB-$MODEL.log" || { echo "arm $BOX $MODEL: switch not confirmed"; exit 2; }
cd /workspace/chathook && CHATHOOK_TOKEN_CMD=$HOME/.copilot/skills/purl/bin/fleet-token.sh node src/cli.ts link send \
  --chat 48:notes --sender backend --to "field@$HOST" --kind ask \
  "follow playbook: cd /workspace/workspace && git pull -q && cd /workspace/cluster && git pull -q && PLAYBOOK_MODEL=$MODEL python3 -u bin/playbook_run.py .github/REPL/160.playbook.$PB.md --live --new-id 2>&1 | tee $LOG  (cluster plan 171 arm: Excel agent = $MODEL on this box's lane on; each turn report title carries [$MODEL])"

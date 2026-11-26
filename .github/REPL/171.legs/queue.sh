#!/usr/bin/env bash
# 171.legs/queue.sh BOX HOST PB MODEL... -- run the arms of one playbook on one box, one after another (backend side).
# Before each arm: wait until no playbook_run is live in BOX's field container; after it: wait for the run log's
# final PLAYBOOK line (hold.sh on the box keeps the lane on that model until then).
set -uo pipefail
BOX=$1 HOST=$2 PB=$3; shift 3
here=$(dirname "$0")
busy() { ssh "${BOX}wsl" 'docker exec officeagent-on sh -c "ps -eo args | grep -q \"[p]laybook_run.py\""'; }
for M in "$@"; do
  for _ in $(seq 1 480); do busy || break; sleep 30; done
  echo "$(date -u +%T) $BOX $PB [$M] start"
  bash "$here/arm.sh" "$BOX" "$HOST" "$PB" "$M" | tail -1
  sleep 120
  for _ in $(seq 1 480); do ssh "${BOX}wsl" "docker exec officeagent-on grep -q '^PLAYBOOK ' /tmp/pb171-$PB-$M.log" 2>/dev/null && break; sleep 30; done
  echo "$(date -u +%T) $BOX $PB [$M] $(ssh "${BOX}wsl" "docker exec officeagent-on grep '^PLAYBOOK ' /tmp/pb171-$PB-$M.log")"
  sleep 60   # lane restore (hold.sh exits -> lane-model.sh puts gpt-6.1-sol back)
done

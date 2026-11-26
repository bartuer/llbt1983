#!/usr/bin/env bash
# 171.legs/hold.sh LOG -- wait (max 3 h) until the field container's run log LOG has its final `PLAYBOOK ` line.
# Run as lane-model.sh's CMD on the box, so the lane stays on the arm model for the whole run.
for _ in $(seq 1 360); do
  docker exec officeagent-on grep -q '^PLAYBOOK ' "$1" 2>/dev/null && exit 0
  sleep 30
done
exit 1

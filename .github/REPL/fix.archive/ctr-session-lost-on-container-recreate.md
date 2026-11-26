# A ctr session dies when officeagent-dev is recreated; resume it under `bash -ic`

## Symptom (2026-10-02 c02c)
`cli -r` stopped listing `c02c_68_probe`. `docker ps` showed officeagent-dev
"Up 7 minutes" with only the `api-server` tmux session left inside.

## Cause
At 12:37Z an image rebuild ran on c02, and at 12:47:49Z the container was
recreated (`docker inspect` StartedAt = Created, restarts=0). The tmux server
inside the container died with it. The session state survives because
`/root/.copilot` is bind-mounted from `/root/.officeagent/copilot`
(container-up.sh), and the events.jsonl for that session stops mid-tool at 12:47:44Z.

## Fix
1. Find the sid: on the host, run `ls -t /root/.officeagent/copilot/session-state`
   and grep the newest events.jsonl files for the session name.
2. Respawn with the **interactive bash env**. The provider settings
   (`COPILOT_PROVIDER_TYPE/BASE_URL/API_KEY`, which point at the host lserver
   :11434) are only exported by `/root/.bashrc` in the container.
   ```
   docker exec -w /workspace/OfficeAgent officeagent-dev tmux new-session -d -s <name> \
     "bash -ic \"copilot --model claude-opus-5-5 --resume=<sid> --allow-all-tools\""
   ```
   - Trap: a plain `docker exec ... tmux new-session "copilot ..."` skips
     `.bashrc`, so the CLI shows "Please use /login to sign in".
3. Wait about 20 s for the CLI to load (skills, MCP), then send the nudge
   prompt. If you send the prompt during load, the text sits in the input box
   and you must press Enter again.
4. Verify: `cli -r | grep <box>c` shows BUSY, and events.jsonl advances.

Not a fault to repair: whoever rebuilds and recreates the container owns
re-spawning its sessions. svc-probe grades the container healthy right after
the recreate, so nothing flags the lost sessions. `cli -r` only shows the row
disappearing.

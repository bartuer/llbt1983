# Service debug info: where every fleet service logs, and how to attach (plan 71)

MEASURED 2026-10-03T04:59Z from c01: `recipes.sh svc --debug -j 16`, 30/31 boxes
answered (helix UNREACH), 35 s.  The source of truth is
`~/.fleet/fleet-service-debug.json`. Every fact in it is read from the running
box (ps/proc, `ss -ltnp/-xlp`, `systemctl cat`, `tmux -S ls`), not hard-coded.

## Result (box x service, fleet summary)

| svc      | up    | console log (example)                                   | attach (example)                                                               | why (when log/attach missing) |
|----------|-------|---------------------------------------------------------|--------------------------------------------------------------------------------|-------------------------------|
| lserver  | 30/30 | none on 30; records `/workspace/L-server` (per-request json) | `sudo -u bazhou tmux -S /tmp/tmux-1000/default attach -t lserver`        | 30x no console file (pane only; use capture-pane) |
| tserver  | 30/30 | `/var/log/fleet-token.log` (30)                          | none                                                                           | 30x no tmux ancestor (systemd `fleet-token.service`) |
| wserver  | 30/30 | `~bazhou/.local/state/wwwrootsdx/logs/service.log` (30)  | `sudo -u bazhou tmux -S /home/bazhou/.local/state/wwwrootsdx/tmux.sock attach -t wwwrootsdx-mcp` | -; records `/workspace/W-Server`; 1 instance per box (plan 71 D) |
| cserver  | 30/30 | none                                                    | the owning copilot CLI pane, e.g. `tmux -S /tmp/tmux-0/default attach -t <session>` | stdio MCP child of a copilot CLI: stderr goes to the CLI; 22 boxes have 2-6 copies (one per open CLI, expected) |
| alserver | 30/30 | `/var/lib/alserver/alserver.log` + `/workspace/augloop-workflows/logs` (29); c05 on `/workspace/AL-Server/` (1; plan 71 C not yet rolled out) | `tmux -S /var/lib/alserver/tmux.sock attach -t alserver` | - |
| aserver  | 30/30 | `officeagent-dev:/tmp/entry.log` (30)                    | `docker exec -it officeagent-dev tmux attach -t api-server` (28)              | c15, c16: no tmux server in container (use tail) |

`tmux_all` (tmux-ls-all, plan 71 B) adds 235 session rows across 30 boxes.  It
shows every tmux server, including private sockets that a plain `tmux ls`
cannot see.

## How to read any service's console (3 commands)

    bash .github/skills/fleet_ssh/recipes.sh svc --debug -b <box>      # 1. refresh the facts
    jq '.boxes["<box>"].<svc> | {log, tail, attach, why}' ~/.fleet/fleet-service-debug.json   # 2. read them
    ssh <box>wsl '<tail>'   # 3. run the printed `tail` (or `attach` in a tty, or `tmux-ls-all --ctr` to see all servers)

## Traps
- A plain `tmux ls` lists only the caller's default socket.  lserver is bazhou's
  `/tmp/tmux-1000/default`, alserver is `/var/lib/alserver/tmux.sock`, and
  wserver is `~bazhou/.local/state/wwwrootsdx/tmux.sock`.  Use `tmux-ls-all`.
- An UNREACH box is `{"unreach":{"pid":null,"why":"UNREACH"}}`, not a bare
  string.  A bare string broke `.boxes[][] | .pid` walkers (Z :test_tool:).
- lserver has no console file: its output lives only in the pane.  Read it
  with `tmux capture-pane -p` (the `tail` field gives the exact command).

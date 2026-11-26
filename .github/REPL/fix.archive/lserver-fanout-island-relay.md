# L-server fan-out: island relay, 509 = 429 push-back, the cap is the allocator

Measured 2026-10-05 on c06 (plan 75 W.lserver, commit d9f80c4).

## Reach
- A direct `http://<ip>:11434` connection works only within the caller's island.
  - From c06, that is 10/31 boxes (c00..c08, c17).
  - The firewall is not the cause: fleet-fw-verify shows 31/31 GREEN. The island boundary is proxy-ARP
    (see the-island-is-the-route-not-the-region.md).
- Fix: an ssh master with a port forward through the existing island route
  (`~/.ssh/config` ProxyCommand: cj00 for odsp, sea for japaneast, c16 for sydney):
  `ssh -f -N -M -S /tmp/lserver-relay/<box>.sock -L 214NN:127.0.0.1:11434 <box>wsl`
- `bin/lserver-urls.sh` makes this connection itself.
  - Coverage: 31/31 (10 direct, 21 relay).
  - Time: about 6 s cold, about 4 s warm. Live masters are reused.
  - Relay URLs work **only on the box that created them**, so every caller runs the script on its own box.

## 509 vs 429
- `509` is only the L-server log label: `RATE_LIMIT_TERMINATED reason=rpm_gate`.
- Over the wire, the client receives `429 {"error":{"type":"rate_limited","retry_after_s":N}}`.
- prg-llm.sh already moves to the next PRG_LLM_URLS entry on this reply.
- Busy endpoint (75 W.ls.busy, wam 14e7bd7): `/health` returns `{status,port,rpm_used,rpm_limit,
  gate_until_s}` from rpm.ts `rpmStatus()`; lserver-urls.sh ranks live URLs by free = limit - used
  (gated / pre-14e7bd7 servers last). Before 14e7bd7 it was `{status,port}` only.
- `bin/lserver-traffic.sh [MIN]` counts REQ/OK/509 per box from server.jsonl (31 boxes in about 4 s)
  and writes a busy list that lserver-urls.sh then skips.

## The cap is the allocator, not the URL count
- Each box's `/workspace/L-server/rpm-limit` is rewritten every 30 s by rpm-share.timer (plan 66 B3).
  - The fleet total is L=41 (rpm_budget.json).
  - The total is split across boxes in proportion to recent traffic.
- A box with no recent traffic gets a 0-2 rpm share, so it refuses at once. Spreading calls over 31 URLs
  therefore spreads the 429s; it does not add capacity.
- Shares follow traffic with a lag of about 5 minutes.
- The real ceiling is about 41/min fleet-wide, matching the user's "40/min budget on lserver".

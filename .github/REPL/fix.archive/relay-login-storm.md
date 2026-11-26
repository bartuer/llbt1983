# relay login storm (svc relay=storm:N@relay)

Recipe: wait one 10-min window, re-grade; attribute on hub `journalctl -u ssh` (127.0.0.1 = came via sea tunnel), then sea auth.log by egress IP (+08:00). No sea-tunnel restart unless rtt/drop is bad (58 G.5).

## 2026-10-02T07:40Z task 4acd0b (cj00 storm:74@relay)
- hub: all Accepted root@127.0.0.1; peaks 07:15Z 105/min, 07:30Z 75/min.
- sea 15:05-15:39 +08: spread evenly over corp NAT pool 104.43.2.72-79 (215-248 each) + 23.102.82.64/70 -- no single caller box.
- cause: plan-65 FINISH/REALLOCATE sweep + S.1 "post leave on every room" wave (many sessions, one fresh relayed login per room call) at 07:15Z/07:30Z.
- 07:41Z re-grade: storm:20 ok, rtt 2614 ok, drop 0 -> self-cleared, no action.

## 2026-10-02T08:07Z (cj00 storm:71@relay, c00_cli_fix)
- hub: 71/min 08:07Z, 52/min 08:13Z, all root@127.0.0.1 (relayed).
- 08:15Z re-grade: storm:52 ok -> self-cleared, no action (same recipe).

## 2026-10-02T11:00Z task 8a2169 (cj00 storm:130@cj00)
- hub journalctl: 130 Accepted root from 10.12.0.153 (= cj00's own IP) in minute 10:52Z; relayed 127.0.0.1 only 19-34/min.
- caller: hub room-dispatch/orch batch -- ~25 fleet tasks posted 10:51:49-10:52:05 and woken across cj00-cj11/c09-c13 by 10:54Z; each wake/claim = fresh hub-local ssh login (not a session loop, not the tunnel).
- 11:05Z re-grade: storm:27 ok, rtt/drop ok -> self-cleared, no restart. If it recurs per batch: give the dispatcher an ssh ControlMaster mux to itself (58 G: never lower MaxStartups).

# jam_investigate — why the cj00wsl relay jams and c00wsl does not (2026-10-01, window 03:30–06:30Z)

Raw data: `cj00wsl.collect.txt`, `c00wsl.collect.txt` (made by `collect.sh HOST`, read-only).
The plan that follows from this is `.github/REPL/60.relay.jam.guard.org.txt`.

## Measured side by side (3 h)

| metric                                         | cj00wsl (main)                  | c00wsl (odsp)          |
|-----------------------------------------------|---------------------------------|------------------------|
| RTT gateway -> sea (43.106.59.17)               | **79 ms**                       | **3 ms**               |
| sea-tunnel: channels on the one TCP            | 54                              | 38                     |
| tunnel channels > 50 MB (bulk copies)          | **18** (~3.0 GB in flight life) | 2 (~0.7 GB)            |
| 19 h-old loopback channels at ~168 MB each     | 5 (pid 358 fd 20–25)            | 0                      |
| sshd `Accepted`                                | **5,856**                       | ~1,950                 |
|   of which from one box in 30 min              | cj07: 2,668 (05:00–05:30, 174/min peak) | none > 41       |
|   relayed (127.0.0.1 = via sea)                 | 756                             | 1,814                  |
| `drop connection … MaxStartups`                | **24** (22 from 127.0.0.1; 19 of them in 05:51–06:00) | 2 |
| on-island bulk ssh                             | cj08 -> cj00: one 5.4 GB channel | —                      |
| ppid-1 `ssh -W …:2200 cj00` legs               | —                               | 18 on c00wsl, born 06:17Z: live cli-mux legs, NOT leaks (CORRECTED, 60 C.2) |
| sshd config at the time of the jam             | MaxStartups 10:30:100 (raised to 100:30:300 at 06:19Z, plan 58 G 1b647bf) | same |

The sea side is the same for both gateways: 2 vCPU, MaxStartups 100:30:300, 116 users, load 0.2.

## Why cj00 jams

1. **Long, fat pipe with one TCP connection.** Every cross-island hop to main rides ONE
   `ssh -N -R 22202` TCP connection. Its RTT is 79 ms, so a bulk channel holds the shared
   cwnd and the server's send queue for about 26 times longer than on c00 (3 ms).
   Interactive channels wait behind it (head-of-line blocking), which matches 59 Phase I's
   05:50Z measurement: Send-Q ~700 KB, unit `active`.
2. **Bulk copies are multiplexed into the control tunnel.** There are 18 large channels on
   cj00 and 2 on c00. Five of them are 19 h-old loopback sessions of ~168 MB each (the
   "18h 164 MB copies" in 59 I). They are populate/rsync work (plan 56) and should never
   share the control tunnel.
3. **A stall turns into a session storm.** While the tunnel is slow, relayed logins stay
   unauthenticated for longer. More of them run concurrently, they cross the
   MaxStartups 10:30:100 floor, and sshd drops them. The clients then retry. 19 of the 24
   drops landed in 05:51–06:00, which is exactly the jam window, and 22 of 24 were from
   127.0.0.1 (relayed). c00 had 2.
4. **cj00 also has the most fan-in.** It is the main-island room hub and the jump host for
   12 main boxes. Between 05:00 and 05:30, cj07 opened 2,668 root ssh sessions to it, each
   lasting under 1 s. That session on cj07 was running room-e2e / room-swarm-e2e (the
   attribution is from session events, so treat it as medium confidence). This storm did
   not cause the 05:50 jam, but it is the "too many sessions" failure mode in its own right.
5. **Standing mux legs, not leaks (CORRECTED 07:30Z, 58 G.4 / 60 C.2).** The 18
   ppid-1 `ssh -W [ip]:2200 cj00` on c00wsl are ProxyJump legs of LIVE
   `/tmp/cli-mux-*` ControlPersist masters, kept warm by `cli -r` (c00 cli-feed,
   c01 `watch cli`). Main-island boxes sit behind cj00 from odsp, so each watching
   box holds about 20 channels on cj00's tunnel. That is a standing cost, not a
   leak, and a `pkill` repair would cut working transports. The 60 C.2 cell
   counts only masterless legs (orphan:0 fleet-wide at 07:2xZ, c94f9f9).

## Why c00 does not jam

It is about 3 ms from sea, it carries 2 bulk channels instead of 18, nobody stormed it, and
its relayed logins (1,814) were spread evenly over time. Its single tunnel TCP drains before
the auth backlog builds up.

## Ruled out

- `dev-rsync.sh` (OfficeAgent) running on both gateways: it is a local `rsync -a` poll and
  does no ssh.
- Kernel listen overflow/backlog drops: 0 on both.
- TCPTimeouts: 1,350 on cj00 vs 7,497 on c00. c00's count is higher, so this does not
  explain the difference.
- Gateway CPU/memory: load 1.1–2.5 on 16/32 vCPU.

## After plan 60 (E.1 replay, 2026-10-01 08:01-08:09Z)

| metric | 05:50Z jam | after 60 |
|---|---|---|
| relayed `ssh cj07 true` from odsp (c01) | 19-28 s, timeouts | 1.7-3.0 s (15/15) |
| cj00 MaxStartups drops | 19 in the jam | 0 |
| bulk channels on cj00 control tunnel | 18 > 50 MB | bulk:0 (200 MB copy went via sea-bulk 22212) |
| logins/min from the storming box | 174 | 1 (100 calls/61 s muxed) |

The fixes were: `cli -r` ran the box-local orch-collect (c50b314); the `sea-bulk` tunnel plus
`bin/ssh-bulk` (60 A); one mux per host in room/e2e (60 B); masterless-leg orphan detection
and ServerAlive on the tunnel (60 C); and `relay`/`cli`/`ssh` cells routed to the repair/reboot
rooms (60 D). Room `reboot` finding: 20261001T081009Z-27e0f6.

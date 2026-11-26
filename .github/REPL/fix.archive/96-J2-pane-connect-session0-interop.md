# 96 J.2: `infra.pane_connect` on c11/c15 = WSL interop mapped to Windows session 0

Room task 20261013T093543Z-d01e5d, bench iter `h4.11w.onx.r1` (11w, luna h4.28, 28-wide).
Measured 2026-10-13. Owner repo fix: wwwrootsdx **1d8ec71**. Bundle rolled: archive/wwwrootsdx.tar.gz -> 1d8ec71.

## Symptom

In askbench-eval `h4.11w.onx.r1`, `pane_connect` ledger rows appear only in two shards:

| shard | box | case |
|-------|-----|------|
| `shard.CPC-bazho-X9H3A` | c11 | S2/soc-19-4031.00_task-1538_v1 |
| `shard.CPC-bazho-ZVGX8` | c15 | S3/S3-21830-seller-de-growing |

Each row has `start_retry=1` and the error `pane for session ssgXXXX did not connect within 120000 ms`.

`ssg-debug.sh collect h4.28 h4.11w.onx.r1` did not cover c11/c15. The SET is `h4.28`; `h4` fails with "unknown SET".
The run dirs hold only response.json. The evidence came from the wserver service log on each box,
`/home/bazhou/.local/state/wwwrootsdx/logs/service.log`.

## What the service log showed (S1)

- **c11 and c15:** every start went `pane.listening -> workbook.prepared -> excel.launched -> connect_timeout`, about 120 s after launch.
  The lifetime count of `"session.ready"` on both boxes was **0**.
- **c04 / c09 (passing):** `pane.connected` arrives about 7 s after `excel.launched`. Lifetime `session.ready` is 403 on c04 and 21 on c09.

So this was not capacity or flakiness. Those two boxes had never brought a pane up. The existing
`WSERVER_START_RETRIES` retry only doubled the cost, to about 266 s per case.

## Root cause (S2, measured)

The service (`service-main.js`, user bazhou, started from tmux) has **no `WSL_INTEROP`** in its
environ, so Windows calls go through the default `/run/WSL/{1,2}_interop`. I probed which Windows
session each socket lands in with `WSL_INTEROP=<sock> powershell.exe ... GetCurrentProcess().SessionId`:

| box | sockets -> session |
|-----|--------------------|
| c11 | `1_`, `2_`, `12985_` -> **0** ; `1419940_` (newest) -> 2 |
| c15 | `1_`, `2_`, `3006_` -> **0** ; `3435051_`, `3462579_` -> 2 |
| c04, c09 | every socket -> 2 |

As bazhou with a clean env, the default interop gives SessionId 0 on c11/c15 and 2 on c04.
On c11/c15 the WSL VM was booted (Oct 10) from a non-interactive context, so its init-level interop
sockets belong to **session 0**, which has no desktop. EXCEL.EXE spawned through them starts and returns a pid,
but it has no window (`MainWindowHandle 0`). The add-in pane never renders, so it never connects back.
This is the same class as `session-0-cannot-launch-excel.md` and `273.abdabf` (c11 row), reached by a new
path: `query user` shows bazhou session 2 (Disc) alive, but the service talks to Windows
through a session-0 socket.

Why the existing guards missed it: `queryWindowsTemp` already repicks a live interop socket, but it
only checked that `$env:TEMP` is a user TEMP. A session-0 socket for the same user returns the user's TEMP,
so it passed.

## Fix (upstream, no retry-padding)

wwwrootsdx 1d8ec71, `service/src/windows-helper/runtime-deps.ts`:

- The interop probe now prints `SessionId|TEMP`.
- `queryWindowsTemp` **skips any socket in session 0** and repicks the newest interactive one. It writes that
  socket back into `process.env.WSL_INTEROP`, so the later EXCEL.EXE spawn uses it too.
- If every socket is session 0, it throws `NO_INTERACTIVE_INTEROP` at start instead of hanging for 120 s.
- Tests: `service/tests/windows-temp.test.ts` gets two new cases. `npm run verify`: 417/417.

## Verified

- I deployed 1d8ec71 (dist) to c11/c15 and ran `wwwrootsdx-mcp request-restart` as bazhou.
- `bin/walt-smoke.sh` run on each box as bazhou printed **SMOKE_PASS answer=42 written=42** on both.
- On both boxes `session.ready` went from 0 to 1, with `pane.connected` about 10 s after `excel.launched`
  (c11 09:57:09 -> 09:57:20, c15 09:57:08 -> 09:57:18).
- Bundle: clean clone + build.sh + tsc + bundle:helper + make-release.sh = 18,092,235 B, 460 files.
  `bundle-verify --manifest` 460/460. `bench-manifest --check` ok, wserver 1d8ec71, dist 1f9fb73ac0a51b3f.
- Still open: J.2's test_tool (0 `pane_connect` in the next 28-wide iter) is measured at J.7.

## Repeatable check

```sh
for s in /run/WSL/*_interop; do printf '%s ' "$s"; WSL_INTEROP=$s \
  /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -Command \
  '[Diagnostics.Process]::GetCurrentProcess().SessionId'; done
```

If every socket prints 0, the box needs an interactive WSL start: open a WSL shell from the user's RDP/desktop session.
The service now says so (`NO_INTERACTIVE_INTEROP`) instead of timing out.

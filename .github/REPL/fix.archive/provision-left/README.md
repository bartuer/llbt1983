# provision-left: Excel + docker that provisioning never laid down

Found by plan 02 5.2 (2026-10-01): of 31 boxes only c00-c08, c17 (and
helix, Excel only) can run an Excel eval leg. The rest are blocked on
installs that `provision-wsl.sh` / `excel-stage.sh` stopped short of.
One issue file per box here (`<box>.md`); each is a room task in `repair`
pinned to that box. **18 need no human. 2 do -- see HITL below.**

| class | boxes | missing |
|---|---|---|
| Excel only | c09* c10 c11 c12 c13 cj00 cj01 cj06-cj11 | Office DevMain |
| container + Excel | cj04 | officeagent-dev (docker OK) + Office |
| docker + Excel | c14 c15 c16 cj02 cj03 cj05 | Docker CE, image, container, Office |

\* c09 = the pilot, DONE (proves step B unattended, no reboot).

Every box has `bazhou 2 Disc` (a disconnected interactive session), so the
session-0 trap (fix.archive/session-0-cannot-launch-excel.md) does not
block: setup.exe's C2R service lays Office down from session 0 fine, and
Excel launches via the interactive task bridge as on c00-c08.

## A. docker + image + container (run ON the box as root, cluster >= this commit)

```
command -v docker || { curl -fsSL https://get.docker.com | sh
  cp -n /lib/systemd/system/{docker,containerd}.* /usr/lib/systemd/system/ 2>/dev/null
  systemctl daemon-reload; systemctl enable --now containerd docker; }
docker version --format '{{.Server.Version}}'          # SERVER, not CLI
# image: OneDrive copy if present (c14 has it), else build (58/D.1 traps)
T="/mnt/c/Users/bazhou/OneDrive - Microsoft/fleet/officeagent-devlatest.tar.gz"
docker image inspect officeagent:devlatest >/dev/null 2>&1 \
  || { [ -s "$T" ] && gunzip -c "$T" | docker load; } \
  || bin/harness-h1.sh <box>                               # oa-build.sh path
bin/container-up.sh                                        # --env-file ctr-llm.env
```
:trap: Ubuntu 26.04 `/lib` is a real dir -> units invisible to systemd (the
`cp -n`). :trap: a OneDrive file can be a 0-byte placeholder
(onedrive-artifact-bus.md) -- check `-s` and that `docker load` prints a tag.

## A2. api-server :6010 (MEASURED c14/c15 2026-10-01, task 95acc5)
A alone leaves the container `unhealthy` with nothing on :6010: the bind-mounted
`/workspace/OfficeAgent` from the oa.bundle clone has NO `node_modules`, so
`dev-loop.sh` dies right after "Fixing workspace symlinks". From the driver:
```
bin/npm-auth.sh <box>     # non-interactive, GCM ADO token -> FEED=OK
bin/harness-h2.sh <box>   # yarn install on the distro (~2-4 min) + api-server -> H2=PASS
```
:trap: keep OfficeAgent at the commit the IMAGE was built for (190017e on the
Sep-17 image). c16 was fast-forwarded to 21509d4 mid-install, which renames
`@officeagentskills` -> `@officeagent-skills`; the old image's `/app/api` then
dies `Cannot find module '@officeagent-skills/genui'` (dev-loop exits, DOWN).
If the checkout MUST stay newer (c16 2026-10-01: plan 49 S.1 pulled it to
53ebe39 and built `officeagent:merge-53ebe39` from it), match the IMAGE to
the checkout instead of reverting it under a live build (task efbb72):
```
docker rm -f officeagent-dev && IMAGE=officeagent:merge-<sha7> bin/container-up.sh
bin/harness-h2.sh <box>   # -> H2=PASS; svc aserver=ok
```
Leave the `officeagent:devlatest` tag alone (merge-image-build.sh restores it).

## B. Excel, unattended (MEASURED on c09, ~17 min incl. 4 GB CDN pull)

```
EXCEL_TIER=wsl bin/excel-stage.sh <box>     # needs /workspace/OfficeAgent
ssh <box>wsl -f 'cd /mnt/c/temp/officeinstall && setsid nohup \
  /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile \
  -ExecutionPolicy Bypass -File "C:\temp\officeinstall\reinstall-devmain.ps1" \
  -SkipUninstall -SkipReboot > /tmp/excel-install.log 2>&1 </dev/null &'
# poll: pgrep -f '[r]einstall-devmain' ; tail /tmp/excel-install.log
# expect STEP VERIFY: EXCEL.EXE ProductVersion = 16.0.20306.20002 [OK]
```
:trap: `excel-stage.sh` dials `<box>u`; that tier is not rendered on every
box's ssh config -> `EXCEL_TIER=wsl` (root works on /mnt/c).
:trap: **do NOT reboot** (STEP 11 asks for it). With no AutoAdminLogon the
reboot ENDS session 2 and Excel can never launch again without a human
logon. c09 PASSed without one.
:trap: fresh Office has no `HKCU\...\16.0\WEF`; wwwrootsdx < 8db05d9 then
fails `registry key ... does not exist`. Pull wwwrootsdx >= 8db05d9, or
once: `powershell.exe -c 'New-Item HKCU:\Software\Microsoft\Office\16.0\WEF\Developer -Force'`.

:trap: STEP 0 preflight probes `\\offdog:445` and dials MSFTVPN; off-VPN boxes (c14: rasdial 628)
die there. Add `-SkipPreflight` (excel-stage only patches setup.exe reads, not the probe).

## B2. WebView2 149 pin (MEASURED cj00 2026-10-01: without it the pane never connects)

Excel B alone -> `pane for session c1 did not connect within 240000 ms`
(Excel exits; no CDP).  c09 passed because it ALREADY had the pin.
```
WV2_SEED_BOXES=c09,c01 FLEET_SSH_BOXES=<box> bin/wv2-supply.sh supply   # tree -> C:\WebView2Pinned
#  (driver == target box: fanout rc=255 -> just `tar xzf /tmp/wv2-149.0.4022.98.tar.gz -C /mnt/c/WebView2Pinned`)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Windows\Temp\pin-wv2-149.ps1'   # no -SkipExcelKill: the script has no such param (rc=1 NamedParameterNotFound, helix 2026-10-13)
reg.exe add "HKLM\SOFTWARE\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments" \
  /v EXCEL.EXE /t REG_SZ /d "--remote-debugging-port=9223" /f         # c09 has it; pin script does not set it
```
:trap: the BrowserExecutableFolder policy may already point at
`C:\WebView2Pinned\149.0.4022.98` while the DIR IS ABSENT (cj00) -- check the exe.
:trap: CROSS-ISLAND seed (odsp box <- c09 via ProxyJump cj00) MUST ride the bulk
tunnel: `rsync -a --partial -e bin/ssh-bulk c09wsl:/mnt/c/WebView2Pinned/149.0.4022.98/ /mnt/c/WebView2Pinned/149.0.4022.98/`.
MEASURED 2026-10-01: c14+c15 plain `ssh c09wsl tar` = ~200 KB/s each on cj00's control
tunnel -> svc relay bulk:2 (repair task 1a3571); on ssh-bulk ~270 KB/s each (no faster)
but OFF the control tunnel: relay bulk:0, relayed logins unaffected.
An interrupted rsync leaves `.msedge.dll.XXXXXX` (~300 MB) in the tree (c14: 925M vs 661M).
Grade with a per-file md5 diff against c09 (`find -print0 | sort -z | xargs -0 md5sum`;
plain xargs splits on the `Trust Protection Lists` dir), not `du` or the exe alone.
:trap: eval-wave ships the DRIVER's `parallel-chat.js`; a driver wwwrootsdx
< b13707a fails every leg in 0.2 s "reading 'replace'".  Its remote is
`msradki`, not `origin`: `git fetch msradki && git merge --ff-only msradki/master`.

## B3. excel-agent LFS stubs (MEASURED c14/c15 2026-10-01)
Pane connects, then NO ANSWER; api-server log says `Agent not found ... excel-agent`. The bind-mounted
OfficeAgent clone has LFS POINTERS (c14: 2156), so gulp `generateTemplatePrograms` dies (jszip "end of
central directory") and `src/generated/skills/` is missing. Fix:
```
cd /workspace/OfficeAgent && grep -rl --exclude-dir=node_modules -m1 '^version https://git-lfs' \
  skills/microsoft-finance plugins/microsoft-finance | grep xlsx > /tmp/x && \
  rsync -t --files-from=/tmp/x c00wsl:/workspace/OfficeAgent/ ./      # sha256 must = pointer oid
docker exec -w /workspace/OfficeAgent/agents/excel-agent officeagent-dev node gulp-tasks/generate-template-programs.mjs
docker exec -w /app/api officeagent-dev node -e 'require("@officeagent/excel-agent")'   # no throw
```

## C-revert. 20527 -> 20306.20002 (plan 61 Phase C; MEASURED c00 2026-10-01, see c00.md)

revert-to-devmain.ps1 alone does NOT get there.  Three traps, in order:
```
# 1. stale Beta CDNBaseUrl (492350f6) -> revert STEP 2 exits 5.  Check UpdateChannel = ea4a4090 first, then:
reg.exe add 'HKLM\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' /v CDNBaseUrl /t REG_SZ \
  /d 'http://officecdn.microsoft.com/pr/ea4a4090-de26-49d7-93c1-91bff9e53fc3' /f
# 2. revert's /update has no target -> ROLLS FORWARD (c00: 20527.20000 -> .20002).  Downgrade explicitly:
powershell.exe -c '& "C:\Program Files\Common Files\Microsoft Shared\ClickToRun\OfficeC2RClient.exe" /update user updatetoversion=16.0.20306.20002 displaylevel=false forceappshutdown=true'
#    poll EXCEL.EXE ProductVersion (~2 min) AND VersionToReport (a few min later) for 20306.20002
# 3. disable-office-updates.ps1 AFTER C2R settles; check exit 4 (Feature Updates tasks re-registered) -> run it again
```

## C. verify (done_when)

```
find "/mnt/c/Program Files/Microsoft Office/root/Office16" -name EXCEL.EXE | wc -l   # 1
docker ps --filter name=officeagent-dev -q                                           # non-empty
bin/eval-wave --boxes <BOX> --per-box 1        # PARALLEL_CHAT_PASS 1/1
```
Then append `## STATUS: DONE <ts> <sha>` to `<box>.md`.

## HITL (the 2 that need a human)

1. ~~**helix WV2 pin**~~ CLOSED 2026-10-13 (repair 20261013T034508Z-1d0958): run from helix's own
   WSL session, `pin-wv2-149.ps1` was admin -> POLICY_EXCEL=C:\WebView2Pinned\149.0.4022.98,
   UPDATE_LOCKED=yes, rc 0; `bench-ready.sh -b helix` READY L1-L5.
2. **Excel build ruling** -- RULED 2026-10-01: "all". Every box runs the
   eval/host pin 16.0.20306.20002 (check-excel-version.ps1 default); the
   20527 boxes c00-c08 c17 revert via revert-to-devmain.ps1 (plan 61 Phase C).
   Gate on every box: `check-excel-version.ps1 -Json` exit 0.

## Swarm result (2026-10-01 09:58Z)
18/19 tasks are done with eval-wave 1/1; c14 (A.5) is still working on
OfficeAgent LFS stubs. Traps the workers found, in addition to the ones above:
- **B2 WV2 tree**: the installer's F17 prints `[OK]` when it writes the pin
  policy, but `C:\WebView2Pinned\149.0.4022.98` can still be ABSENT. Then
  the pane never connects (240 s). Check that `msedgewebview2.exe` exists
  there; if not, copy the tree from a box that has it. Copy within the same
  island: Sydney c14-c16 move ~35 KB/s across islands but 50 MB/s between
  each other.
- **offdog unreachable** (c14): STEP 0 exits 3, so run with `-SkipPreflight`.
- **OneDrive image tarball** may be a dehydrated placeholder. The `-s` size
  check passes but gunzip gets an I/O error. Use harness-h1 / docker save
  from a peer instead.
- **Version gate exit 4 on 18/20**: the installer leaves the three Office
  update scheduled tasks Ready. Run `disable-office-updates.ps1` and the
  gate returns 0. An eval-wave PASS does NOT prove the gate passes.

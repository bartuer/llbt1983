# c08: pane WebView stays on about:blank (Office never navigates to SourceLocation)

2026-10-21, c00_repair_orch. Box c08 (CPC-bazho-U41JR). Symptom in bench: cd05 RETRY
both arms (calls 0) in h113e3; user: "c08 has no progress", "bench stop at 18/19".

## Symptom
Every `start_session` on c08: `pane.listening -> workbook.prepared -> excel.launched ->
session.start_failed connect_timeout` (120 s). Last `session.ready` on c08:
2026-10-16T11:46; box rebooted 10-17 01:35. Every other c01-c16 box was ready at ~03:58Z.

## What the pane looks like (measured)
- UIA: MsoWorkPane "kiss <title>" -> OsfAxControl -> WebView2Holder -> Chrome_WidgetWin_0
  exists and is visible; no NUIDialog / sign-in modal.
- CDP (WWWROOTSDX_PANE_DEBUG=1): the only target is `about:blank`, history length 1,
  transitionType auto_toplevel. A fetch from that page to `https://127.0.0.1:<pane>/index.html`
  returns 200 (fails only on CORS, origin null) -> network + TLS to the pane are fine.
- => Office/OSF creates the WebView but never navigates it to the manifest SourceLocation.

## Ruled out (each measured, c08 == a working box)
| suspect                                        | evidence                                        |
|------------------------------------------------|-------------------------------------------------|
| licensing (grace SKU {3AD61E22..})             | 16/17 working boxes run the SAME grace SKU; only c07 has {149DBCE7..} |
| WebView2 pin C:\WebView2Pinned\149.0.4022.98   | same policy; 412 files, same size+name md5 as c09 |
| wwwrootsdx sha / dist                          | 5415bfe everywhere                              |
| stale WEF\Developer entries                    | removed both (backup C:\temp\wefdev.bak.reg) -> still timeout |
| Wef cache (%LOCALAPPDATA%\..\16.0\Wef)         | moved aside, Office rebuilt it -> still timeout |
| Identity / ADAL profile                        | same keys as c09                                |
| Office build                                   | 16.0.20306.20002, same C2R CDN as c05 (working) |
| root cert / loopback exemption / proxy / disk  | same / same / direct / 165 G free               |
| Office endpoints (login, config16, store, office.js) | same status + latency as c09              |
| Windows KBs                                    | same 4 KBs as c05 (working)                     |

Remaining visible differences vs working boxes: WEF `ADAL_HasCDAddin=0` (c09: 1),
missing `ADAL_LoggedAddins`/`CorpCatalog`/`EntitlementsInvalid` -- i.e. c08's Office never
completed the add-in entitlement/catalog refresh for the signed-in user after the reboot.
These are outputs of a working session, not inputs we can set.

## Ruling
Not a cluster/OA/wwwrootsdx bug. Treat c08 as infra-down for the pane:
1. Bench: `H4W_EXCLUDE=c08` (h4-wide) until a human RDPs in, opens Excel, checks
   File > Account (sign in / "Update license"), opens Insert > My Add-ins once, closes Excel.
2. Verify: `sudo -u bazhou timeout 170 bin/walt-smoke.sh` on c08 -> SMOKE_OK.
3. If still about:blank after (1): Office repair (Quick Repair) from Apps & features.

## Probe recipes that worked
- Session-2 work from WSL: scheduled task, principal `$env:USERDOMAIN\bazhou`, LogonType
  Interactive; run, sleep, unregister, read out-file (screenshots fail while session Disc).
- `WWWROOTSDX_SERVICE_CMD="env WWWROOTSDX_PANE_DEBUG=1 node .../service-main.js" bin/wwwrootsdx-mcp start --tcp`
  -> log `pane.debugger` port -> `curl 127.0.0.1:<port>/json` from WSL.
- A working box with the same SKU (c09), not c07, is the right diff baseline.

## 2026-10-27: c04 joins (cj08_w3g7_orch, repair c04+c08 for G2)
- c04 (CPC-bazho-O35AU): last `session.ready` 10-22T23:22, Windows reboot 10-23T07:31, 0 ready since
  (187 connect_timeout). c08 still down since its 10-17 reboot (494 connect_timeout).
- PANE_DEBUG CDP on c04: the only target is `about:blank` -- same as c08 above. No NUIDialog (only XLMAIN).
- Equal to healthy c05/c01: Office 16.0.20306.20002 + CDN, WebView2 pin 149.0.4022.98, Identity, Privacy/WEF
  keys, session 2 Disc.  Healthy boxes rebooted 10-19 and did not lose the pane.
- No effect on c04: killing 2 orphan pane webview2 (parents dead), clearing 8 stale WEF\Developer sideloads
  (backup C:\temp\wefdev.c04.bak.reg), service restart.
- Pattern: a reboot can leave Office's add-in runtime unable to navigate the pane; only an interactive Excel
  open (human RDP) has fixed it so far.  Same ruling: exclude the box, human RDP steps 1-3 above.

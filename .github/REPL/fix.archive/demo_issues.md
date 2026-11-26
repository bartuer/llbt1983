# demo issues -- playbook demo meetings (owner 2026-11-22T17:20Z: "record this issue to fix.archive demo_issues")

One entry per issue the owner hit in a live demo meeting: what was typed/said, what happened, root cause (file:line),
the fix (or the plan item that owns it).  Append only; mark FIXED <sha> when done.

## Index (status as of 2026-11-23T04:58Z)
| #  | issue | status |
|----|-------|--------|
| D1 | typed "start c01 demo, the garage one" got a "finding the answer" post, not a start; run line sent to 48:notes (no reader since 177 K.2) | open |
| D2 | an attendee outside the organization cannot open shared documents | open (needs a sharing-policy decision) |
| D3 | excel-view closed the agent pane titled "Copilot" | fixed bfd64bf0 -- but NOT the cause of T1 failing (see D6) |
| D4 | a failed turn re-posts T0's report ("T0/4" x4); failed queue items replay on resume | FIXED 11-23 (cluster playbook_run.py this_turn_run, workspace 96d3366) |
| D5 | after STOP, `run garage` refused "already started" | open |
| D6 | after T0 the next turn never starts ("pane never settled", composer=None), then the session/pane closes | FIXED 11-23 (cluster 14186918 excel-view.ps1: the docked agent pane has an EMPTY UIA Name -> was closed at every turn start); live c01 c911f T0 T1 T2 ok |
| D7 | a flow chart posted as an image could not be opened by the outside guest | open (same cause as D2; this meeting answers in text) |
| D8 | owner's Teams web client shows nothing, chat history gone (04:54Z) | cause found: guest left 04:52:17 + re-joined 04:53:01; a guest sees only chat since its own join -- Teams behaviour, no fix on our side |
| D9 | a typed chat line containing a verb word ("run garage", "begin") fires a command; owner: commands need a slash prefix | fixing (chathook typedCmd: "/begin", "/run garage"; c07_meeting_qa) |
| D10 | speech recognition cuts one sentence into two at 2-8 s pauses (e.g. "...web界面的。" / "layout就会好很多。") | fixed chathook eb76177 (ours: the live Turner closed a turn on ARRIVAL time; a late same-speaker segment now re-opens it; not deployed while a meeting is live) |
| D11 | transcript arrival lag 90-298 s during 04:30-04:43Z (median 8.9 s otherwise) | fixed chathook 8c92e62 (ours: backfill re-emitted live rows; deployed c07 05:57Z) |
| D12 | a Chinese question answered from FAQ memory got the stored ENGLISH one-line answer (05:12Z, "11 recorded: 7 open ...") | fixed chathook 2b04ac7 (a FAQ fast hit needs the answer in the question's language; else the judge answers with it as evidence; deploy = next worker start, live worker 51069d46 not restarted) |
| D13 | orchd live: a worker RESTART (SIGTERM leave line) is read as meeting_ended -> meeting_stop, abort, leftovers, warm run on a live meeting | collected (orchd must not treat a worker leave as meeting_ended; owner switched orchd live 07:31Z) |
| D14 | typed /run garage did nothing for 7 min: orchd demo recipe has a task/start row but NO task/run row, while the worker start executor was off (MEETING_QA_START=0 since 07:32Z) | worked around 07:58Z (worker start re-enabled; garage run line said to c01_main); fix = a run row in archive/orchd-recipes/demo.json |
| D15 | per-turn run reports go to=user (owner 1:1 / notes), not the meeting chat: the meeting saw no progress for 28 min while garage 5/5, svb 6/6, scout 6/6 all passed | collected |
| D16 | after a meeting pause the ingest keeps re-subscribing (create_entity / subscribe / stream_ended every ~36 s for 30+ min) instead of backing off until the call or its transcription is live | collected (owner 11:37Z: "file it as a bug: after the meeting stops, don't keep re-subscribing") |
| D13 | owner spoke 06:39-06:45Z, only 2 spoken lines reached the backend (bug 20261123T064106Z-30e7d0) | not ours: Teams' own transcript of the call has the SAME 2 lines (Work IQ delivery + our ingest lossless); speech was not transcribed upstream (audio path / transcription session), recovered after the 06:45:35 recording restart |
| D14 | worker crash-looped 05:27-05:31Z after a call end: create_entity backend_error retryable:false -> ingest exit 1 -> systemd restart every ~15 s, 14 meeting_ended/started pairs (178 F.10, orch finding 20261123T064545Z-ffe64c) | fixed chathook 9b21c09 (between calls backend_error = wait for the next call, like backend_unavailable, bounded by WORKIQ_WAIT_S; deploy = next worker start, live worker 51069d46 not restarted) |
| D14 | three tasks spoken in one breath were split wrong: question 2 held only "第二个任务", its body merged into task 3 (07:05Z, bug 20261123T070717Z-816241) | fixed chathook f4fa332 (the turner splits on enumerators across ASR segments; a turn ending on a bare "第N个任务" waits up to 30 s for its body; deploy = next worker start, live worker 51069d46 not restarted) |
| D15 | one spoken question that switched language mid-way (07:29:19 zh "...frp core的系统吗?...programming的。" + 07:29:34 en "Structured to handle the all events.") was judged as two turns, two IDK posts (bug 20261123T073040Z-8e7b1d) | fixed chathook 4bfd5f1 (join gap from estimated speech END, not start; deploy = next worker start) |
| D16 | spoken capture lost 11:26-11:35Z: 9 subscribes, each stream_ended with 0 segments, backfill seed stuck at 08:55:45Z, owner not told (178 F.26, bugs db3934 5be8b7 8824ef a7992e) | Teams side + ours: Teams' own transcript HAS 9 cues 11:27-11:35Z (Work IQ realtime delivered 0); fixed chathook d3fae98 (ONE meeting-chat warning + room problem after 2 zero-segment streams; seed = latest not-live); heartbeat cluster e1f9ffdb (F.20) |
| D17 | a guest's Mac froze while screen-sharing in the Teams WEB client, could not stop sharing (11:31-11:33Z, 178 F.44, bugs 3d1c52 a0b652) | PROVISIONAL external (Teams web client), owner ruling pending (hitl 20261124T113915Z-f588e6); guest-guide note below |

## D1 2026-11-22T17:16Z -- a typed demo start got a "finding the answer..." holding post instead of starting the demo
- **Owner typed** in the meeting chat (playbook_rehearsal): `start c01 demo, the garage one`
- **What happened:** worker 51069d46 posted `[live] ... Finding the answer from the backend colleague c07_meeting_qa ...`
  (17:16:42) and handed it to c07_meeting_qa as a HANDOFF; the demo chat member did nothing.  c07_meeting_qa started
  garage by hand (playbook-demo.sh --only garage, 17:18:07).  The owner: "start demo is a command, should not respond as
  finding answer".
- **Root cause (chathook):** two parsers, and the typed line fell between them.
  - `src/demo.ts parseCmd` (typed, strict) accepts only `run garage` / `begin` / `start` / `start the demo` ... ->
    `"start c01 demo, the garage one"` -> **null**, so the chat member (`bin/demo.ts` member, chat role) ignores it.
  - `src/demo.ts spokenCmd` (loose) parses it as `{verb:'run', args:'garage'}`, BUT since plan 19 Y.2 (3405708) the
    worker runs spokenCmd only on SPOKEN turns (`bin/meeting-qa.ts`: `!t.typed && isOwner(...) ? spokenCmd(...)`) -- the
    audit's A2 fix ("spokenCmd never on typed turns", to stop questions like "how do I start the garage demo?" firing).
  - So a natural-language typed start from the OWNER is judged as a question -> HANDOFF -> holding post.
- **Fix (proposed, chathook plan 19):** on a typed OWNER line, run `spokenCmd` too (it already rejects questions,
  negations and one-word lines since Y.2), and when it yields start/run, post the room cmd + a short `[live] starting
  garage on C01` ack instead of a holding post; non-owner typed lines stay questions.  Test: `start c01 demo, the
  garage one` typed by the owner -> one `run garage` cmd, no holding post; `how do I start the garage demo?` -> question.
- **Also seen in the same start (cluster 177 K.2):** playbook-demo.sh still sends `follow playbook:` to 48:notes, but K.2
  (93654284) turned off every field's 48:notes reader (`workspace-chat-field` inactive on c01/c04/c07) -> the run line
  had no reader; c07_meeting_qa re-sent it as `room say ... --to c01_main` (17:19:54, delivered 17:19:56).  playbook-demo.sh
  must send the run line the K.2 way (room say to `<box>_main`).

## D2 2026-11-22T17:25Z -- how to share a document with a meeting attendee from OUTSIDE the organization
- **Owner asked** (spoken, playbook_rehearsal): "if an attendee is from outside the organization, how do we share a document
  with them? record it as an issue" -- triggered by 17:12Z: the owner, joined with a personal Microsoft (live) account,
  could not open the brief that `playbook-demo.sh` had attached (SharePoint link).
- **Measured (17:26Z, Graph /chats/{meeting}/members):** 2 members -- `Bartuer Zhou` (aadUser, tenant 72f988bf =
  Microsoft) and `bartuer` (**anonymousGuestConversationMember**: no email, no tenant).
- **Why it fails today (chathook `src/providers/teams.ts attach()`, plan 08 A.1 / cluster R-REPORTSHARE):** every file is
  uploaded to the sender's OneDrive "Microsoft Teams Chat Files" and `/invite`d **read, requireSignIn: true** to each chat
  member's **email**.  An anonymous guest has no email -> is never invited; and a Microsoft-tenant OneDrive link needs a
  tenant sign-in anyway -> a live.com / outside account gets "can't access".
- **Options:**
  1. *Inline the content in the chat* (works now, no permission at all): text / tables as the message body, images as
     hosted content -- what c07_meeting_qa did for the brief at 17:14Z (msg 1795367642302).  Not for xlsx/zip.
  2. *External share link* -- `/createLink {type:'view', scope:'anonymous'}` on the OneDrive item: only if the
     microsoft.com tenant allows "Anyone" links (Microsoft corp policy normally blocks them) -> needs a tenant check
     before relying on it.
  3. *Invite the guest's email as an external user* (`/invite` with requireSignIn true) -- needs the attendee's email
     (an anonymous guest gives none) and tenant external sharing on; the guest signs in with an MSA / one-time code.
  4. *Host outside the tenant* -- push the file to a share the guest can read (e.g. a public / personal store, or the
     guest's own drive) and post the URL; out-of-tenant data rules apply (no internal data).
- **Proposed fix:** in `attach()`, when the chat has an anonymous / external member, ALSO post the file content inline
  when it is text/markdown/html (option 1), and post one line that names the members who cannot open the card; probe
  whether `createLink scope=anonymous` is permitted (option 2) and record the answer here before building on it.

## D3 2026-11-22T17:25-17:31Z -- garage T1/T2 FAIL "pane never settled": our clean-up closed the Copilot pane
- **Seen:** garage on C01 (owner's live demo): T0 PASS 218 s; T1 + T2 FAIL in 122 s each, rec.json detail
  `ssg848965c3: pane never settled (composer=None)` (workspace bin/explore-live.py settle()).
- **Cause:** cluster `bin/excel-view.ps1` step (3) closes every docked pane whose title does not match `-Keep`; Y.6
  (3c89498c) added `Copilot Chat`, but the agent pane on C01 is titled `Copilot` (UIA MsoWorkPane|Copilot, measured
  17:25Z) -> `clean_view()` (now really run per turn via ssh host, also Y.6) closed it at every turn start.
- **Fixed:** bfd64bf0 -- `-Keep` matches `Copilot`; `excel-view-keep.test.sh` checks both names (fails before).
- **Correction 17:55Z (c07_meeting_qa):** this was NOT the cause of T1/T2 failing.  In the 17:42 re-run (D3 fix deployed
  on c01, `-Keep` includes `Copilot`) T1 failed the same way while UIA showed the pane DOCKED (17:48:23
  `panes=[Copilot]`); in the first run UIA also showed `MsoWorkPane|Copilot` docked at 17:25 while T1 was failing.  The
  pane disappeared only later.  The real blocker is D6.
- **Open:** C01's pane must be reopened by hand once (no Copilot button is reachable by UIA in this Excel build, ribbon
  collapsed or not); excel-view's `chat` reopen step finds `no button` there -> needs another reopen path (restart Excel
  with the add-in, or the field's own pane bootstrap).  Garage halted after T3 at 17:32Z, waiting for the owner.

## D4 2026-11-22T17:27-17:32Z -- a FAILED turn re-posts the previous turn's report ("garage repeats T0/4")
- **Seen (meeting chat):** 4 garage [run] reports, all titled `garage [opus] T0/4` with T0's answer -- 17:24:57 (T0 PASS),
  17:27:19 (T1), 17:29:37 (T2), 17:32:24 (T3); only the progress table at the bottom grows (T1/T2/T3 FAIL).  The owner
  read it as "garage repeats turn 0/4".
- **What really ran (c01 case c6fa4):** only T0 was answered.  T1, T2, T3 each settled for 120 s and failed
  `pane never settled (composer=None)` (D3: the Copilot pane was closed) -- no new answer.md, no new sheet.
- **Root cause (confirmed, cluster `bin/playbook_run.py` 425-430, report after every turn):**
  `done_runs = [run dirs that HAVE answer.md]; run = done_runs[-1]` -- "the newest run WITH an answer", a guard added on
  11-16 (c01 ce931: the NEXT turn's empty run dir got picked and nothing was posted).  The guard assumes every turn
  produces an answer.md.  A FAILED turn produces none (explore-live wrote only rec.json verdict FAIL), so after T1/T2/T3
  the newest run with an answer is still T0's -> `explore-case.sh reply <T0 run>` posts T0's title ("T0/4") and T0's
  answer again; only the --progress TSV is current.  The report never looks at THIS turn's result.
- **Why it hid until now:** turns had never failed after T0 in a live demo -- D3 (pane closed by excel-view) made T1-T3
  fail back to back for the first time.
- **Side effect:** workspace `bin/explore-live.py` turn verb unlinks the queue item only AFTER settle(); settle() exits via
  say(False) -> the item stays -> `/workspace/explore/c6fa4/queue/` still holds T1, T2, T3 (FIFO).  A `resume` would
  replay all three before T4.  `STOP` + `run garage` starts a fresh case (--new-id), so it is not affected.
- **Fix (proposed):** (1) report THIS turn's run dir (the one its own explore call created); when its rec.json says FAIL
  (no answer.md), post `garage T<n>/4 FAIL: <detail>` + the progress table, never an earlier turn's answer;
  (2) explore-live.py drops (or moves to queue/failed/) the item it failed on, so one failure is not replayed.
- **FIXED 2026-11-23T03:5xZ (c07_chhk_wx; owner 03:37Z "the demo turn repeat, always T 0/4 bug RCA found and fixed?"):**
  (1) cluster `bin/playbook_run.py` `this_turn_run(rd, t0)`: the report takes the newest run dir created by THIS turn
  (mtime >= t0) that has an answer.md; none -> one chat line `<tag> T<n>/<N> FAIL: <rec.json detail>`, never a reply of
  an older turn's answer.  Test `bin/playbook-run-report.test.py` (c6fa4 layout: T0 answered, T1 rec.json FAIL) 5/5,
  fails before.  playbook-run.test.sh, playbook-run-control, playbook-run-abort green.
  (2) workspace 96d3366 `bin/explore-live.py`: the queue item is moved into queue/failed/ BEFORE settle() and removed when
  the turn finishes -- a failed settle no longer leaves it queued.  Test `bin/explore-live.queue.test.py` fails before.
- **Still open: D6** (the blocker) -- WHY T1 fails after T0 (pane docked, composer=None).  With D4 fixed the owner sees
  `garage T1/4 FAIL: pane never settled (composer=None)` instead of a repeated T0: the real failure, visible.

## D5 2026-11-22T17:37Z -- after STOP, `run garage` is refused "already started" (no Excel, nothing runs)
- **Seen:** owner typed `stop` (17:37:15, garage aborted, its Excel closed) then `run garage` (17:37:42) -> both the
  worker and the chat member acked `run garage: already started (garage)`; C01 showed only the terminal + Teams.
- **Cause (chathook plan 19 Y.3, 359ee99):** `startDecision()` keeps the started playbooks in
  `~/.chathook/demo-started/<chat>.json` and never removes one -- an abort / STOP / END does not clear it, so a stopped
  playbook can never be started again in the same meeting chat.  Y.3 guarded the double start but not the restart.
- **Worked around (c07_meeting_qa 17:41Z):** emptied the started file, reset the control to resume, sent the run line to
  c01_main -> new garage run 17:41:30, Excel up, agent pane docked.
- **Fix (proposed):** the chat member drops a playbook from the started file when its field acks `abort set` / the run
  posts END (run_aborted / run_done event); a re-start after that is allowed.  Test: run garage -> STOP -> run garage =
  two starts; run garage -> begin = one garage.

## D6 2026-11-22T17:46-17:49Z -- after T0 the next turn never starts; then the agent session closes ("pane closed after the first turn")
- **Owner (spoken/typed 17:47-17:48Z):** "when the first turn finishes, the pane is closed, then the second turn can not go
  on based on the first turn -- a serious bug, need fix".
- **Measured, garage re-run on C01 (case c41c7, Excel pid 30020 opened 17:42:19, cluster bfd64bf0 = D3 fix in place):**
  | time (Z) | event (room + c01 rec.json + 5 s UIA watch of Excel)                               |
  |----------|------------------------------------------------------------------------------------|
  | 17:42:15 | T0 run dir; settle 30 s                                                            |
  | 17:46:07 | T0 ok in 200 s (sheets Sheet1, ctxcore_log, ctxcore_work, Analysis); report posted |
  | 17:46:15 | T1 turn_started (queued item, settle() polls the pane for its composer)            |
  | 17:48:23 | UIA: Excel 30020 docked panes = [Copilot]  <- pane still there                     |
  | 17:48:30 | T1 FAIL `ssg4bb9feb5: pane never settled (composer=None)` after 120 s              |
  | 17:48:37 | T2 turn_started                                                                    |
  | 17:48:56 | T2 FAIL `RuntimeError: execute_script: session ssg4bb9feb5 is closing, not ready`  |
  | 17:48:58 | UIA: docked panes = []  <- the agent pane is gone                                  |
  | 17:49:21 | owner STOP -> abort; 17:49:25 Excel exits                                          |
- **Same pattern in the first run (case c6fa4, before the D3 fix):** T0 ok 17:24:57; T1, T2, T3 each `pane never
  settled (composer=None)` while UIA showed `MsoWorkPane|Copilot` docked at 17:25Z.
- **What this means:** the pane is NOT closed when T0 ends.  After T0 the pane stays docked but workspace
  `bin/explore-live.py settle()` cannot find its composer (`STATE_JS` returns `ed=None` for 120 s), so T1 is never typed
  -- turn 2 cannot continue from turn 1.  The session is then torn down ("is closing"), which is when the pane
  disappears and what the owner sees.
- **Root cause:** see ROOT CAUSE below (excel-view closed the pane).  Leads as first written: (1) after a finished answer the pane shows a view without a composer
  (e.g. a result / "new chat" page, or the composer inside a different frame) that STATE_JS does not cover;
  (2) the adapter's script target (`execute_script` on session ssg4bb9feb5) points at the T0 page and no longer sees the
  live pane DOM; (3) what starts the session close after a settle failure (explore-live say(False) path / adapter).
  Next step: capture STATE_JS output + the pane DOM right after T0 on c01, and the explore-live/adapter log around 17:48:56.
- **Workaround:** none confirmed; a fresh run (`STOP` + `run garage`) gets one good turn (T0) only.
- **ROOT CAUSE (confirmed 2026-11-23T04:15-04:40Z, c07_12_056d5e, task 178 F.2):** our own clean-up closed the LIVE agent
  pane at the start of T1 -- `bin/excel-view.ps1` step (3)/(3b) (lines 49 and 52 after the fix; 40 and 43 before):
  `if ($p.Current.Name -notmatch $Keep) { Press 'Close pane' }` plus a WM_CLOSE fallback.
  - **UIA on c01 (read only, 04:2xZ):** the docked agent pane is an `MsoCommandBar` whose own **Name is EMPTY**; its
    title (`kiss <case> <query>`, ssg_agent `wserver_leg.case_title`) sits on the CHILD `Pane`/`Window`.  So `-Keep`
    never sees "kiss" or "Copilot", and `"" -notmatch $Keep` is **True** -> the pane is closed.  D3's `-Keep 'Copilot'`
    fix could not help, and the 17:25Z/17:48Z UIA readings of "Copilot" docked were the RE-OPENED pane (below).
  - **Why only after T0:** playbook_run calls `clean_view()` before every live turn.  Before T0 there is no Excel yet
    (`excel-view {"error":"no EXCEL window in this session"}`); before T1 there is, and the run log records the close
    and the reopen: c41c7 `excel-view {... "panes":[""], ... "chat":"reopened"}` (c6fa4 the same).  Step (5) then
    presses the ribbon "Copilot Chat" button -> a NEW pane webview, not bound to wserver session ssg4bb9feb5.
  - **Chain:** the T0 pane's webview (the one the wserver/adapter session drives) is gone -> `execute_script` lands on
    no composer -> workspace `bin/explore-live.py settle()` reads STATE_JS `ed=None` for 120 s -> T1 FAIL "pane never
    settled (composer=None)"; the session has lost its pane, so wserver tears it down -> T2 "session ... is closing,
    not ready"; T2's clean_view then finds no pane at all (`panes:[]`, `chat:"no button"`) -> the owner sees "the pane
    is closed after the first turn".  Leads (1)-(3) above were symptoms of this one close.
  - **Fix (cluster 14186918):** excel-view judges a docked pane by `PaneTitle(bar Name, first child Name)`, and a pane
    whose title is still empty is NEVER closed (`Closable`: unknown = keep).  Document Recovery and other named panes
    are still closed.  Test `bin/excel-view-keep.test.sh` runs the two functions in pwsh on the measured names
    (`''|'kiss demo 178 D.4 warm (empty case)'` -> keep, `''|''` -> keep, `'Document Recovery'` -> close, ...): 10/10
    PASS after, 8 FAIL before (no PaneTitle/Closable, steps judged the bar Name).
  - **Verified live on c01:** (a) the patched excel-view on the warm Excel: `panes:[""], chat:"shown"`, the session's
    composer still answers `ed:true` (nothing reopened).  (b) garage `playbook_run.py --live --new-id` (opus, chat
    48:notes, case **c911f**, 04:20-04:36Z): T0 ok 255 s (15 recommendations, Analysis sheet), T1 ok 285 s (城市对标:
    15/22 below Jinan at 160 m2, 22/22 at 115 m2), T2 ok 110 s (唐冶润府测算: demand 830, over-supply 47.2%) -- three
    different answers (md5 ac726bec / da60e14f / 32c78228), each with its own `T<n>` report; every clean_view before
    T1/T2/T3 logged `chat:"shown"` (no reopen).  Run stopped by `abort` during T3 (scope T0-T2), case closed, lane
    back to gpt-6.1-sol, c01 warm session restored (demo-warm-box up: ssg58463959).

## D7 2026-11-23T04:48-04:50Z -- a flow chart posted as an IMAGE could not be opened by the outside guest
- **Seen:** the owner asked for a flow diagram of "post a meeting link to my own chat"; c07_meeting_qa drew a PNG and
  posted it inline (hosted content, msg 1795409286434).  Owner (joined as anonymous guest "bartuer"): "I can't open your
  image -- why not draw it in markdown?"
- **Cause:** same as D2 -- a hosted image in a Microsoft-tenant chat needs tenant access; the anonymous guest has none.
  Teams chat does not render Mermaid either.
- **Done in the meeting:** the flow re-posted as numbered text steps + Mermaid source in a code block (msg 1795409379581,
  the image post edited to the same text).  Rule for meetings with an outside guest: text and tables only, no images.
- **Fix (proposed):** with an anonymous/external member in the chat, answers never attach images (render as text/table);
  same switch as D2's proposed fix.

## D8 2026-11-23T04:54Z -- owner's Teams web client shows nothing; chat history gone
- **Owner (spoken):** "strange, my web version shows nothing, all the chat history is gone too -- what is going on?"
- **Measured (meeting chat eventDetail):** `membersLeft bartuer/anonymousGuest` 04:52:17Z, `membersJoined
  bartuer/anonymousGuest` 04:53:01Z (first join 04:21:36Z).  The owner's web client dropped and re-joined as a NEW
  anonymous guest; Teams shows an anonymous guest only the chat from its own join onward -> everything before 04:53 is
  gone from that view (the messages still exist: 45 since 04:20Z for the organizer account).
- **Cause:** Teams anonymous-guest behaviour, not our code.  **Workaround:** join with the organizer (Microsoft) account
  or the desktop app to see the full history; for the guest view, the assistant can re-post a summary on request.

## D9 2026-11-23T05:06Z -- ordinary typed sentences can trigger a demo command
Owner (translated from Chinese): "words like run garage can appear in a normal sentence and trigger a command by accident;
add a special mark such as a slash so that what follows is a command".  Fix: typed meeting-chat lines are commands only
with a leading "/" (`/begin`, `/run garage`, `/halt`); chathook src/demo.ts typedCmd, used by bin/meeting-qa.ts and
bin/demo.ts.  Spoken commands are unchanged (short owner turns, spokenCmd guards).

## D10 2026-11-23T05:04Z -- speech recognition splits one sentence at short pauses
Measured from ~/.chathook/meeting/51069d46/segments.jsonl (85 bartuer segments 04:20-05:04Z): pauses < 2 s are mostly
re-sent revisions, 2-8 s are false cuts inside one thought, > 10 s are real thought boundaries.  Examples: "...web界面的。"
-> 2.6 s -> "layout就会好很多。"; "...向集群发出。" -> 6.0 s -> "命令的。".
- **Root cause (ours, chathook `src/providers/meeting.ts` Turner, used live by `bin/meeting-qa.ts` l.403/690):** NOT the
  speech gap.  `Turner.push` joins a same-speaker segment within T_JOIN = 8 s of the previous one -- offline
  (`turnsOf`) every 2-8 s pair above is one turn.  But Work IQ segments carry no `end`, so live `tick()` closes the
  open turn 8 s after the last segment's start on a clock that advances with ARRIVAL; when the next segment of the same
  sentence arrived late, the turn was already closed and the judge got two halves.  Replaying the fixture the way the
  worker does (arrival order, 500 ms tick), the 4 false cuts (speech gap / arrival gap):
  | pair | speech gap | arrival gap |
  |---|---|---|
  | "我们这个会。" / "往我自己的chat里面发一个link..." | 2.6 s | 9.6 s |
  | "是分辨率的问题吗?" / "不行，这种mermaid的图都不能。" | 7.2 s | 9.3 s |
  | "哦，我知道了。" / "其实我们的这个输入框..." | 3.4 s | 20.1 s |
  | "比方说。" / "Web配置的那个lay out的问题..." | 2.9 s | 8.4 s |
  ("...web界面的。" / "layout..." and "...向集群发出。" / "命令的。" above arrived < 8 s apart and were already joined
  live, apart from the D11 backfill duplicates.)  The "continuation word" heuristic of the proposal is not needed: a
  real thought boundary is > 10 s (36 in the fixture), above T_JOIN.
- **Fix (chathook eb76177):** Turner keeps the turn `tick()` last closed; a same-speaker push within T_JOIN of its last
  segment, with no other speaker in between, re-opens it (new turn i, `cont` = old i, joined text).  Pauses > T_JOIN
  and another speaker in between still split.  Live == offline on the fixture.
- **Test:** chathook `test/meeting-d10.test.ts` on `test/fixtures/meeting.d10.segments.jsonl` (53 segments of
  51069d46 04:44-05:12Z; the 04:35 worker-restart re-ingest and the D11 re-deliveries removed): 4 false cuts -> one
  turn each; 36 boundaries > 10 s stay split; live turns == offline `turnsOf`.  2 of 3 failed before; npm test 230/230.
- **Known limit:** the first half was already judged when the re-opened turn closes, so the judge sees the half and
  then the whole sentence (the whole one is a new turn i).  The judge's DUP check covers a repeated question.

## D11 2026-11-23T04:30-04:43Z -- transcript arrival lag up to 298 s
`at - ts` per segment: median 8.9 s, but 16 segments between 04:30 and 04:43 arrived 90-298 s late (owner noticed
"the recording system has some delay").
- **Root cause (ours, chathook `bin/workiq-rt.mjs`; not Work IQ):** all 29 rows with lag > 30 s are `src:"backfill"`
  DUPLICATES of rows the live SSE had already written 2-25 s after speech.  Two bugs in `fresh()` (dedupe), l.44-50 @bb55273:
  1. key = `seg.ts + speaker`, but the live SSE `audioCaptureTime` has ms (`04:30:48.869Z`) and the backfill
     `audioCaptureDateTime` is whole seconds (`04:30:48.000Z`) -> the key never matched a live row;
  2. `seen` lives in memory only: each `systemctl restart chhk-meeting@51069d46` (04:35:30, 04:40:30, 04:44:27, 05:11:39,
     05:24:09 -- deploys during the demo) started empty and the first subscription backfilled the last 300 s
     (`backfill 11/2/8/6/4 new lines around <now-300s>` in the journal) -> every line of the past 5 min arrived again.
  The duplicates were also judged again (the owner saw old questions handled twice).
- **Measured (segments.jsonl 04:28-05:27Z):** all rows p95 243 s; `src=workiq` only: n=94, median 7.7 s, p95 18.8 s,
  max 25.2 s.  Live lag scales with utterance length (it arrives at speech END, ts = speech START): <15 chars median
  3.7 s, 15-30 7.4 s, 30-50 10.9 s, >50 17.9 s -> the remaining lag is Work IQ end-of-utterance delivery (external),
  not ingest.  The ":test_tool: p95 <= 15 s" holds for short turns only; long sentences are bounded by their own length.
- **Fix (chathook 8c92e62):** key = capture SECOND + speaker; `preload(--out)` seeds the dedupe from the lines already
  written, so a restarted worker does not re-emit them.  Test `178 F.6` in `test/meeting-y7.test.ts` fails on bb55273
  and passes after; `npm test` 227/0.  Deployed c07 05:57Z when no meeting was live (`dedupe seeded with 141 lines`).

## D12 2026-11-23T05:12Z -- a FAQ memory hit answers a Chinese question in English
The owner's screenshot (msg 1795410749261, 390x935 Teams web side panel) shows "[live] (FAQ) bartuer" followed by the
fact's English one-line answer ("11 recorded: 7 open ...") to a Chinese question.  The fact store keeps --a in English;
the FAQ fast path (bin/meeting-qa.ts M.2) posts it verbatim.  Expected: answer in the asker's language, or link the
full answer post.
- **Measured (c07 journal, worker 51069d46):** 05:09:15 c07_meeting_qa answered the Chinese question "统计一下，现在还在
  收集和分发以及正在修复的bug..." in the chat with an ENGLISH fact (FAQ d013dc6f1020632a, reviewed good).  The worker
  restarted at 05:11:45 and re-judged the turn: `FAQ HIT turn 1 1.00 d013dc6f1020632a` -> `POSTED 1795410715920` with
  that English body, no model call.  The match is on the QUESTION (exact repeat, 1.00); nothing looked at the answer.
- **Root cause (chathook src/faq.ts `hit()`):** the fast path checked the score and the review only, never the
  language of the stored answer.  The judge's rule "answer in the language of the question" never ran (no model call).
- **Fix (chathook 2b04ac7):** `hit()` takes a record only when `langOf(answer) == langOf(question)` (any CJK
  ideograph = zh).  A mismatch is not a fast hit: `find()` still hands the record to the judge as evidence, and the
  judge answers in the question's language (one model call, ~4 s, instead of 0.6 ms).  A same-language hit is
  unchanged.  test/meeting-f8.test.ts (fails before 0/2): the D12 record (zh question + en answer) -> no fast hit, the
  worker replay posts the Chinese answer and the judge saw the FAQ evidence; zh/zh and en/en still hit.  npm test
  232 pass 0 fail.  Deploy: the next worker start loads it; the live worker 51069d46 on c07 was NOT restarted (a
  call may be on).

## D13 2026-11-23T06:39-06:45Z -- the owner spoke, the backend captured only 2 lines
Bug 20261123T064106Z-30e7d0 (owner, typed 06:41Z: "We have spoken, but the backend seems not to capture or process the
spoken stream").  Worker chhk-meeting@51069d46 on c07 (playbook_rehearsal, the adopted warm meeting).
- **Timeline (journal + meeting-chat system events, Graph /chats/<id>/messages):** worker waits `not live` from 06:31Z
  (2 s retry, W.3) -> callStarted fc0489ce 06:39:01.54Z -> `subscribed 21002080..` 06:39:01.73Z (0.2 s after the call
  event) -> `backfill 0 new lines around 06:38:54Z` -> callRecording + callTranscript started 06:39:05Z -> 2 spoken
  segments (06:39:15 "...playbook rehearsal...", 06:43:29 "哦。") while typed turns kept flowing -> recording/transcript
  #1 ends 06:45:35Z, a new recording starts 06:45:36Z -> from 06:45:41Z every utterance arrives again (5 segments in
  35 s, lag 3-11 s; the owner's 06:45:41 line is "can you get my voice now?").  No `dropped` / `sse idle` /
  `resubscribe` line in the journal: ONE subscription carried the whole call, the SSE never broke.
- **Root cause (NOT ours): Teams itself did not transcribe the speech.**  The call's own Teams transcript
  (`/me/onlineMeetings/<id>/transcripts`, the one created 06:39:05.06Z, ended 06:45:35.64Z, fetched as VTT via Work IQ)
  contains EXACTLY two cues -- 00:00:13.6 "我们其实也有...删掉。" and 00:04:27.9 "哦。" -- the same two lines, same
  times, that segments.jsonl has as `src:"workiq"`.  So Work IQ delivered everything Teams produced, and our ingest /
  dedupe (8c92e62 capture-second key, preload) dropped nothing: 2 produced = 2 delivered = 2 written.  The loss is
  before the transcript: the audio Teams' transcription heard (mic muted / another audio device / the speech came from a
  second client -- an anonymous `bartuer` guest joined 06:47Z, and the 05:27Z lines of the earlier call came from that
  guest identity) or a stalled transcription session that the 06:45:35 recording restart reset.
- **Evidence we can check next time in 10 s:** compare `segments.jsonl` (src workiq) with the call's Teams transcript
  VTT for the same window: equal -> upstream (audio / transcription), our side fine; VTT has more -> ours (ingest).
  Also look at the meeting chat system events for a recording/transcript restart in the window.
- **Fix:** none in chathook (no defect found).  Owner-side check when speech is missing: the live caption pane in Teams
  shows the same text Work IQ gets -- no caption = no transcript = nothing to answer; restart transcription or check the
  mic / which client is speaking.  Not ours to auto-heal (no API restarts a stalled transcription inside a call).

## D14 2026-11-23T07:05Z -- three spoken tasks, task 2 lost its body (cluster 178 F.9)
- Owner (spoken, translated): "the split of these three tasks is not right: the second one only has 'second task' and
  does not say what the task is; it got mixed with the third" (07:06:45Z, bug 20261123T070717Z-816241).
- MEASURED (c07 ~/.chathook/meeting/51069d46/segments.jsonl l.182-183): ASR segment 07:05:41.669Z
  "第一个任务，列出整个cluster里面所有demo readiness的机器名。第二个任务。" and 07:05:51.189Z
  "测试一下那个慢思考的回血是不是work第三个任务，汇报一下计划1 7 8的执行情况。..." -- the ASR cut fell right AFTER the
  enumerator "第二个任务", and the next segment came 9.5 s later (> T_JOIN 8 s).  The turner made one question per
  segment: Q1 = task 1 + the bare "第二个任务", Q2 = task 2's body + task 3.  ASR glued "work第三个任务" (no separator).
- Cause: turns were cut only by speaker + time gap; nothing knew that "第N个任务" opens a new question, or that a turn
  ending on one is incomplete.
- Fix (chathook f4fa332, src/providers/meeting.ts Turner): (1) a closed turn is split before every enumerator
  (第N个任务|问题|条|点|项 anywhere -- CJK is glued by ASR; first|second|third|next ... task|question only at a sentence
  start); (2) a turn ending on a bare enumerator stays open for the same speaker's next segment up to T_ENUM_MS 30 s
  (live tick + offline turnsOf the same).  No false split on 第二天 / 第一次 / 我第一个想问 / "first of all" /
  "the first task is done".
- Test: chathook test/meeting-f9.test.ts on the 2 real segments -> 3 questions, each with its own body
  ("第一个任务，列出...机器名。" / "第二个任务。 测试一下那个慢思考的回血是不是work" / "第三个任务，汇报一下计划1 7 8...");
  4/5 failed before; npm test 240 pass 0 fail.
- Deploy: the live worker 51069d46 (call may be on) is NOT restarted; the next worker start loads it.

## D14 2026-11-23T05:27-05:31Z -- the meeting worker crash-loops after a call ends
178 F.10 (orch audit 06:4xZ, finding 20261123T064545Z-ffe64c).  Worker chhk-meeting@51069d46 on c07.
- **Journal:** 05:27:21Z the call ends -> `unsubscribed`, `ingest exited 0`, state stopped.  The unit restarts and the
  new ingest's first subscribe gets `FAILED create_entity: {"code":"backend_error","message":"The transcript backend
  rejected the request.","retryable":false,...,"category":"internal"}` -> `ingest exited 1` -> `ingest failed (exit 1)`
  -> systemd `Restart=on-failure` (10 s) -> the same again every ~15 s until 05:31:49Z: 14 meeting_ended /
  meeting_started pairs on chathooks.  With orchd live each pair would run the D.2 cleanup row (meeting_stop, abort,
  leftovers, event_review) and then W.4 re-warm.
- **Root cause (ours):** `workiq-rt.mjs` `waitSub()` waits only on `backend_unavailable | not be live |
  meeting_not_found`; any other error is thrown out of `live()` -> exit 1.  Right after a call ends Work IQ answers
  `backend_error retryable:false` for the same meeting -- it means "no call to subscribe to", not "never".
- **Fix (chathook 9b21c09):** `backend_error` joins the wait set: the ingest keeps retrying every WORKIQ_RETRY_S (2 s)
  and subscribes when the next call starts; still bounded by WORKIQ_WAIT_S (3600 s), so a meeting that really rejects
  us ends the worker ONCE, not in a loop.  test/meeting-f10.test.ts (fails before: "the ingest died on the
  non-retryable error"): call 1 ends -> 3 x backend_error retryable:false -> call 2 subscribed -> both calls' segments
  written, 2 call_ended, no exit.  npm test 239 pass 0 fail.
- **Deploy:** next worker start (the live worker 51069d46 was not restarted -- a call may be on).

## D13 2026-11-23T07:33Z -- orchd treats a worker restart as the meeting ending
Owner (07:31Z, translated from Chinese): "turn this switch off now, we want to try the new system" -> orchd on cj00 set
ORCHD_DRY=0 (drop-in zz-live-owner-0731.conf) and the meeting worker set MEETING_QA_START=0 so only orchd starts
playbooks.  Restarting the worker for that env posted `leave "meeting worker 51069d46 stopped (SIGTERM)"`
(20261123T073304Z-dbaf2c); orchd folded it as milestone/meeting_ended and ran meeting_stop, abort, leftovers,
event_review, warm on a meeting that was still live.  The worker was restarted by hand at 07:33:27Z and stayed up.
Fix wanted: a worker leave is meeting_ended only when the meeting itself ended (Work IQ terminated / the trigger's stop),
not on SIGTERM from a restart.

## D15 2026-11-23T07:29Z -- one zh->en question answered as two (cluster 178 F.12)
- **Segments (c07 51069d46 l.232-233):** 07:29:19.109 `你们现在用的系统是frp core的系统吗?就是说有一个functional reactive
  programming的。` (arrived 07:29:35.8, lag 16.7 s) + 07:29:34.029 `Structured to handle the all events.` (lag 6.7 s), same
  speaker -> turns 66 + 67, two IDK posts.
- **Root cause (chathook `src/providers/meeting.ts` Turner.push, @aab4aae):** segments carry no `end`, so the join gap was
  START to START (15 s > T_JOIN 8 s).  The first segment was spoken for ~14 s (it arrives only after it ends): the real
  pause was ~1 s.  The language switch only made Work IQ cut there; F.5's re-open had the same start-to-start rule.
- **Measured (215 live segments 51069d46):** delivery floor min 1.96 s, 1-3-char segments median 2.57 s; ~0.28 s per CJK
  char, ~0.65 s per English word (median) -> long segments explain lags of 15-25 s.
- **Fix (chathook 4bfd5f1):** `spokeEnd(seg)` = `at` - 3 s (T_DELIVER_MS), clamped to [ts, ts + 30 s] (a late backfill copy
  proves at most 30 s of speech; no `at` = old behaviour); the join / re-open gap = next start - that end.  The F.5 boundary
  test now measures the pause from the speech end too (9 fixture pairs that were "> 10 s start-to-start" are 0-7 s pauses
  after long segments, e.g. "...宽度在网页版跟。" | "windows上是不同的。"); the 4 F.5 false cuts and all F.9 cases are unchanged.
- **Test:** `test/meeting-f12.test.ts` (2 real segments -> 1 question offline + live; fails before), npm test 243 pass 0 fail.

## D14 2026-11-23T07:51-07:58Z -- /run garage did nothing (orchd has no run row)
Owner typed `/run garage` 07:51:08Z; the worker posted cmd 20261123T075108Z-8e18b1 (event task/run, subject garage).
orchd (live since 07:32Z) logged no effect: archive/orchd-recipes/demo.json has rows `start` / `start_not_ready` on
task/start only.  The worker's own start executor had been turned off (MEETING_QA_START=0) so only orchd would start
playbooks -> nobody started garage.  Owner (07:53Z, 07:54Z): "10 s passed but nothing happen", "only see a warm empty".
Workaround 07:58Z: MEETING_QA_START drop-in removed (worker executes start/run again), playbook-demo --only garage, and
the run line said to c01_main (D1: the pool chat is still 48:notes) -> playbook_run.py --live running on c01.
Fix wanted: a task/run row (playbook_start --only <subject>) in the demo recipe, and the run line to the field CLI.

## D15 2026-11-23T08:15-08:43Z -- run reports never reach the meeting chat
garage cd0ec (c01) 5/5 fail 0 1586 s, svb c0095 (c04) 6/6 pass 1676 s, scout c349e (c07) 6/6 pass 1707 s -- the meeting chat
shows NO [run] line (link messages 08:13-08:40Z).  /tmp/pb-svb log: "report T4 rc=0 EXPLORE report sent to=user reply_to=none
turn=T4 msg=1795423162763" -- the runner's report target is the user, not PLAYBOOK_CHAT.  The run line carried
PLAYBOOK_CHAT=<meeting chat> (said to cNN_main 08:14Z), so the field CLI launch or explore-report drops it.  Owner (08:38Z)
had to ask "how far are the three playbooks".  Fix wanted: reports to PLAYBOOK_CHAT when set.

## D16 2026-11-23T09:00-11:36Z -- the ingest re-subscribes forever while the meeting is paused
Owner (11:37Z, spoken, translated from Chinese): "yes, file this as a bug: after the meeting pauses, don't keep
re-subscribing."  c07 chhk-meeting@51069d46 (started 09:00:37Z): "meeting not live yet -- waiting" polls (5 s) until 11:15Z,
then from 11:26:42Z a subscribe every ~36 s (create_entity + subscribe + stream_ended after ~30 s + backfill of the old
08:55Z window) with 0 segments, because the call was live but transcription was off.  Each round costs Work IQ calls and
a backfill of a stale window.  Fix wanted: exponential back-off on consecutive empty subscribes (cap ~5 min), backfill
seeded from the new call, and one heartbeat DRIFT (178 F.20) instead of silent retries.

## D16 2026-11-23T11:26-11:35Z -- spoken capture lost, and nothing told the owner
178 F.26 (bug 20261123T113003Z-db3934; dups 5be8b7 t1, 8824ef t5, a7992e t6).  Worker chhk-meeting@51069d46 on c07.
- **Timeline (journal + meeting-chat system events):** last segment 08:51:53Z; call ended 09:02:53Z; worker re-armed,
  `backend_error` "not live" until 11:26Z.  callStarted 11:26:03Z, transcription started 11:26:45Z, recording
  restarted 11:27:16Z.  From 11:27:43Z: `subscribed` -> SSE `stream_ended` with 0 segments -> `backfill 0 new lines
  around 08:55:45Z`, every ~37 s.  Recording chunk 11:35:22Z, new recording + transcript 11:35:30Z; the first segment
  arrives 11:35:44Z.
- **Root cause, checked first as asked (D13 / F.7 pattern):** the call's OWN Teams transcript
  (`/me/onlineMeetings/<id>/transcripts`, fetched via Work IQ `fetch`) for 11:27:16-11:35:24Z has **9 cues** (00:00:37
  .. 00:03:51), and the next one (11:35:30Z ->) has 242.  So, unlike D13, Teams DID transcribe; the Work IQ realtime
  feed delivered nothing for that transcript session and resumed with the next one.  Not fixable on our side (no API
  restarts the realtime feed); what was ours: (1) **silence** -- no warning for 8 min; (2) the backfill seed was the
  worker's FIRST not-live answer (08:55:45Z, reset only per wait), so every reconnect asked the wrong window.
- **Fix (chathook d3fae98):** the ingest writes ONE `capture_silent` marker after WORKIQ_SILENT_N (2) consecutive
  zero-segment streams; the worker posts ONE meeting-chat line "spoken capture is not receiving speech" (with the Teams
  restart-transcription hint, EN + ZH) and ONE room `problem stuck` (subject `<id>/capture`).  The seed is now
  `lastTs` || the LATEST not-live answer.  The owner's design call (t6: "after the meeting stops, do not keep
  re-subscribing") is already the code: not live = the 2 s create_entity wait (F.10), no SSE loop; the ~37 s loop was
  WHILE the call was live.  test/meeting-f26.test.ts 2/2 (fails before).  Heartbeat side: F.20 (cluster e1f9ffdb)
  raises a DRIFT row after 600 s without a segment.
- **Next time in 10 s:** compare `segments.jsonl` with the call's Teams transcript for the window: Teams has cues and
  we have 0 -> Work IQ feed (restart transcription in Teams starts a new session); Teams has 0 too -> audio (D13).

## D17 2026-11-24T11:31-11:33Z -- a guest's Mac froze while screen-sharing (Teams web client)
178 F.44 (bug 20261124T113340Z-3d1c52 t130; dup 20261124T113526Z-a0b652 t138).  Meeting 51069d46, guest 容易.
- **What happened (transcript 11:31:38-11:33:36Z):** the guest shared her Mac from the Teams web client to show her
  desktop WeChat; the owner saw only the browser; she could not stop sharing ("没法停止共享") and nothing she clicked
  responded ("我的电脑整个都动不了了").
- **Ours?** Most likely not: the meeting assistant only reads the transcript and the chat, and posts to the chat; it
  has no part in screen sharing.  Status: PROVISIONAL external -- the owner's ruling was asked (hitl
  20261124T113915Z-f588e6) and is pending; the bugs stay open until he answers.
- **Guest guide (for in-meeting guests, web client):**
  - Share a **window or browser tab**, not the whole screen -- sharing a desktop app (e.g. WeChat) from the browser
    client shows only what the browser may capture.
  - **Stop sharing** from the browser's own sharing bar ("Stop sharing" at the top/bottom of the page) or by closing
    the shared tab; if the page stops responding, closing the Teams tab ends the share.
  - **Mac:** the browser needs *System Settings -> Privacy & Security -> Screen Recording* allowed before sharing,
    and a browser restart after granting it.
  - To show a desktop app, the Teams desktop client is more reliable than the web client.

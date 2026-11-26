# RCA: c17_installer session dead loop -- empty responses + rescue rewinds (2026-11-03 00:59-01:17Z)

Session `cdf9840b` (c17, tmux `c17_installer`, cwd /workspace/workspace), alive since 2026-10-17,
~1,148 user turns, events.jsonl ~84 MB / ~56k events.  For plan 58 repairs: use the
detection + recovery sections; do NOT re-run the rescue ladder on this signature.

## Symptom
Every turn returned an empty `assistant.message` (len 0, no tool calls).  The CLI then logged
`accepted turn ended without visible output; emitted session.error`, the user saw
`No response was returned. Send your message again to retry.`, and the process shut down.

## Timeline (UTC, from events.jsonl.bak + ~/.copilot/logs/process-*.log)
| time           | event |
|----------------|-------|
| 05:31Z..00:47Z | 23 compactions, all OK (threshold ~103K of 128K tokens).  Compaction is NOT the cause. |
| 00:55:09-19    | 5 empty auto-nudge user.messages ("You have not yet marked the task as complete...") |
| 00:59:02       | user turn -> nano 400 -> 00:59:09 `session.error` "No response was returned" |
| 00:59:36       | user turn -> same error 00:59:39; 00:59:41 `session.shutdown`.  Log tail: 164x `Failed to dispatch task transition: session not found`, `Cannot invoke native session after disposal has started` |
| 00:59:51..01:08:27 | 6 resume + `continue` cycles, each: empty message -> session.error -> shutdown.  Each left `events.jsonl.rewind.<ts>` (rung 3 of bin/session-rescue.py): 01:00:04, 01:03:46, 01:04:42, 01:07:36, 01:08:30 |
| 01:07:11       | room core: c17_installer `leave` "orchestrator asked c17_installer to take a rest (resume turns returning no response)" |
| 01:08:29       | last resume: `session.model_change` 'Model "claude-opus-5-5" from this session is not available. Using "gpt-6.1-sol" instead.' |
| 01:17:32       | human recovery: history trimmed to 00:08:24Z, standup probe (`Reply exactly: C17_INSTALLER_STANDUP_OK`) OK, new process 2142951 -- healthy since |

## Root cause
**The model path for the session's pinned model failed, and the rescue ladder cannot fix that.**
- The session was pinned to `claude-opus-5-5`.  Resume logs show it missing from the CLI catalog
  (`claude-opus-5-5 is not in the built-in catalog`, then `not available`), together with
  auth failures (`Saved credential could not be read (backend_error)`,
  `Memory is not enabled: Copilot token is required`).  The provider accepted the turn but
  returned nothing, which the CLI reports as the generic "No response was returned".
- session-rescue.py classifies that text as TRANSIENT.  Rungs 1-3 (`continue` -> kill+repair+resume
  -> rewind+resume) all resend to the SAME model, so every rung failed the same way.  Each rewind
  copied the 84 MB log again: 5 rewinds x 84 MB, plus `.bak` and `.prehour`, ~600 MB per session dir.
- The rewinds have byte-identical timestamps in `cdf9840b` and its two fork dirs `8f639cc8`/`bae7e5fc`
  (`.workspace-fork.lock`, same `id:` in workspace.yaml), so one rescue run rewrote all three.
  orch-watchdog's journal shows only `swept 7` (no `ERR -> session-rescue`), so the rescue came from
  an orchestrator `cli <s> --rescue` (cli-sessions.sh), not the timer.

## Contributing factors
1. **Session age/size**: an 84 MB event log means every resume replays ~56k events before the first
   token, so each probe costs minutes and multiplies the I/O.
2. **Constant nano 400 noise**: `Unknown model 'gpt-5.4-nano'` (CLI auxiliary sentiment and other
   aux calls) runs 40-66/h for the whole session lifetime.  It is non-fatal, but it buries the real error.
3. **Auto-nudge burst**: 5 task_complete nudges in 10 s just before the failure.  The nudges were
   empty turns that added load but were not the cause.
4. **Mission Control 409** `dropped_events ~56,440`, so event submission was disabled and the remote
   view went silent.
5. **Session-host churn on resume**: `no hook session`, `MCP session host was replaced during reload`.

## Detection signals (plan 58 / svc-reconcile)
- `grep -c 'accepted turn ended without visible output' ~/.copilot/logs/process-*.log` >= 2 within
  10 min for the same sid.
- `ls events.jsonl.rewind.*` gains more than 2 files within 10 min (a rewind loop).
- `session.model_change` whose message contains `is not available`, or a log line
  `not in the built-in catalog` for the session's pinned model.
- `Saved credential could not be read` in the newest process log.

## Recovery recipe (what worked)
1. STOP all auto-rescue for the sid: no `cli --rescue`, no session-rescue.py, no watchdog resume
   (post maint or leave first).
2. Prove the model path outside the session: a fresh `copilot -p 'say OK' --model <m>`.  If the
   pinned model is unavailable, resume with an available `--model`.
3. Trim history to the last good turn by timestamp (keep a backup), then run a standup probe:
   a one-line prompt that must return an exact token.
4. Only after the probe returns the token, re-issue the real work prompt and say explicitly
   "do not run session-rescue.py".
5. Clean up: delete the `.rewind.*` / `.prehour.*` copies once healthy (~500 MB per dir).

## Prevention (proposed, not yet implemented -> plan 58 phase)
- session-rescue.py: before rung 1, probe the session's model with one tiny completion.  On
  failure or "not available", classify MODEL (not TRANSIENT), skip rungs 2-3, and post an issue.
- Cap rung 3: at most 1 rewind per sid per hour (the `.rewind.*` mtime is the counter).
- Rotate long sessions: when events.jsonl exceeds ~50 MB, checkpoint and start a fresh sid
  instead of resuming.
- Keep nano-400 out of error dashboards (known CLI aux-model catalog gap), so real errors surface.

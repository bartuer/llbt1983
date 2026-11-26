# plan 34 exec result — session fabric

Plan: `.github/REPL/34.session.fabric.org.txt`
Run: 2026-09-26, `/exec_plan` on cj06 (CPC-bazho-Q7NLZ, Ubuntu 26.04, root), peer cj08.
Commit: 9355f59 on origin/master (rebased onto 9ce765c).
Findings (the durable design): [session-fabric.md](session-fabric.md).

## State at close

| group            | counter | state                                   |
|------------------|---------|-----------------------------------------|
| Goal             | [4/4]   | all goals checked                       |
| Phase 1 research | [3/3]   | DONE                                    |
| Phase 2 build    | [3/3]   | DONE                                    |
| Open question    | 34-I1   | `:interrupt_TAKEN_AND_CLOSED:` (flat 5) |

## Items and how each was settled

| item | decision                                                    | evidence                                                                                   |
|------|-------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| 1.1  | name = `host+repo+plan+WI`, `.` in a field written `,`      | tmux 3.6 rewrites `.` and `:` to `_`; `+ ,` appear in no host/repo/plan/WI; target `=NAME:` |
| 1.2  | flat cap 5, default tmux socket, tmux server is the registry | burst of up to 8 requests (6 real `copilot -p`) at lserver :11434: 143/144 x 200, 0 x 429       |
| G4   | name <-> uuid via `--session-id U --name N`, `--resume=<uuid>` | `workspace.yaml` gets `name: N`, `user_named: true`; resume keeps the uuid                  |
| 1.3  | shared attach, bare box name (no `<box>u` alias on cj)       | terminal (`ssh -t cj06 tmux attach`) + emacs 30.1 ansi-term held one slot at the same time from cj08 |
| 2.1  | `bin/orch-slot.sh` = 1-line exec of `plan-route.sh slot`   | verbs: name, parse, start, ls, attach, stop, sid, who; start on an EXITED slot runs `--resume=<ORCH_SID>` |
| 2.2  | uuid minted at start, `--session-id` + `tmux new -e ORCH_SID` | reverse lookup reads the CLI's own `workspace.yaml` `name:` (`slot who <uuid>`)           |
| 2.3  | `:test_tool:` `.github/REPL/34.session.fabric.test.sh cj06 cj08` | 21/21 PASS, and PASS again after the rebase onto upstream                                   |

## Bugs found by the test (fixed)

1. **`ls` printed one row.** The loop's stdin was eaten by `on`/ssh. Fix: read the loop on fd 3.
2. **`pane_state` reported a killed CLI as `running`.** After the CLI died the shell prompt got
   trailing text, and the text check read that as activity. Fix: check `#{pane_current_command}`
   first. If a bare shell is in the foreground, the slot is EXITED.
3. **The ready check matched its own prompt.** The pane echoes the typed command, so the ready
   signal must be a computed answer (`ANS=42`), not a string that appears in the prompt.

## Integration events

- **Push rejected, then rebased.** Upstream 9ce765c added a `--sessions` block, the registry
  `$HOME/.copilot/sessions`, and `bin/cli-sessions.sh` (a `cli` attach-by-name tool). The conflict
  in `plan-route.sh` was resolved by keeping both blocks: upstream `--sessions`, then `slot`.
- **Rules audit.** RULE-15 failed because the pre-commit hook was not installed; linked it locally.
  RULE-4 (`bin/harness-up.ps1:23`) fails with plan 34's changes stashed too, so it predates plan 34.
- **Test cleanup.** One test CLI got HTTP 400 (`content: null`) from the model endpoint and left an
  unnamed session-state dir. It was deleted by hand; session-state was back to baseline.

## Not covered / follow-ups

- VS Code attach is untested: VS Code is not installed on the fleet.
- `bin/cli-sessions.sh` (upstream) overlaps with `slot attach` and keeps a separate registry.
  Reconcile in plan 33 Phase 1 or plan 37.
- Plan 37 item 2.1 was marked `:BLOCKED_ON:` `bin/orch-slot.sh`. It is now in master, so that block
  can be lifted. Plan 37 must use this grammar, not a copy of it.
- The committer field on 9355f59 reads `root@CPC-bazho-Q7NLZ` (no git user on this box). The author
  is correct. Not rewritten, because the commit is already pushed.

# Plan 165 fleet reenv: lessons (2026-11-12)

- Pushing a script to every box as base64 inside fleet-ssh `n=` can fail with
  no error, and nothing lands on any box. Use `git fetch && git show
  origin/master:<path> > /tmp/x` instead.
- `git pull` quietly failing leaves fleet repos behind. Converge them with
  bin/box-pull.sh (R-ALLBOX), and run it in small `-b` batches: fleet-ssh shows
  a long-running command as "(unreachable)".
- The first `session-rescue.py reenv` idle gate only accepted turn_end, so idle
  panes were never resumed. 3e43f6b0 widened it to turn_end/session.error/abort.
- What is left after the sweep is non-BYOK claude-opus panes with `--allow-all`
  that are busy or hung. The script skips them on purpose: resuming one mid-tool
  would kill its work. A pane with tool.execution_start older than about 1 day
  is hung, and its owner decides whether to kill it.

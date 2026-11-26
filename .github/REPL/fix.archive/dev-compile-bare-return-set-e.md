# `dev-compile.sh` dies on a missing optional scope dir

Found 2026-09-13 while trying to reach harness checkpoint H2 (the
api-server supervised in tmux inside the container).

## Symptom

`scripts/dev-loop.sh` starts, prints two banners, then exits — taking the
whole dev loop with it:

    [dev-loop] initial compile + sync...
    === Fixing workspace symlinks ===
    [dev-loop] received EXIT, stopping sidecars + server...

`dev-loop-tmux.sh status` then reports `STATE=BROKEN REASON=session exists
but no dev-loop.sh`. The tmux session and pane are **healthy** — this is
the send-keys launch pattern working as designed, leaving the failure
readable on screen instead of vanishing with the pane.

## Root cause

`scripts/dev-compile.sh` exits 1 at the symlink step. Traced with `bash -x`:

    + repair_scope_links node_modules/@officeagent
    + [[ -d node_modules/@officeagent ]]
    + return
    (script exits 1)

The guard is:

```bash
repair_scope_links() {
  local scope_dir="$1"
  ...
  [[ -d "$scope_dir" ]] || return          # <-- here
```

**A bare `return` propagates the status of the last command**, which here
is the *failed* `[[ -d ... ]]` test — so the function returns 1, and
`set -e` turns that into a fatal exit for the whole build.

The intent is clearly "this optional scope isn't present, skip it". The
fix is one character:

```bash
[[ -d "$scope_dir" ]] || return 0
```

## Why it is easy to miss

The failure is **silent**: `dev-compile.sh` prints the banner, exits 1,
and prints nothing else. Only `bash -x` shows which line did it. And it
only bites when a scope dir is absent, which is exactly the fresh-box case
— a machine that has run `yarn install` once never sees it.

There are three such scopes (`dev-compile.sh:62,68,71`):
`@officeagent`, `@officeagentskills`, `@officeagentplugins`. They fail one
at a time, so fixing the first just moves the error to the second.

## What it was masking

Creating all three dirs plus 97 symlinks let the compile proceed past the
symlink step and fail honestly at the real problem:

    ERROR: some packages failed to compile

i.e. the third-party `node_modules` are missing. That is a credential
problem (`vsts-npm-auth` needs an interactive device-code logon), not a
script bug — but the bare `return` hid it behind an unrelated failure for
as long as it stayed unfixed.

## Status

Not fixed here: `scripts/dev-compile.sh` belongs to the OfficeAgent repo,
not to `cluster`. Recorded so the next person does not re-derive the
`bash -x` trace, and so the fix can be raised upstream.

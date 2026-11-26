# `git pull | tail -1` reported success on three boxes that did not move

MEASURED 2026-09-24, preparing cj06/cj07/cj10 to run a plan.

## The false green

```bash
ssh root@$ip 'git pull --no-edit -q 2>&1|tail -1; echo "$(hostname) $(git log --oneline -1)"'
```

```
10.12.0.246 -> CPC-bazho-WAW7X 19d265d
10.12.0.245 -> CPC-bazho-Q7NLZ 19d265d
10.12.0.249 -> CPC-bazho-UQ1GT 19d265d
```

No error text on 3/3. The only reason this was caught is that the commit
was **printed beside it** and had not changed — `19d265d`, still 117
commits behind. Run without that column, this reads as a clean sweep.

## What was actually happening

```
error: Your local changes to the following files would be overwritten by merge:
	bin/win-node.ps1
Please commit your changes or stash them before you merge.
Aborting
Updating 19d265d..aee2f6e
```

**`Updating 19d265d..aee2f6e` is the LAST line, and `Aborting` is two lines
above it.** So `tail -1` selects the most reassuring sentence git prints and
discards the failure — the output is ordered worst-case for a naive tail.
`-q` made it worse by trimming the progress lines that would have pushed
`Aborting` into view.

## The dirt was our own work, rsynced ahead of the pull

Before discarding anything, the local `bin/win-node.ps1` was compared:

```
helix committed : 9975e1ec4134c190
cj06 worktree   : 9975e1ec4134c190   <- IDENTICAL to what we were pulling
cj06 committed  : 503f18daad49e3a4
```

The box already had the new file — `service-provision.sh` rsyncs `bin/`,
so the content arrived *before* the commit that carried it. git correctly
refused to overwrite a modified file; the modification was the same bytes.
(The `archive/*.tar.gz` entries are LFS objects that restat as modified.)

**Checking that first is the point.** `git checkout -- .` on a box is
cheap only when you have established the dirt is not somebody's work.

## The fix — grade on the COMMIT MOVE, never on the pull text

`bin/box-pull.sh` records `rev-parse` before and after and compares:

```
CPC-bazho-Q7NLZ 19d265d -> aee2f6e OK
```

A pull that aborts cannot produce that line, because the SHA is the thing
the operation exists to change. This is the same rule as `broadcast`
re-asking the peer's docker daemon rather than trusting `rc=0`: **grade the
effect, not the report.**

## Family

Same shape as the banner sweep earlier the same day, where `LogLevel=ERROR`
deleted the payload and 4/4 read `no banner`. Both are *a check that cannot
fail*: one filtered away the evidence of success, the other filtered away
the evidence of failure. And both were uniform across every box, which is
what made them look credible.

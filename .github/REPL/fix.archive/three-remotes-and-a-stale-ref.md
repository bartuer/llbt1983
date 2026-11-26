# `git push` succeeded, `git fetch` denied it, and I nearly re-pushed over a peer

MEASURED 2026-09-24, pushing the banner work.

## Three remotes, and the branch tracks the one that rejects you

```
ardincubation  https://ardincubation.visualstudio.com/.../cluster
origin         https://dev.azure.com/MSRADKI/Excel/_git/cluster
msradki        (tracking upstream of master)
```

`master` tracks **`msradki/master`**, but the credential in this container
is for **`origin`**. So the two halves of a sync disagree by design:

| command | remote used | result |
|---|---|---|
| `git status` / `git pull` | `msradki` (tracking) | *behind 4* |
| `git push origin HEAD:master` | `origin` | **succeeds** |
| `git push msradki` | `msradki` | `access rights` denied |

`git status -sb` therefore reports a branch position **for a remote you
cannot push to**, which reads as "you are behind, pull before pushing"
when in fact the push target is fully up to date.

:trap: `git rev-list --count origin/master...HEAD` said `behind=0
ahead=117` in the same breath as `git status` saying `[ahead 3, behind 4]`.
Both were correct — *about different remotes*. A branch-position number is
meaningless without naming which remote it is against.

## Then the stale ref made a successful push look like a lost one

After a **successful** `git push origin` (`142f7da..6ebf27e`), a later
`git fetch origin` left `refs/remotes/origin/master` at an OLDER commit
(`58993ae`). Checking the tree at that ref showed my files missing:

```
$ git cat-file -e origin/master:bin/fleet-status-banner.sh
  MISSING
```

**I concluded another agent had force-pushed over my work.** That was
wrong, and it was one command away from being acted on destructively.

`git ls-remote` — which asks the SERVER rather than the local cache —
settled it:

```
6ebf27edae7a...  refs/heads/master     <- the real remote
my HEAD:         6ebf27edae7a...       <- identical
cached origin/master: 58993aed51a6...  <- STALE LOCAL REF
```

Fix: `git fetch origin master:refs/remotes/origin/master --force`.

## The rule

**`origin/master` is a CACHE, not the remote.** When a push and a fetch
disagree, ask the server (`git ls-remote`) before concluding anything about
what a peer did. Every "someone overwrote my work" diagnosis here was
false, and the evidence for it was a local file that had simply not been
updated.

Same family as the rest of today: `git pull | tail -1` printing a
reassuring line from an aborted merge, and a cached ssh mux master serving
a banner-less connection. **In all three, a local artifact stood in for a
remote fact and was believed.**

## Also: an untracked file can block a merge without conflicting

```
error: The following untracked working tree files would be overwritten:
	bin/whoami-from-the-wire.sh
```

It was byte-identical (`527711b2e29b1e6d`) to the incoming version — a
peer's work that arrived by rsync *before* the commit carrying it, exactly
like `bin/win-node.ps1` on cj06 earlier the same day. Verified identical
first, then removed so git could restore it; the restored file hashed the
same. **Deleting an untracked file to unblock a merge is only safe once
you have proven it is not somebody's uncommitted work.**

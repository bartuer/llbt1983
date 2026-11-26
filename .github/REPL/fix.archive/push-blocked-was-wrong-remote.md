# "The push is blocked on a credential" — it was the wrong remote

I reported the push as blocked repeatedly across this session, and blamed
the credential SPOF (only helix carries a populated GCM vault). That
diagnosis was wrong, and it was wrong in a way worth recording: the error
message named a host we do not push to, and I never read it.

## The symptom

    $ git push
    fatal: could not read Username for
      'https://ardincubation.visualstudio.com': terminal prompts disabled

Same failure from `git pull --rebase`, all session. I treated it as
"credentials are unavailable here" and let commits accumulate locally.

## The cause

This checkout has **two** remotes:

    origin    https://ardincubation.visualstudio.com/.../Succinct/_git/cluster
    msradki   https://dev.azure.com/MSRADKI/Excel/_git/cluster

`master` tracked `origin`, so bare `git push` / `git pull` went to
`ardincubation` -- a remote we have no credential for and do not use.
The working remote was `msradki` the whole time.

    $ git push msradki HEAD
    Uploading LFS objects: 100% (1/1), 6.5 MB | 0 B/s, done.
    To https://dev.azure.com/MSRADKI/Excel/_git/cluster
       d7cc445..9fb52fa  HEAD -> master

Four commits and a 6.5 MB LFS object, first try. No credential problem
existed.

## Fixed

    git branch --set-upstream-to=msradki/master master

`git pull --rebase` and `git push` now both work bare.

## The lesson

**Read the hostname in the error.** It named `ardincubation`; every
remote I actually cared about was `dev.azure.com/MSRADKI`. The mismatch
was printed on every failure for hours, and I read the message as a
category ("auth failed") instead of as data ("auth failed *to this
specific host*").

Worse, I had a *plausible* story ready -- the credential SPOF is real and
documented -- so the wrong diagnosis felt confirmed rather than tested. A
believable explanation is exactly what stops you from checking a cheap
fact. `git remote -v` would have cost one second at any point.

**Corollary:** a multi-remote checkout is a trap for every session that
touches it. If `push` fails, run `git remote -v` and
`git config branch.<b>.remote` BEFORE concluding anything about
credentials.

---

## IT RECURRED 2026-09-23 — and the upstream fix above had NOT held

Same checkout (c00), same trap, and the `--set-upstream-to` at the top of
this file was **not in effect**: `master@{upstream}` was `origin/master`
again. So the remedy this note prescribes is one a later clone, reset or
re-add silently undoes, and the trap comes back with no warning.

**The new part is how it disguised itself.** `origin` did not fail fast
— `git push origin master` **hung to `rc=124`**, twice, printing nothing.
That is the exact signature `ado-push-use-the-token-server.md` documents
for GCM stalling, so the evidence pointed at the credential story, which
is real and documented — the same "plausible story" trap named above,
wearing a different symptom. Two ways it stayed hidden:

* `git push ... | tail -8` printed **nothing at all** and the pipeline
  still reported success, because `$?` was `tail`'s. A hang read as a
  clean push. **Capture rc from the git process itself**, and treat empty
  output from a push as a failure to investigate, never as quiet success.
* `git status -sb` said `ahead 86` immediately after that "successful"
  push — the cheap fact that exposed it. **Verify a push with
  `ls-remote`, not with the push's own exit status.**

Once the token server answered, `origin` finally spoke and said what it
had meant all along:

```
remote: TF401019: The Git repository with name or identifier cluster does
not exist or you do not have permissions ...
fatal: repository 'https://dev.azure.com/ardincubation/Succinct/_git/cluster/' not found
```

`msradki` answered `rc=0` on the first try, and its tip was **exactly the
commit the local work was built on** — proof of which remote this
checkout actually tracks, available in one second at any point.

:hard-rule: **ASK `ls-remote` ON EVERY REMOTE BEFORE BLAMING AUTH.** It
is one bounded command per remote and it distinguishes all three failures
that look identical from a bare `push`: a hang (no answer), a
wrong-remote 401/404 (answers, refuses), and a real credential gap
(answers, asks for a username). A token minted for the *wrong org* also
returns TF401019 — so "the token worked" and "the token is for this org"
are different facts too.

:trap: **DO NOT `git remote remove origin`.** It is a real remote for a
different org, and deleting it turns a recoverable misconfiguration into
lost provenance. Re-point the BRANCH, which is what actually chooses.

# ADO auth is ORG-scoped — and the probe for it lies twice

> **SUPERSEDED 2026-09-21 — THE VERDICT BELOW IS WRONG.**
> `office` is NOT gated.  The box mints an `office` token in ~2 s via
> `bin/fleet-token.sh ado` (:11435, WAM), and the plan-48 push went
> through on the same box minutes later.  What failed was GCM, one
> minter among several — `GCM_INTERACTIVE=Never` plus absent `cmd.exe`
> interop on this distro.  "GCM failed" does not mean "the org is
> gated".
> **Read `ado-push-use-the-token-server.md` instead.**  The measurements
> here are sound and the `len=0` trap is real; only the conclusion is
> retracted.

MEASURED 2026-09-21 on `CPC-bazho-ZLP0K` (c05 distro) while trying to push
plan-48 commits to `OfficeAgent`. The cluster push succeeded in the same
session, which is what made the contradiction visible.

## The symptom

Two repos, the **same** credential helper, opposite outcomes:

```
cluster     https://dev.azure.com/ardincubation/Succinct/_git/cluster   push OK
OfficeAgent https://dev.azure.com/office/ISS/_git/OfficeAgent           fatal:
                                            unable to get password from user
```

`git config --get-all credential.helper` is byte-identical in both:
`!"/mnt/c/Program Files/Git/mingw64/bin/git-credential-manager.exe"`.

## The cause — the ADO **organisation** is the boundary

The vault holds a credential for the `ardincubation` org and **none** for
`office`. Run from inside each repo, with `useHttpPath=true`:

```
path=ardincubation/Succinct/_git/cluster   -> username=bazhou@microsoft.com + password   rc=0
path=office/ISS/_git/OfficeAgent           -> HANGS, killed at 80 s          rc=124
```

Same host (`dev.azure.com`), same helper, same box. Only the org differs.
`office.visualstudio.com` behaves identically to `dev.azure.com/office`.

**This is R-IDENTITY, not a bug.** A human holds the `office` credential;
no script mints it. Distributing one is `bin/ado-auth.sh`'s job, and it
needs `ADO_PAT` supplied by a person.

## :trap: THE `len=0` PROBE IS AMBIGUOUS AND IT FOOLED ME FIRST

`ado-auth.sh`'s local-mint idiom — `cd /mnt/c` + a hand-built
`credential fill` + `2>/dev/null` — returned **length 0 for the
`ardincubation` path too**, on a box whose push to that very repo
succeeded minutes later.

```
cd /mnt/c && printf '...path=MSRADKI/Excel/_git/cluster\n\n' | git ... credential fill
  -> len=0        <- but cluster push WORKS from this box
```

So `len=0` means *"this probe did not retrieve a token"*, never *"this box
has no credential"*. The `2>/dev/null` hides the reason and the detached
`git -c` context does not carry the repo's own config.

**The honest probe runs from INSIDE the repo and keeps stderr:**

```bash
cd /workspace/<repo>
printf 'protocol=https\nhost=dev.azure.com\npath=<org>/<proj>/_git/<repo>\n\n' \
  | GIT_TERMINAL_PROMPT=0 timeout 80 git -c credential.useHttpPath=true credential fill
```

Read the **exit code**, and note the three outcomes are distinct:

| rc | meaning |
|----|---------|
| 0 + `password=` | a credential exists for this ORG |
| 124 (timeout) | no credential; GCM is blocking on interactive auth |
| non-zero, fast | helper misconfigured |

`GIT_TERMINAL_PROMPT=0` does **not** stop GCM from blocking — it is a GUI
helper and ignores the terminal-prompt setting. `timeout` is the only
thing that bounds it, so rc=124 is a *result*, not a flake.

## :trap: A KNOWN-GOOD CONTROL IS MANDATORY HERE

The first four probes all returned `len=0` — on c05, and on c01 and c03
over ssh (the two boxes `ado-auth.sh`'s own comment records as minting
successfully on 2026-09-15). Four zeros reads as "the fleet lost its
credential". It had not: the `ardincubation` control proves the vault is
alive, and the zeros were the probe.

Without a control, the next session concludes "GCM is broken fleet-wide"
and rebuilds working auth.

## What to do when you hit it

- **Do not** retry the push; the wall is deterministic.
- **Do not** repoint `credential.helper` — it is the human's Windows Git
  helper, serving their interactive work.
- Ask the human for an `office`-org credential, or have them run the push.
- The commits are safe locally; nothing is lost by stopping here.

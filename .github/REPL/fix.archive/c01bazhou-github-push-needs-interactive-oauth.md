# c01bazhou can push to ADO, cannot yet push to GitHub — a fresh, unrelated credential gate

Measured 2026-09-15 on `c01bazhou` (the EntraID/human-owned WSL pilot,
see `gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md`). This is NOT the DPAPI
class that doc fixes — GCM's own diagnostics say the GitHub path is
healthy. The gate is simpler and more mundane: no GitHub credential has
ever been cached for this account, and the OAuth flow that would create
one needs a real interactive session this SSH-driven work cannot supply.

## The task

`/workspace/dot-emacs` (cloned during `provision-wsl.sh`'s baseline
provisioning) carries 5 unpushed commits against its GitHub remote
(`https://github.com/bartuer/dot-emacs.git`), the newest of which tracks
a 381 MB Ubuntu 26.04 Emacs build tarball via git-lfs
(`build/emacs-30.1-treesitter-ubuntu-26.04/amd64.emacs30.1_26.04.tar.gz`,
399 MB on disk, a real file, not an LFS pointer stub). `git push origin
master` is what's needed.

## What was fixed first (real, unrelated bugs)

1. **`.gitattributes` and several `.git/objects/*` were root-owned**,
   `640`, unreadable by `bazhou` -- fallout from an earlier `sudo git`/
   `sudo bash` session (this repo's own commit `feb4ec7` is authored as
   `root@CPC-bazho-RP0DF`, confirming a root-context git operation
   happened here). Fixed: `sudo chown -R bazhou:bazhou /workspace/dot-
   emacs`.
2. **No git identity configured** (`git config --global user.name/
   user.email` both empty) -- why the stray commit landed with a
   `whoami@hostname` author instead of a real one. Fixed: set to match
   `nx`'s VM's convention (`Bartuer Zhou <bazhou@microsoft.com>`).

Neither of these was the actual blocker; both were real latent bugs
worth fixing regardless, caught while investigating the push hang.

## The actual gate

`git push origin master` hangs indefinitely (`GIT_TERMINAL_PROMPT=0`,
no output, no error) — a DIFFERENT signature from the DPAPI hang (that
one prints `warning: cannot persist Microsoft authentication token
cache securely!` first; this one prints nothing at all).

Isolated with a direct probe, independent of the push:

```
$ printf 'protocol=https\nhost=github.com\n\n' \
    | GIT_TERMINAL_PROMPT=0 timeout 10 git credential fill
<hangs, rc=124, zero output>
```

Compare against `git-credential-manager.exe diagnose`, run on the SAME
box, SAME account, moments later:

```
[ OK ] Credential storage
[ OK ] Microsoft authentication (AAD/MSA)
[ OK ] GitHub API
Diagnostic summary: 7 passed, 0 skipped, 0 failed.
```

**All green.** This is the opposite shape from the DPAPI class: there,
`diagnose` FAILED and explained exactly why. Here `diagnose` PASSES
because it is checking that the GitHub API is *reachable* and that the
credential *storage* mechanism works -- it does not (and cannot) check
whether an actual GitHub credential has ever been minted for this
account, because there isn't one to check. `git credential fill` still
has nothing cached, so it falls through to the interactive OAuth flow,
which needs to show a browser/device-code prompt -- and there is none
to show over a non-interactive SSH pipe, so it blocks forever instead
of erroring.

## What was tried and did not help

```
git-credential-manager.exe github login            <- no output, hangs
git-credential-manager.exe github login --device    <- SAME, no output
git-credential-manager.exe github login --no-ui     <- not tried: --no-ui
                                                        still needs SOME
                                                        way to present a
                                                        device code, and
                                                        neither --device
                                                        nor the base
                                                        command printed
                                                        one over ssh
```
Even the EXPLICIT device-code flag produced zero stdout after 20s. This
differs from a typical CLI device-code flow (which usually prints the
URL+code immediately, before waiting) -- suggests GCM's Windows build
tries to open a native window/picker FIRST regardless of flags, and that
step is what hangs with nothing to attach to, before it would ever reach
the point of printing a code.

Also checked and absent:
- `gh` (GitHub CLI): not installed on this box
- an SSH key for git@github.com: none exists (`~/.ssh/*.pub` absent),
  and a raw SSH probe fails at host-key verification, so SSH is not a
  ready-made bypass either
- any GitHub PAT in the orchestrating session's own environment: none

## Routes that would actually work (need a human, per which)

1. **RDP into c01 as bazhou, open a real interactive session, run `git
   push origin master` from `/workspace/dot-emacs` there.** A genuine
   desktop session lets GCM's OAuth prompt render (browser or device
   code), exactly the same shape as the WAM-bridge `NEEDS_HUMAN_LOGON`
   gate documented in `interactive-logon-task-needs-a-logged-on-user.md`
   -- once minted, the credential caches and every subsequent push from
   ANY session (interactive or not) on this box works without repeating
   the prompt.
2. **A GitHub PAT** (repo scope, for `bartuer/dot-emacs` specifically,
   since it's a personal repo) supplied out-of-band and used via
   `https://<pat>@github.com/...` or `git config credential.helper`
   for one push, never stored.
3. `gh auth login` if `gh` were installed and could reach a browser --
   not attempted; installing a new tool to route around a credential
   gate is a bigger footprint than routes 1/2 for a one-time need.

## Status

**Left untouched, safe.** All 5 commits and the 399 MB tarball remain
local on `c01bazhou:/workspace/dot-emacs`, `git status`/`git log` clean,
nothing lost, nothing corrupted. `git push` was NOT left running (killed
after confirming the hang) so it is not silently consuming a connection
or a credential-manager process indefinitely. Re-run `git push origin
master` from `/workspace/dot-emacs` once route 1 or 2 above is taken;
no other state needs to change first.

## Rule

**A healthy `git-credential-manager.exe diagnose` does not mean a
credential fill will succeed for every host.** `diagnose` tests the
MECHANISM (storage, connectivity, protocol), not whether a specific
account has ever completed the interactive step for a specific
provider. Two providers on the same box can be in genuinely different
states -- one cached (works everywhere, including non-interactively),
one never established (needs one real interactive session, once) --
and `diagnose` alone cannot tell you which state a given host is in.
Probe with `git credential fill` for the SPECIFIC host in question, not
`diagnose`, before concluding either "it's broken" or "it's fine."

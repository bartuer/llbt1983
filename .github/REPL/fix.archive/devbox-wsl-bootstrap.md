# Dev Box WSL bootstrap

Run inside the WSL distro on a freshly-installed Dev Box.
Triggers GCM interactive auth, clones the repo at `master`, installs the
fleet credential helper, then provisions the distro.

```bash
cd /mnt/c && GIT_TERMINAL_PROMPT=1 git clone -b master https://dev.azure.com/MSRADKI/Excel/_git/cluster /workspace/cluster 2>/dev/null || git -C /workspace/cluster checkout master && git -C /workspace/cluster pull; git config --global --unset-all credential.helper 2>/dev/null; git config --global credential.helper /workspace/cluster/bin/git-credential-fleet; sudo bash /workspace/cluster/bin/box-bootstrap.sh
```

## Why the credential helper comes *after* the clone

`git-credential-fleet` **lives inside the repo** (`bin/`), so it cannot be
installed until the clone exists. The first clone is authenticated
interactively by GCM; every git operation after that is served by the fleet
helper, non-interactively.

:trap: the fleet helper answers ONLY for `dev.azure.com` and
`*.visualstudio.com` (`bin/git-credential-fleet:63`). That is deliberate —
answering for every host would hand an Azure DevOps bearer to a third
party. GitHub pushes from this box still need their own credential.

## Why `--unset-all` before setting it

`credential.helper` is a **list, not a scalar**. Setting a new one *appends*,
so a pre-existing GCM entry still runs first — and still hangs on a box that
cannot prompt. Unset first, or the fix appears to do nothing. This repo
carries `bin/gcm-hang-fix.sh` because of exactly that trap.

## Why `-b master`

The remote's default HEAD is `master` today (`git ls-remote --symref` →
`ref: refs/heads/master`), so an unqualified clone works by luck. Ask for
the branch by name. The `|| checkout master` arm covers a re-run where the
working copy was left on another branch — this repo has `from-c02` and
`master-pushed` in circulation, so that is not hypothetical.

## Why `cd /mnt/c`

GCM must be invoked from a **Windows** working directory. From a WSL path it
walks `//wsl.localhost/<distro>/...`, fails to enumerate git config, and
throws `GitException` — indistinguishable from "no credential" unless you
know to look.

## Why `GIT_TERMINAL_PROMPT=1`

It is normally `0` in automation to stop GCM blocking forever on a box that
cannot prompt. Here the prompt is the point: it opens the browser sign-in.

## Re-runnable

`git clone` fails if the target exists, so the `||` arm checks out `master`
and pulls instead of erroring.

## If auth hangs with a DPAPI error

```
CryptographicException: Access is denied
```

GCM persists its MSAL cache with DPAPI, which needs an **interactively
logged-on** Windows account. A distro registered under a service account
cannot decrypt it — measured on c01: the `nx`-owned VM hung, the
`bazhou`-owned VM on the same box succeeded. Install the distro as your own
signed-in user.

Authenticate once, without a git operation:

```bash
"/mnt/c/Program Files/Git/mingw64/bin/git-credential-manager.exe" azure-repos login
```

See `.github/REPL/fix.archive/gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md`.

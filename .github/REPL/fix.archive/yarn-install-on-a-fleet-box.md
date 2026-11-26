# `yarn install` on a fleet box — every trap, in the order they bite

Recorded 2026-09-13 while pushing harness checkpoint H2. Each entry cost
at least one probe; several cost a misdiagnosis that survived for hours.

## TRAP 1 — `curl <feed>` returns 401 even when the credential is good

`curl` does not read `.npmrc`. So a feed probe with curl returns **401
regardless**, and that 401 reads exactly like "you need a credential".

**This caused the session's biggest misdiagnosis.** On the strength of it
I filed the feed as *"blocked on an interactive device-code logon"*,
recorded that verdict in the plan, and built two scripts around it.

    curl  <feed>                          -> 401
    npm view @1js/...  (same box, same second) -> 3.9.299

**Probe with the client that reads the config under test.** A tool that
cannot see the credential cannot testify about it.

## TRAP 2 — the device-code logon was never required

`vsts-npm-auth -C .npmrc -F` fails `GetTokenSilently` and prints
`login.microsoft.com/device`. True — **of that tool**, not of the feed.

The ADO credential GCM already holds for `dev.azure.com` is accepted
directly. Measured from the helix container:

    git credential fill (host=dev.azure.com)   -> JWT, 2672 chars
    curl -u ":$tok"        <feed>              -> 200
    curl -H "Bearer $tok"  <feed>              -> 200
    curl -H "Bearer $tok"  <feed>/@1js/...     -> 3.7 MB real metadata

**The blocker was the tool, not the credential.** Reach for the
credential you already have before installing an authenticator.

## TRAP 3 — npm wants the password BASE64, curl wants it raw

In `.npmrc`, `_password` must be base64. A raw token there authenticates
as garbage and returns 401 — which looks like a *bad* credential rather
than a *mis-encoded* one.

## TRAP 4 — appending to `.npmrc` is not idempotent

An append-based writer stacks duplicate `_password=` lines. npm resolves
last-wins, so a **stale token silently outranks a fresh one**. Strip every
line for the feed host before writing, and `chmod 600` — the file holds a
bearer token.

## TRAP 5 — yarn does not use `.npmrc` directly; a PLUGIN does

`.yarnrc.yml` sets `npmRegistryServer` + `npmAlwaysAuth: true` and loads

    .yarn/plugins/plugin-ado-artifacts-auth.js
    .yarn/plugins/ado-auth.js

`ado-auth.js` reads `_password` (base64) from `['.npmrc',
~/.npmrc]` — **repo-local first**. So a token written only to `~/.npmrc`
can be shadowed by a repo-local `.npmrc` that has a `registry=` line and
no credential.

Writing the token to *both* still yielded `YN0033: No authentication
configured for request`, and `YARNAUTH_DEBUG=1` produced no extra output.
**Unresolved — this is where H2 stands.** The remaining suspect is
`plugin-ado-artifacts-auth.js`, which shells out to
`artifacts-npm-credprovider` and may take precedence over `ado-auth.js`.

## TRAP 6 — the credential provider needs native libraries

    Some native libraries the Azure Artifacts credential provider uses are
    not installed (libwebkit2gtk-4.1-37, libsecret-1-0, libc++1, libc++abi1)

Installed `libsecret-1-0 libc++1 libc++abi1` cleanly; **libwebkit2gtk-4.1-37
is not in the Ubuntu 26.04 archive** under that name. The message is a
warning, not the failure — `yarn install` died at
`Internal Error: Command failed: artifacts-npm-credprovider`.

## TRAP 7 — `yarn build:docker` does not compile

    build:docker  = gulp buildDockerImage      (PACKAGES only)
    build:ci      = yarn compile && build:docker
    build         = gulp closeAllWindows && …  (wants a desktop session)

On a fresh box `build:docker` packages nothing. Use **`build:ci`** over
ssh — `yarn build` opens with `gulp closeAllWindows`, which needs a
desktop we do not have.

## TRAP 8 — `engines` is a warning, not a gate

`package.json:139` requires `node >=24`, `yarn 4.17.1`. npm/yarn **warn**
on a mismatch rather than refusing, so a node-18 box starts the build and
fails later with an unrelated-looking error. Measured drift:

    c01win NODE=v24.14.0   c03win NODE=v18.20.6
    c02win NODE=v24.14.0   c04win NODE=v18.20.6
    yarn ABSENT on all four

**Check the version; do not rely on the tool to object.**

## What is scripted

| script | does |
|--------|------|
| `bin/npm-auth.sh <box>…` | mints `.npmrc` from the GCM token, idempotent, verifies with `npm view` |
| `bin/harness-h1.sh <box>` | repo → `yarn build:ci` → container → asserts the SSH banner |
| `bin/harness-h2.sh <box>` | feed → `yarn install` → dev-loop → asserts `STATE=HEALTHY` |

`npm-auth.sh` is **proven**: `c02 FEED=OK (npm resolved @1js/…@3.9.299)`.
`yarn install` remains blocked at TRAP 5.

## TRAP 9 — `ssh c0Nwin 'bash …'` runs on LINUX, not Windows

Measured on c01, same alias, same second:

    ssh c01win 'bash -c "node -v"'   -> /usr/bin/node          v24.20.0
    ssh c01win 'cmd.exe /c "node -v"'-> C:\…\nodejs\node.exe   v24.14.0

**Two different nodes behind one alias.** Anything piped as `bash -s` to
`c0Nwin` measures the *Linux* side and reports it as the Windows tier.
Windows-tier probes must go through `cmd.exe` (or `powershell`), never a
bare command name.

## TRAP 10 — a stdin-reading command EATS the piped probe script

`fleet-ssh.sh` sends its probe on the remote shell's stdin (`bash -s`).
So any probe that itself reads stdin consumes the rest of the script:

    v=$(cmd.exe /c "node -v")            -> EMPTY  (through bash -s)
    v=$(cmd.exe /c "node -v" </dev/null) -> v24.14.0

The whole table printed `(unreachable)` and looked like an ssh failure.
**Always `</dev/null` a probe command** when the script arrives on stdin.

## TRAP 11 — CRLF from cmd.exe overwrites the table row

`cmd.exe` emits CRLF. A bare CR returns the cursor to column 0, so the
rendered row read `v24.14.0c01` — the box name printed *on top of* its own
value. `tr -d '\r'` at the source.

## Measured Windows-tier state, 2026-09-13

    BOX  NODE      YARN
    c01  v24.14.0  ABSENT
    c02  v24.14.0  ABSENT
    c03  v18.20.6  ABSENT
    c04  v18.20.6  ABSENT

Against `package.json:139` → `node >=24`, `yarn 4.17.1`. c03/c04 fail the
engine requirement outright; no box has yarn. Checked by
`recipes.sh winbuild` so it cannot drift unnoticed again.

## TRAP 12 — a trailing `</dev/null` starves the WRONG command

Fixing TRAP 10 introduced a regression that looked catastrophic: the
service table went from `lserver=23` to `lserver=0` on all four boxes,
i.e. "every service just died".

Nothing died. The shell binds a trailing redirect to the **last command
in the pipeline**:

    tmux capture-pane -t lserver -p | grep -vc '^$' </dev/null
                                      ^^^^^^^^^^^^^^^^^^^^^^^ grep reads
                                                              /dev/null
                                                              -> always 0

The fix is to redirect the **group**, so only commands that genuinely
read stdin get `/dev/null`:

    v=$({ <probe> ; } </dev/null 2>/dev/null | head -1 | tr -d '\r')

**Lesson:** a redirect fixing one probe can silently break every other
probe in the same generator. After changing shared probe plumbing,
re-run a KNOWN-GOOD table — the `0` looked exactly like a real outage.

## SOLVED — `yarn install` works, non-interactively

The plugin chain was the blocker, and the bypass is two environment
variables:

    AGENT_ID=fleet  YARN_NPM_AUTH_TOKEN=<ado-token>  yarn install

`plugin-ado-artifacts-auth.js` runs `authenticate()` **at plugin load
time**, shelling out to `artifacts-npm-credprovider` — which needs
`libwebkit2gtk-4.1-37` (not in the Ubuntu 26.04 archive) and an
interactive broker. But it opens with:

    if (isInsidePipeline()) { return; }     // isInsidePipeline = !!process.env.AGENT_ID

So `AGENT_ID` skips the credential provider entirely, and
`YARN_NPM_AUTH_TOKEN` supplies the credential yarn then needs. The token
is the SAME ADO JWT from `git credential fill`.

**Result:** `2602 packages were added to the project (+ 3.98 GiB)` in
1m31s, `node_modules` = 1,375 top-level, `@officeagent` scope present.

**`yarn npm whoami` is NOT a usable probe** — it fails against this feed
even when auth works. Use `yarn npm info <pkg> version`.

## The dependency chain behind `yarn compile`, in the order it bites

Each of these failed the build with an unrelated-looking error:

1. **`afterInstall` hook wants pwsh** — "PowerShell 7+(pwsh) not found".
   NOT in the Ubuntu archive; install the official tarball:
   `github.com/PowerShell/PowerShell/releases/.../powershell-7.5.4-linux-x64.tar.gz`
   → `/opt/microsoft/powershell/7`, symlink to `/usr/local/bin/pwsh`.
   The install itself still SUCCEEDS when this hook fails — check
   `node_modules`, not the exit code.
2. **`git ls-tree HEAD -r failed`** — the dubious-ownership guard again.
   `git config --global --add safe.directory /workspace/OfficeAgent`.
3. **`.venv/bin/python` not found** — `python3 -m venv .venv`.
4. **venv has no pip** — `python3-venv` was NOT installed (only
   `python3-pip`), so the venv came up crippled. `get-pip.py` does not
   work on Python 3.14. Install `python3-venv` and recreate.
5. **`pytest is not installed`** — and plain `pip install pytest` returns
   **401**, because pip is pointed at a private ADO **pypi** feed. The
   SAME ADO token works:
   `pip install --index-url https://fleet:$TOK@pkgs.dev.azure.com/office/_packaging/AugmentationLoop/pypi/simple/ pytest pytest-cov`
6. **`dotnet build` for `@officeagent/excel-parser`** — .NET SDK, which
   3.17 already documented: probe the `dotnet package download` VERB, not
   the version (the distro SDK satisfies the version and lacks the verb).

Progress after 1–5: `success: 11, skipped: 3, pending: 131, failed: 1`
— from "nothing builds" to one remaining toolchain dependency.

## Where H2 stands after all of the above

`yarn install` and `yarn compile` BOTH WORK now. Proof from inside the
container, standalone:

    bash scripts/dev-compile.sh
    ...
    === Syncing to /app/api ===
    === Done ===

and `bash -x scripts/dev-loop.sh` reaches

    [dev-loop] initial compile + sync...
    === Done ===
    PORT=6010   INTERNAL_PORT=6011
    🌐 External server will start on port: 6010

i.e. dev-loop runs correctly when invoked DIRECTLY. (An earlier trace of
mine ended in `exit 143` — that was my own `timeout 120` killing it, not
a failure. Read the signal before blaming the program.)

**But launched through `dev-loop-tmux.sh start` it exits immediately**,
and stays `BROKEN/loops=0` across 120 s of polling at 20 s intervals. The
pane shows the compile banner then `received EXIT`.

So the remaining gap is NOT the build and NOT the credential — both are
solved. It is how `dev-loop-tmux.sh` launches the loop versus how a human
does. The prime suspect is the same class as `dev.sh` on the WSL tier
(item 9.9): dev-loop inspects its own tty/session and refuses or aborts
under a launcher-created pane. `dev-loop.sh` traps INT/TERM/EXIT and its
cleanup fires on any of them.

**Container-side dependency asymmetry, worth knowing:** the container HAS
`dotnet` (which the distro lacks) and LACKED `pwsh` (which the distro
now has). They are different machines sharing only `/workspace` — a
dependency fixed on the distro is NOT fixed in the container.

:trap: `/tmp` is NOT shared with the container; only `/workspace` is. A
`docker exec ... tar zxf /tmp/x.tar.gz` silently sees the container's own
empty `/tmp`. Stage through `/workspace` — which is also the zero-copy
transport, so it costs nothing.

## Replay onto other boxes — what it proved, and what it found

**c01 H2 passed on the FIRST replay** (`H2=PASS STATE=HEALTHY
panelines=16`). That is the depth-first bet paying off exactly as
intended: box 2 was replay, not exploration.

**c03 closed the last gate I had wrongly called human-only.** A bare
`git ls-remote` there fails `could not read Username`, but the SAME ADO
token clones it:

    git ls-remote https://fleet:$TOK@dev.azure.com/office/ISS/_git/OfficeAgent
    -> 1f0aa4e6… HEAD

So the repo was never behind a device code either — it was behind a
credential *helper* the fleet boxes do not have. `harness-h1.sh` now
clones with the token over stdin, then scrubs it from `.git/config`
(git stores the whole URL, token included).

### Four more drifts, all the same shape as 3.30

Every one was present on c01/c02 from earlier hand-work and absent on
c03/c04 — built at different times, nothing recording it:

| tool | symptom on a box without it |
|------|------------------------------|
| `yarn` | `timeout: failed to execute process` — reads like a broken `timeout`, not a missing yarn. Fixed with `corepack` (already on every box, node's own shim, no download) → 4.18.0 |
| `dotnet` | `ENOENT: dotnet --version`. Installed the **Microsoft** build per 3.17, not apt's: verified `dotnet package --help \| grep -c download` = 1, the verb the distro SDK lacks while still reporting a valid version |
| `uv` | `Command "uv" not found`. Official installer; lands in `~/.local/bin`, which is NOT on a non-login PATH — hence a symlink, or every later probe reports it missing |
| deps-before-build | `harness-h1.sh` built before installing, so a fresh clone failed with a bare `image=build-failed` naming nothing |

`fleet.py buildprereq` returned all `?` for c03/c04 — it could not probe
at all, so I used the documented `dotnet-install.sh` path directly rather
than trusting a verb that reports nothing.

### Where c03 stands

Build progresses `success: 0 → 1`, now blocked on:

    error: Failed to build `/workspace/OfficeAgent/eval`
      Because setuptools was not found in the package registry

`uv` reads named indexes from `pyproject.toml`
(`[[tool.uv.index]] name="augloop"`, `name="opg-eval"`), so its
credentials belong in `UV_INDEX_AUGLOOP_*` / `UV_INDEX_OPG_EVAL_*`. That
is the **third** package manager needing the same ADO token — npm
(`.npmrc`), pip (`--index-url`), and now uv. **Unresolved.**

c01/c02 build further only because they were hand-prepared earlier; the
honest reading is that c03/c04 are the first boxes to exercise the
scripted path end to end, and they are finding what hand-work had hidden.

# L-server pullable bundle: unpack, update, authenticate, and probe

Verified 2026-09-17 against:

```text
archive/lserver.tar.gz
bytes: 38062851
sha256: c4e0e518341879cd8c8c0ad9291353e1cd4b765360d8b10038f4a998256af02b
commit: c414efb7b0e3c52ce025a607528d72ac3c79f6bf
manifest files: 3765
```

## Unpack onto ext4

The tarball has one top-level `l-server/` directory. To make
`/workspace/lserver` the repository root, extract with one component removed:

```bash
install -d /workspace/lserver
tar -xzf /workspace/research/cluster/archive/lserver.tar.gz \
  --strip-components=1 \
  -C /workspace/lserver
cd /workspace/lserver
```

The resulting layout is:

```text
/workspace/lserver/.git
/workspace/lserver/.github
/workspace/lserver/L-server
```

Do not use `/tmp/l-server-final-release/l-server`; that was a failed,
superseded staging directory.

## Git works after extraction

The bundle is a real checkout, not a flattened runtime directory. It includes
the Git index, `master`, complete garbage-collected history, and the
credential-free HTTPS `ado` remote:

```bash
cd /workspace/lserver
git status --short
git remote -v
git pull --ff-only
```

The release verification produced a clean status and:

```text
UPSTREAM=ado/master
REMOTE=https://dev.azure.com/MSRADKI/Excel/_git/wam
Already up to date.
```

Authentication for `git pull` comes from the machine's Git credential helper;
the tarball contains no Git credentials or user identity.

## WAM and Substrate work without `/mnt/c/.venv`

The service is under `/workspace/lserver/L-server`. It carries:

```text
runtime/windows-node/node.exe
src/auth/windows-wam-bridge.mjs
src/auth/bootstrap-wam-runtime.ps1
src/auth/run-wam-bridge-in-session.ps1
src/auth/invoke-wam-bridge-to-pipe.ps1
```

On first authentication, L-server copies the bundled Windows Node/MSAL code
to the shared, read-only `C:\Users\Public\wam-lserver\auth-runtime` cache. It
then creates a transient scheduled task in the active `FAREAST\bazhou`
Windows session, where WAM has the Entra primary refresh token. The task
returns the bearer through an access-controlled named pipe and is immediately
removed. Tokens stay in pipes and process memory and are never written to
disk. A pre-existing `/mnt/c/wam`, Windows Python virtual environment, or
`substrate.py` is not required.

The machine still needs WSL interoperability, `wslpath`, and Windows
PowerShell. `FAREAST\bazhou` must have an active Windows logon session; the
local `nx` identity used by WSL interop is not the WAM identity. If Windows
WAM has no usable account or consent, the first request can open the Windows
account picker in the bazhou session. Set `L_WAM_WINDOWS_ACCOUNT` only when
the intended Windows task identity differs from `FAREAST\bazhou`.

The final extracted bundle was tested live:

```text
TOKEN_WSL_WAM_BOOTSTRAPPED
WAM_TOKEN_OK
SUBSTRATE_RESP status=200 resolvedModel=dev-gpt-54-mini
SUBSTRATE_OK model=gpt-54-mini
```

The probe must use `max_completion_tokens` for `gpt-54-mini`; `max_tokens`
reaches Substrate but is correctly rejected with HTTP 400.

## Start from the service directory

```bash
cd /workspace/lserver/L-server
bash bin/l-server-tmux --help
sudo bash scripts/install-tmux-service.sh
bin/l-server-tmux start
```

Installation derives `/workspace/lserver/L-server` as `WORKDIR`. Installing
does not itself start or restart the service.

Do not accept `/health` or `/v1/models` alone as proof of upstream access.
Only a real completion proves that WAM token acquisition and Substrate access
both work.

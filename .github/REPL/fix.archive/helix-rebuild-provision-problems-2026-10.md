# Provisioning problems on the rebuilt Helix (CPC-bazho-R7FIV), 2026-10-04/05

The rebuilt Helix is at 10.30.0.7:2200 in southeastasia, project OfficeAIPlatform, alias c18. A fresh Dev Box image is **not** fleet-ready. Two defaults broke it, and neither one raises an error.

## 1. Git Credential Manager is not installed by default

The fresh Windows image does not include a working GCM, so ADO HTTPS auth from WSL has no credential helper:
- `git clone`/`pull`/`push` against `dev.azure.com` failed with "unable to get password" or hung on a prompt.
- `git lfs` failed the same way.

Fix: install Git for Windows (it ships GCM) under the human's own Windows login. Then wire it into WSL:

```
git config --global credential.helper '!"/mnt/c/Program Files/Git/mingw64/bin/git-credential-manager.exe"'
git config --global credential.useHttpPath true      # dev.azure.com needs it to pick the org
```

MEASURED 2026-10-05 on helix after the fix:
- `git-credential-manager.exe` is under **mingw64**, not ucrt64. The cj boxes moved to ucrt64 (see the 2026-10-01 trap in `bin/provision-wsl.sh` 3c). That is why the script probes both.
- root's `~/.gitconfig` has the helper and `useHttpPath = true`.
- bazhou has **no** `~/.gitconfig` at all. So the human tier has no helper, and a push run as `cNNu` will prompt.

:trap: `provision-wsl.sh` 3c wires GCM **only if the .exe exists** and otherwise prints `GCM=absent`. It does not stop. On a fresh image, a run can look green while every later ADO operation fails. Read the `GCM=` line; do not assume it.

Related: [gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md](gcm-dpapi-fixed-by-a-bazhou-owned-wsl.md) and [git-credential-manager-hang.md](git-credential-manager-hang.md).

## 2. The `copilot` on the box was a confined snap, a sandbox that cannot reach the filesystem

`snap install copilot-cli` was run on 2026-10-04 at 14:15Z (`snap changes` #2), so `/snap/bin/copilot` was on PATH. The snap is a **third-party repack** (publisher `pfsmorigo*`, not GitHub) and is **strictly confined**:

| fact (measured) | effect |
|---|---|
| plugs: `home`, `network`, `network-bind`, `desktop*` only | no `/workspace`, no `/mnt/c`, no `/etc`, no `/var/log` |
| process cwd = `/var/lib/snapd/void` | the agent starts nowhere and cannot `cd` into a repo |
| `$HOME` = `~/snap/copilot-cli/60` | session state never reaches `~/.copilot/session-state`. The room dispatcher (`inotifywait` on that dir), `ghcp`, `clean` and `cli-restore` all see a session with no `events.jsonl` |
| `/root/snap/copilot-cli` = 353M | a private copy of everything |

The symptom: room session `helix_58_701213` (task 20261005T005148Z-701213) had been running `--autopilot --allow-all` for 3h20m. It sat at the "Do you trust the files in this folder?" prompt in the void dir and did nothing. `--allow-all` does not lift snap confinement, because the sandbox is enforced by AppArmor and seccomp beneath the CLI.

:trap: `copilot --version` printed `GitHub Copilot CLI 1.0.91.` in **both** builds, so the version check passes and looks identical. Use `readlink -f $(command -v copilot)`: `/snap/...` is the bad build and `/usr/lib/node_modules/@github/copilot/...` is the good one.

Fix (2026-10-05 04:13Z):
```
npm install -g @github/copilot@latest          # /usr/bin/copilot -> npm-loader.js (same as cj00)
kill <the stuck snap session pid>              # it had no session state to lose
snap remove --purge copilot-cli; rm -rf ~/snap/copilot-cli /home/bazhou/snap/copilot-cli
```
Verified: `copilot -p "hostname; ls /mnt/c; ls /workspace" --allow-all`, run from `/workspace/cluster`, listed `/workspace` (L-server, OfficeAgent, askbench-eval, augloop-workflows ...).

Guard: `provision-wsl.sh` step 4's `command -v copilot` check passed for the snap and so kept it forever. Step 4 now detects `snap list copilot-cli`, installs the npm package first, and then removes the snap.

## Also seen on this rebuild (fixed earlier)
- corepack yarn hung on the download prompt: fixed by `COREPACK_ENABLE_DOWNLOAD_PROMPT=0` (c57ab62).
- `fleet-ips.json` had the wrong project: fixed to OfficeAIPlatform (3471cb8). The c18 alias is in b8cf197.
- Missing repos and datasets (askbench-eval, CopilotDatasets 199G, microcosmo 6.7G) were rsynced from c09, which is in the same region and project, over the internal network.

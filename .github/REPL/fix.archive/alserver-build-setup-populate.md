# alserver: build AugLoop once, populate the built tree, serve :11040 on 31/31

On 2026-10-01 03:09Z, all **31/31** fleet boxes answered `/health` on
`:11040` with the augloop-workflows (AL) dev stack, called **alserver**.
`alserver.timer` was enabled on the 30 boxes that run systemd. helix is a
container with no systemd, so its tmux session alone keeps alserver running.

We built AL in full on only **two** boxes: helix, and c16 for the Sydney
island. Every other box received the **built** tree (27G) through the
populate recipe. Then each box ran three cheap stages: toolchain, cli and
service, about 3 minutes in total. That is the whole lesson. The build is
expensive and fragile, and a built tree copies cleanly between boxes, so build
once and copy the result.

| Plan | What it did |
|---|---|
| `augloop-workflows/.github/REPL/01.augloop.wsl.build.org.txt` | CKP-1..4: toolchain, build on WSL, service wrapper, Sydney verification |
| `cluster/.github/REPL/56.populate.org.txt` | populate the helix tree to 27 boxes, then a per-box service in each island |
| `cluster/.github/REPL/53.*` (see `dataset-cross-cluster-copy.md`) | the populate route itself |

## 1. Final state

| Island | Boxes | How the tree arrived | Who ran setup | :11040 | timer |
|---|---|---|---|---|---|
| main | helix | built here (source of truth) | by hand | OK | n/a: no systemd |
| main | c09–c13, cj00–cj11 (17) | populate: helix → hub cj00 → mesh | c10 session (room task B.1) | 17/17 OK | 17/17 |
| odsp | c00–c08, c17 (10) | populate: LFS → land c00 → mesh | helix over ssh (B.2, see §6) | 10/10 OK | 10/10 |
| sydney | c14–c16 (3) | c16 shallow clone + build; c14/c15 got an rsync of c16 | plan 01 CKP-4 | 3/3 OK | 3/3 |

Cold start is about 60 s. The worst-case outage after a crash is AL_GRACE
(240 s) plus one 90 s timer tick, about 5.5 min. This was measured with
kill -9 under real systemd on c16.

On the region lead cj00 this is the **6th** server, after cserver, lserver
:11434, tserver (fleet-token :11435), wserver :47390 and the aserver container
`officeagent-dev` (:6010/:6020). `recipes.sh svc` (plan 57) checks all six.

## 2. Compile: what building AL on Linux actually needs

The premise was "AL has only ever built on Windows". The build exited 0 on
helix (`yarn build:server`: lage 57 succeeded, 70 skipped, 0 failed). None of
the failures on the way were WSL incompatibilities. They were environment and
auth traps, listed here in the order they hide each other.

| # | Symptom | Real cause | Fix (now in `al-box-setup.sh`) |
|---|---|---|---|
| 1 | `plugin-engines` refuses to start and tells you to run `augloop setup` | node must be **exactly** 24.14.0 | nvm in `/usr/local/nvm`, `nvm alias default 24.14.0`, and every script runs `nvm use` itself |
| 2 | non-interactive shell gets node v24.2.0, or no node | `/root/.bashrc` hard-codes v24.2.0 on PATH *after* nvm loads | never rely on PATH in services: `. nvm.sh && nvm use 24.14.0` |
| 3 | `YN0041 Invalid authentication` on every fetch while `curl` with the same token returns 200 | under corepack, the ado-auth plugin looks for `.npmrc` next to the corepack yarn.js, never in the repo | write the feed's `username`, `_password` (base64 token) and `email` into **`/root/.npmrc`** (chmod 600) |
| 4 | types-core fails with 57 TS errors, and 7 of 9 `.g.ts` files are deleted | `AGENT_ID` set (`.bashrc:194`) switches gulp-tasks into **pipeline mode**: it deletes codegen and skips dotnet restore | **install WITH `AGENT_ID`, build WITHOUT it.** If a build already ran with it, `git checkout -- server` |
| 5 | `NU1301 401` in dotnet-interop-util | NuGet auth is separate from npm auth | `~/.nuget/NuGet/NuGet.Config` gets a `packageSourceCredentials/AugmentationLoop` entry |
| 6 | service-settings / SageConfigResolver fails | targets net8.0; roll-forward does not cross major versions | install SDK 8.0 and 10.0 side by side, plus the **aspnetcore 8** runtime (CLI token server :12000) |
| 7 | `gyp ERR! not found: make` 30 s into build:server (Sydney) | `@augloop/tracelogger` is a node-gyp addon | toolchain installs `build-essential` |
| 8 | service loops on "excel-ecs-proxy is not installed in workspace" | `augloop run -xl` needs packages that build:server does not build | also run `lage run build --to @augloop-workflows/excel-agent-experimental --to @augloop/excel-ecs-proxy` (396 ok, about 9 min) |
| 9 | creds die halfway through a cold build | ADO token lives about 1 h | `creds` re-mints before **every** stage that fetches |
| 10 | `npm i -g @augloop-tools/cli` killed in the foreground | it resolves for more than 85 s before writing anything | run everything under `nohup`; tool calls have a 120 s acknowledgement budget |

Noise you can ignore:
- After a clean build, 4 files show as modified. These are CRLF-only changes
  (`.gitattributes eol=crlf`).
- The mastermind log shows `CircuitBreakOpenError` and "token signing cert"
  errors (no key-vault access).
- The CLI prints "Mitmproxy is not installed". The service runs with
  `MITMPROXY_ENABLE=false`; mitmproxy only serves BizChat/DevUI redirects.

Debugging tip from the README, confirmed: a root-level failure names the
*last* module that failed. `cd` into the first failing module and run
`yarn build` there to see the real error.

Measured cold timings on c16, a bare box: toolchain about 1 min, yarn install
about 9 min, build:server plus the workflow closure about 11 min. A shallow
clone from ADO (`--depth 1 --single-branch --no-tags`, Bearer token as
`http.extraHeader`) took about 6 min for 9.5G. A full-history clone measured
37G against 13G, so it was abandoned.

## 3. Setup: `cluster/bin/al-box-setup.sh`

```
al-box-setup.sh [stage ...]   # default: toolchain creds install build cli service
```

Every stage is idempotent. **Run it with nohup** and poll `/tmp/al-setup.log`.

| Stage | Does | Needed on a box that received a *built* tree? |
|---|---|---|
| toolchain | build-essential (only if make/g++ are missing), nvm + node 24.14.0, corepack, dotnet SDK 8+10 + aspnetcore 8 | **yes**: node/dotnet live outside the repo (`/usr/local/nvm`, `/usr/share/dotnet`) |
| creds | mints an ADO token (fleet-token :11435 first, then `ado-token.mjs`); writes `/root/.npmrc` and NuGet.Config | runs inside cli |
| install | `AGENT_ID=local-pat-bypass yarn install` | **no** |
| build | `unset AGENT_ID; yarn build:server` + the lage closure | **no** |
| cli | `npm i -g @augloop-tools/cli` from the AugmentationLoop feed | **yes**: it lives in nvm's global prefix |
| service | installs `alserver.service`/`.timer`, `enable --now`; if there is no systemd, runs `alserver ensure` | **yes** |

The per-box recipe after populate (plan 56 CKP-B):

```bash
ssh <box>wsl 'cd /workspace/augloop-workflows &&
  git remote set-url origin https://dev.azure.com/office/ISS/_git/augloop-workflows;
  nohup /workspace/cluster/bin/al-box-setup.sh toolchain cli service \
    > /tmp/al-setup.log 2>&1 < /dev/null &'
```

The `set-url` is needed because helix's origin is a `file:///mnt/c/...` path,
and populate copies `.git` verbatim. Measured on odsp: about 3 min per box
(03:01:29 → 03:04:2x), 10 boxes in parallel. The `npm warn tar
TAR_ENTRY_ERROR` lines during `cli` are harmless.

The supervisor (`bin/alserver`, private tmux socket
`/var/lib/alserver/tmux.sock`):

- `ensure` is what the 90 s timer runs. It restarts **only** when `/health` on
  the **exact** port 11040 fails **and** the session is older than AL_GRACE
  (240 s). It deliberately does **not** copy wwwrootsdx's
  `ExecStartPre=stop`, because an unconditional restart on every tick would
  keep AL dark for 60 s of each 90 s.
- The probe must hit the **exact** port. 11040–11051 is a range
  (`FabricPortRange`), so `ss | grep 1104` gives a false green.
- `KillMode=process` makes the tmux server outlive the oneshot unit.
- The pane command `unset AGENT_ID`, for the same reason as compile trap #4.
- The CLI does **not** respawn a killed workflow child; only `ensure` brings
  it back.

## 4. Populate: moving 27G to 27 boxes without cluster/archive

AL is **not our service**, so its bundle does not belong in `cluster/archive`
(that is for our own bundles). It goes through the plan 53 route, the
datasets repo plus the mesh:

```bash
cd /workspace/cluster
nohup bin/dataset-populate.sh helix augloop-workflows "<27 boxes>" > /tmp/56.populate.log 2>&1 &
```

### Size

| | |
|---|---|
| helix tree | **27G, 924,397 files** (node_modules 8.9G, .git 3.8G full history, plus dist/obj) |
| bundle | `tar \| gzip -1 \| split -b 120M` → **101 parts, 12 GiB** (git-lfs reports 13 GB in decimal units) |
| ratio | about 2.3× (node_modules and .git compress poorly; `-1` was chosen for speed) |
| where | ADO `MSRADKI/Excel/_git/datasets`, folder `augloop-workflows/`, LFS (cap 128 MiB per object) |
| secrets in tree | none (`.env` is 0 bytes; repo `.npmrc` has no token; creds live in `/root`) |

### Compared with the first populate (plan 53, microcosmo)

| | microcosmo (plan 53) | augloop-workflows (plan 56) | ratio |
|---|---|---|---|
| source | 6.7G, 58,555 files | 27G, 924,397 files | 4× size, 16× files |
| bundle | 1.3G, 11 parts | 12 GiB, 101 parts | about 9× |
| gzip -1 ratio | 5.2× | 2.3× | AL is mostly already-dense JS/binaries |
| LFS push | 103 MB/s | 134 MB/s | more parts mean more parallelism |
| wall time, 31 vs 27 boxes | about 40 min | about 50 min | |

Wall time grew far less than size because the per-file legs dominate:
extract (646 s on c00) and mesh rsync of 924k small files. The LFS push
itself took under 2 min. The datasets repo now holds about 13.5G of LFS in
total. Check the ADO repo-size quota before adding another bundle of this
size.

### Route and measured timings

| Leg | Transport | Time |
|---|---|---|
| helix → cj00 (main hub) | rsync | 959 s |
| pack on helix | tar\|gzip -1\|split | 993 s |
| push 101 parts | LFS, 8 concurrent | 107 s at 134 MB/s |
| odsp landing c00 | LFS fetch + extract | 299 s + 646 s |
| c00 → 9 odsp peers | mesh rsync | about 290 s each (c07 747 s) |
| cj00 → 16 main peers | mesh rsync | about 320 s each (cj11 1118 s) |

Kickoff to the last box took about 50 min of wall time. Sydney was excluded
on purpose: populate is **additive** (no `--delete`), and overlaying helix's
tree on c16's master build would mix two trees.

### Verification

The check is a manifest table: file count plus sha256 of the sorted
`path size` list, one row per box.

```bash
M="bash -c $(printf %q "$(cat bin/dataset-manifest.sh)") _ augloop-workflows"
.github/skills/fleet_ssh/fleet-ssh.sh -b "<boxes>,helix" al="$M"
```

Result: odsp boxes probed before setup matched helix exactly
(`924397 83fbaf183bf1`). Boxes where alserver had already started showed
`924413`. The **+16 files are runtime output** of `augloop run` (`logs/`,
`crash-logs/`, `*/dist/src/*.json` settings), confirmed with
`find -newermt` on c07. **Run the manifest probe before setup**, or expect
this drift. Populate's own serial re-probe hashes 924k files per box, about
1–2 min per box, so it is slow on 18 boxes; it was stopped.

## 5. Traps hit during the fleet rollout

| Trap | Symptom | Fix |
|---|---|---|
| helix has no systemd | first populate died with "no ado token": fleet-token.service never runs, and `/usr/bin/node` does not exist | `nohup /usr/local/nvm/versions/node/v24.14.0/bin/node /opt/fleet-token/bin/fleet-token-server.mjs &` (does not survive a restart) |
| cj00 had no Windows node.exe | `creds` failed with "ado-token mint" (cj01..cj11 have `ADO_TOKEN_WINDOWS_NODE`, cj00 does not) | `st_creds` tries `fleet-token.sh ado` (:11435) first (ab46aa1, 0823a66) |
| setup raced the copy | cj11 dark: "excel-agent-experimental has no package.json" (904,317 of 924,397 files present) | wait for the populate rsync to exit, then `alserver stop; alserver start` |
| populate reuses parts | a re-run ships the *old* tree | `git rm -r augloop-workflows/` in the datasets repo first |
| untracked scp leftovers | `box-pull.sh` refused on c14–c16 | delete the hand-copied `bin/alserver*` before `git pull` |
| a fan-out falsely shows boxes as unreachable | c07/c15 unreachable on the first pass | `FLEET_SSH_CONNECT_TIMEOUT=25 FLEET_SSH_CMD_TIMEOUT=28`, retry the box alone |
| cluster push | `origin`'s fetch refspec maps to `refs/remotes/msradki/*` | `git push origin HEAD:master`; when rejected: `git fetch origin && git merge msradki/master`, then push |

## 6. Room lesson (channel `al_build`)

There was one task per island, with `--needs '{"island":...}'`, under a root
task.
- **B.1 (main)** was claimed by a c10 session and finished 17/17 with fixes
  committed. This worked as designed.
- **B.2 (odsp)** was never claimed. c02 passed with `island main!=odsp`,
  although `my_island()` on c02 returns `odsp` when checked by hand. The c00
  dispatcher logged `[al_build] supervise: stop (channel deleted)`, so nothing
  ever woke an odsp session again. The driver (helix) ran B.2 itself over ssh
  in about 3 minutes.

Rule: a room task gated on an island needs a **live, dispatched** session on
that island. Check with `community_rooms`: `dispatched` must not be empty.
Otherwise the driver should just run the loop itself. Both oddities (the c02
island evaluation and the "channel deleted" supervise stop) are still open.

## 7. Playbook for the next box, or the next AL refresh

1. **New box, tree already present:** run `al-box-setup.sh toolchain cli
   service` with nohup, then check `alserver status | tail -1` → `port=11040 OK`.
2. **New box, no tree:** rsync from a peer on the same island
   (`rsync -a <peer>wsl:/workspace/augloop-workflows/ ...`), then step 1.
3. **New AL version:** build on helix (`al-box-setup.sh creds install build`),
   `git rm -r augloop-workflows/` in the datasets repo, re-run populate, then
   `alserver stop; alserver start` on every box. The timer would also recover
   them after the grace period.
4. **Fleet check:**
   `fleet-ssh.sh -b all -j 32 st='echo "$(/workspace/cluster/bin/alserver status|tail -1) timer=$(systemctl is-enabled alserver.timer)"'`

## 8. Smoke: one line proves 11040 -> 6010 -> 11434 (plan 02, 2026-10-01)

`/workspace/cluster/bin/al-smoke` prints `AL_SMOKE PASS host= answer=` or
`AL_SMOKE FAIL hop= hint=` (log kept at `/tmp/al-smoke.PID.log`).  ~20 s.

| hop | from -> to | what must be true | fail hint |
|-----|------------|-------------------|-----------|
| 1 | REPL -> :11040 | alserver up, `E2E_SERVICE_ENDPOINT=http://localhost:11040` | `al:11040` |
| 2 | test user -> TokenServer :12000 | az-shim on PATH, one TokenServer only | session init / server auth timeout |
| 3 | TokenServer -> KV cert | `az account get-access-token` via bin/az-shim -> ado-token.mjs (WAM) | managed_identity_request_failed |
| 4 | workflow -> :6010 | container `officeagent-dev` healthy | `ctr:6010` |
| 5 | api-server env | HarnessV2 flight + `*_BASE_URL=host.docker.internal:11434` (bin/ctr-llm.env) | `ctr-env` |
| 6 | ghcp CLI -> :11434 | L-server serves `dev-gpt56-sol` | `400 Unknown model` |
| 7 | reply -> REPL | `status=complete` + `Agent:` line | `workflow` |

Delta route: only files newer than the plan-56 populate (49,473 files,
1.3 GB incl. /opt/openssl-3.5.5) staged by hardlink at /workspace/al-delta,
`bin/dataset-populate.sh helix al-delta` -> 31/31 in 140 s, then
`bash /workspace/al-delta/apply.sh` per box.

Per box: `git pull; apply.sh; alserver stop; alserver start;
bash bin/ctr-llm-env.sh; bin/al-smoke`.

Result: 22/23 container boxes PASS answer="4".  Traps:
- alserver MUST restart after the cluster pull (old launcher -> no shim).
- `pkill -f '/app/api...'` inside `sh -c` kills itself: use `[/]app`.
- A fleet heal recreated ~12 containers mid-rollout and dropped the env
  (c02: ghcp `400 Unknown model dev-gpt56-sol`).  Fixed for good:
  container-up.sh `--env-file bin/ctr-llm.env` (ffd5c43).
- Stale TokenServer holding :12000 + git "dubious ownership" (c01):
  `git config --global --add safe.directory '*'`, `fuser -k 12000/tcp`.
- Windows node.exe in `C:\tools` (cj00): az-shim falls back to
  `L_WINDOWS_NODE` (bd67c09).
- `alserver stop` does NOT always reap the TokenServer: an orphan from an
  earlier start keeps :12000 and the new one SIGABRTs on Kestrel bind
  (c01, then `hop=workflow` with `disconnectError.match` TypeError).  Reap
  it between stop and start: `pkill -f '[T]okenServer.dll'`.  Without the
  `[T]`, pkill matches your own `ssh box '...'` shell and drops the session.
- AL wedged on a stale session (cj00): an old sessionKey loops
  `WorkflowGetToken ... Missing IncomingPFT`, and every new smoke fails
  `Server authentication did not complete in 30000 ms` for the test user.
  Restarting the container api-server does not help.  A clean
  `stop; pkill '[T]okenServer.dll'; start` does (it took ~3 min to reach
  :11040 204), and then `AL_SMOKE PASS`.
- CKP-3 result 2026-10-01: 23/23 boxes `AL_SMOKE PASS answer="4"`
  (c00-c13, c17, cj00, cj01, cj06-cj11).  22 were driven over ssh from c15,
  and c09 ran its own.
- Reading the log (plan 02 CKP-5): `alserver log [N|-f]` tails
  `/var/lib/alserver/alserver.log`; `alserver attach` opens the pane on the
  private socket `/var/lib/alserver/tmux.sock` (plain `tmux ls` misses it).
  No log port: use `ssh <box> alserver log -f`.  `augloop run`'s own web UI
  is :8989 Explorer and :8888 Playground.  `start` rotates the log to `.1`
  past `AL_LOG_MAX` (50 MB).

## Related

- `augloop_wsl_build.md`: the original intent.
- `al-launcher-prereq-chain.md`: the earlier launcher and mitmproxy chain.
- `yarn-install-on-a-fleet-box.md`: yarn/feed auth on fleet boxes.
- `dataset-cross-cluster-copy.md`: the populate route (plan 53).
- `ado-credential-bridge.md`, `ado-credential-is-org-scoped.md`: token minting.

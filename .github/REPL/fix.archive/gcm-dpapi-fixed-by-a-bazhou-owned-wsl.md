# GCM/DPAPI works from WSL — IF the WSL VM is owned by an interactive account

Measured 2026-09-14 on `c01`. **This doc SUPERSEDES its own earlier
version** (same file, first written this session), which concluded "there
is no account under which this works from inside WSL." That conclusion
was wrong, and the way it was wrong is the reusable lesson here.

Complements the (unpushed, on `c01wsl:/workspace/bin2md`) diagnosis in
`gcm-dpapi-denied-in-wsl.md` — that doc's DPAPI root cause is correct;
what was missing (there and in this doc's first draft) is that the
failure is scoped to *which Windows account owns the WSL VM registration*,
not to "any process reached via WSL interop, ever."

## Corrected finding

`git-credential-manager.exe diagnose`, run over WSL interop, reports:

```
[FAIL] Microsoft authentication (AAD/MSA)
  MsalCachePersistenceException: Persistence check failed
    ---> CryptographicException: Access is denied.
       at DpApiEncryptedFileAccessor.Write(...)
```

**This failure is scoped to the WSL VM's owning Windows account**, not to
WSL-as-a-mechanism. Two VMs on the SAME physical box (`c01`), same GCM
binary, same DPAPI subsystem:

| WSL VM | owning Windows account | `git credential fill` |
|---|---|---|
| `C:\WSL\Ubuntu` (fleet-anchored, kept alive by `wsl-fleet-anchor`, `Run As User: nx`) | `nx` — S4U service account, **never interactively logged on** | hangs, DPAPI `Access is denied` |
| `C:\Users\bazhou\AppData\Local\wsl\{c05f5154-...}` (installed manually by the operator under their own profile, 2026-09-06) | `bazhou` — the account's own **interactive login**, session `Active` | **succeeds**: `username=bazhou@microsoft.com`, real token returned, `EXIT=0` |

WSL registration is per-user (`HKCU`-scoped): each Windows account's
`wsl --list` shows only its own distros. The two "Ubuntu"s share a name
and a box and are otherwise completely disjoint — no shared kernel state,
no shared credential state. Neither can see the other. This means:

**Running as the Linux user `bazhou` INSIDE the `nx`-owned VM does NOT
get you `bazhou`'s Windows credential context.** `ssh c01u` (per the
fleet's own SSH config, `User bazhou`, same `ProxyCommand -> C01win`
tunnel as `c01wsl`) lands in the Linux account `bazhou` but inside the
`nx`-owned VM — DPAPI still resolves against `nx`, and it still hangs.
This was measured directly and is the mistake this doc's first draft
made: it treated "bazhou as the Linux user" and "bazhou as the WSL VM's
Windows owner" as the same test. They are not. The variable that matters
is which Windows account's WSL registration the VM belongs to, never
which Linux `whoami` a given ssh alias happens to log in as.

## What actually works, verified

Configuring GCM identically to the fleet-anchored VM, but INSIDE the
`bazhou`-owned VM instead:

```bash
git config --global credential.helper \
  '!"/mnt/c/Program Files/Git/mingw64/bin/git-credential-manager.exe"'
git config --global credential.useHttpPath true
printf 'protocol=https\nhost=dev.azure.com\npath=ardincubation/Succinct/_git/bin2md\n\n' \
  | GIT_TERMINAL_PROMPT=0 git credential fill
```

Run via a `-LogonType Interactive` scheduled task under `FAREAST\bazhou`
(the same session-attach mechanism the fleet's WAM bridge already uses,
confirmed attaching correctly by a trivial control task that DID write
its output). Result:

```
bazhou
CPC-bazho-RP0DF
protocol=https
host=dev.azure.com
path=ardincubation/Succinct/_git/bin2md
username=bazhou@microsoft.com
password=<redacted, present>
EXIT=0
```

A real, non-empty credential. This VM is now structurally identical to
`helix` (whose own WSL is likewise owned by `fareast\bazhou`'s interactive
login, not a service account) — same mechanism, same result.

## Ruling, 2026-09-14: fix c01 first, then roll out fleet-wide

:USER_RULING, verbatim: "yes, 1,2,3 we need fix c01 first, and I can
manully install wsl on all box." So the plan is:

1. Provision the `bazhou`-owned WSL on `c01` to the fleet baseline
   (node, docker, GHCP CLI, package manifest, repo layout —
   everything `provision-wsl.sh`'s Linux half does today for the
   `nx`-owned VM).
2. Wire it into the fleet's own addressing (an SSH alias distinct from
   today's `nx`-owned `c01wsl`/`c01`/`c01e`, plus a keep-alive mechanism
   that does not depend on `-LogonType ServiceAccount`, since this VM's
   whole point is being owned by an interactive account).
3. Land the service stage (L-server, wwwrootsdx-mcp) there and confirm
   it operates with NO helix bridge required for git.
4. The operator installs the same by hand on the remaining boxes
   (c02-c04+); this doc + the provisioning delta from step 1 is the
   reference for what "installed correctly" means once c01 is proven.

This is NOT decided unilaterally in this doc — c01 is the pilot, the
remaining fleet-wide rollout is the operator's own hands per the ruling
above, and any SSH-alias/anchor-mechanism change lands as its own
reviewed commit once c01 is proven end-to-end, not assumed here.

## c01 PILOT PROVEN END-TO-END, 2026-09-14

This is ALSO precisely the fleet's own bootstrap-stage finish line
(`01.devbox.fleet.org.txt` line 91): *"EntraID (`bazhou`) ssh into the
WSL distro answers."* The `nx`-anchored VM was a workaround for that
line, not a fulfillment of it -- a `bazhou`-owned WSL IS the fulfillment.

Steps 1-3 above, done and measured on `c01`:

1. **Provisioned** — `bin/provision-wsl.sh` run inside the `bazhou`-owned
   VM (self-detected via `WSL_OWNER`, see the standing-fix section
   below): node v24.21.0, git 2.53.0, GHCP CLI, `/etc/sudoers.d/bazhou`
   with `NOPASSWD:ALL` (durable, confirmed via `sudo -n whoami` -> `root`
   with zero prompt), dot-emacs cloned.
2. **Wired into addressing** — `openssh-server` installed, bound to
   **port 2201** (2200 stays `nx`'s; both VMs share the host's mirrored
   IP, so they collide on the SAME port number -- 2201 was picked as the
   next free, adjacent, low-surprise port). SSH alias added:
   ```
   Host c01bazhou C01bazhou
        Hostname 127.0.0.1
        Port 2201
        User bazhou
        IdentityFile ~/.ssh/nx.rsa
        ProxyCommand ssh -q -W 127.0.0.1:2201 C01win
   ```
   Reachable directly, no scheduled-task workaround needed for ordinary
   commands once the fleet key was added to `~/.ssh/authorized_keys`.
3. **ADO git proven, read AND write, with NO bridge**:
   ```
   $ git clone https://dev.azure.com/ardincubation/Succinct/_git/bin2md
   clone_rc=0   (10.6 s, no hang, no prompt)
   $ git push origin HEAD:refs/heads/c01bazhou-push-test
   push_rc=0    ([new branch] c01bazhou-push-test)
   $ git push origin --delete c01bazhou-push-test
   delete_rc=0  (cleanup)
   ```
   This is the credential path itself doing real work -- not a proxy for
   it. `bin/ado-token-bridge.sh` is not involved anywhere in this test.

## What is NOT yet done on c01 (honest gaps, do not assume complete)

- **`/workspace` is a plain directory on this VM's OWN root disk**
  (`stat -c '%d' / /workspace` -> same device, `2096`), NOT a separate
  big-disk mount like the `nx`-owned VM documents for itself. 953 GB
  free on the same filesystem, so capacity is not a concern, but this is
  a structural difference from the `nx` model worth knowing before
  writing anything that assumes a dedicated `/workspace` device.
- **Docker is NOT installed as Docker CE.** `which docker` resolves to
  `/mnt/c/Program Files/Docker/Docker/resources/bin/docker` (a Windows
  binary via `/mnt/c` interop, not a WSL-native `docker` on PATH); the
  actual `docker` command is absent inside the distro until Docker
  Desktop's WSL integration is toggled on for THIS distro (a GUI act in
  Docker Desktop settings, not scriptable from here) OR Docker CE is
  installed the way `provision-wsl.sh` does for the `nx` VM. Undecided
  which to prefer; flag for the operator.
- **`/workspace/lserver` and `/workspace/wwwrootsdx` are NOT yet landed**
  on the bazhou-owned VM. An attempt to `rsync` them from the `nx`-owned
  VM (via this session as a relay hop, since the two VMs cannot reach
  each other directly -- see below) stalled indefinitely on one large
  file (`L-server/runtime/windows-node/node.exe`, 91 MB) after
  successfully landing ~114 MB / 3,686 smaller files; killed and not yet
  resumed. The service stage (L-server, wwwrootsdx-mcp) has NOT been
  confirmed running on this VM.
- **The two WSL VMs on the same box cannot reach each other by IP.**
  Measured: `nx`'s VM has TWO addresses (`10.30.2.154` mirrored,
  `172.25.159.143` WSL-internal); `bazhou`'s VM has only
  `172.31.205.48`, a THIRD, unrelated private range. `bazhou`'s own
  `.wslconfig` did not exist (mirrored networking is a per-Windows-
  account `.wslconfig` setting, not global) -- one was written
  (`networkingMode=mirrored`) but a WSL **reboot is required** for it to
  take effect and has NOT been done yet (deferred: this session
  currently depends on the `nx`-owned VM's L-server staying up, so nx's
  VM must not be restarted; rebooting bazhou's OWN VM is safe and still
  pending). Until reboot+re-verify, treat cross-VM direct transfer as
  unavailable; the working path is always through this outer session as
  a relay (slow, ~130 KB/s, same relay-through-`sv` ceiling this fleet
  has measured before).

## c01 PILOT COMPLETE, 2026-09-14 — every open gap above closed and measured

- **Docker**: resolved as Docker CE (not Docker Desktop integration) --
  `docker --version` -> 29.8.0, and PROVEN by running a real container
  (`docker run --rm hello-world` -> "Hello from Docker!", then cleaned
  up). `bazhou` added to the `docker` group so `sudo` is not required
  for routine use (takes effect on next login/session).
- **`lserver` + `wwwrootsdx` landed** on `c01bazhou` at `/workspace/`,
  owned by `bazhou`. Transport: relayed through the orchestrating
  session (the two WSL VMs cannot reach each other directly -- see the
  cross-VM-networking note below, unresolved and deferred). One 91 MB
  file (`L-server/runtime/windows-node/node.exe`, a WINDOWS-side
  fallback binary the WAM bridge does not strictly require -- see
  `lserver-bundle-weight-suggestion.md`) was excluded after stalling
  the transfer twice; everything else (115 MB / 3,745 files for
  lserver, 69 MB / 4,421 files for wwwrootsdx) landed clean.
- **L-server STARTS and is HEALTHY** on `c01bazhou`:
  ```
  $ sudo bash scripts/install-tmux-service.sh
  INSTALL_OK launcher=/usr/local/sbin/wam-lserver-tmux ...
  $ sudo ./bin/l-server-tmux start
  READY HEALTHY sessions=1 panes=1 ... socket_ok=1
  $ curl http://127.0.0.1:11434/health
  {"status":"ok","port":11434}
  ```
  :ONE_REAL_INSTALLER_GAP_FOUND_AND_FIXED — `install-tmux-service.sh`
  expects `/etc/wsl.conf` to ALREADY have a `[boot]` section with a
  `command = ...` line, which it REPLACES via `awk` (exits 42 if none
  found). That convention comes from the `nx`-anchored VM's own
  boot-command wiring; a plain interactively-installed WSL has
  `[boot]\nsystemd=true` with no `command=` line at all. Fixed by
  adding a placeholder (`command = /bin/true`) before running the
  installer, which then replaced it with the real launcher path. This
  is a ONE-TIME manual step per fresh `bazhou`-owned VM until
  `install-tmux-service.sh` is taught to ADD the line when absent, not
  only replace it when present -- filed as a real gap, not fixed here
  (out of scope: this doc is the GCM finding, not an L-server patch).
- **wwwrootsdx-mcp STARTS and is HEALTHY** on `c01bazhou`:
  ```
  $ ./bin/wwwrootsdx-mcp start
  wwwrootsdx-mcp: started (session wwwrootsdx-mcp)
  $ ./bin/wwwrootsdx-mcp status
  HEALTHY session=wwwrootsdx-mcp pane_pid=9138 sock=.../mcp.sock
  ```
  No installer gap here -- the release bundle's own lifecycle CLI just
  needed its executable bit re-asserted after transfer (`chmod +x`).

So the FULL bootstrap-and-service pilot is proven end to end on c01,
with NO helix bridge, NO `nx`-owned VM, and NO ADO PAT anywhere in the
path: EntraID SSH answers, ADO git clone+push work, both services run
and pass their own health checks.

## Unresolved, deferred (not blocking the c01→c02-04 rollout)

- **The two WSL VMs on one box cannot reach each other by IP.** `nx`'s
  VM has a mirrored address (`10.30.2.154`) plus its own WSL-internal
  one (`172.25.159.143`); `bazhou`'s VM has a THIRD, unrelated private
  range (`172.31.205.48`) -- `bazhou`'s own `.wslconfig` did not exist
  before this session (mirrored networking is set per-Windows-account,
  not globally); one was written (`networkingMode=mirrored`) but the
  WSL VM has NOT been rebooted to pick it up, because THIS SESSION
  currently depends on the `nx`-owned VM's L-server staying up and a
  reboot of `bazhou`'s OWN VM is independent and safe, but was not
  prioritized once the session-relay transport proved sufficient (slow,
  ~130 KB/s, but it finished both transfers). Re-measure after a reboot
  before assuming direct box-internal transfer works; do not assume.
- **`install-tmux-service.sh`'s `[boot]` assumption**, above -- a real
  but small gap for the NEXT session to decide whether to patch or to
  keep documenting as a one-time manual step.

## Ruling for c02/c03/c04, 2026-09-14

:USER_RULING, verbatim: "let's build bazhou wsl, one by one" /
"I will manully install wsl on c02, c03 and c04." Sequence per box,
once the operator's manual `wsl --install` under their own EntraID
login is done:

1. Confirm `provision-wsl.sh`'s new step 0 guard does NOT refuse (i.e.
   `WSL_OWNER` is NOT `<hostname>\nx`) -- if it refuses, the manual
   install did not complete, or the wrong distro was targetted; stop
   and fix that before anything else.
2. Run `provision-wsl.sh` as root inside the new distro (baseline:
   node, git, GHCP CLI, sudoers NOPASSWD, dot-emacs, GCM wired).
3. Install `openssh-server`, bind to a free port (2201 pattern; check
   for collisions first -- do not assume 2201 is free on every box).
4. Add the fleet key to `~/.ssh/authorized_keys`; add an SSH alias
   (`c0Nbazhou`) alongside the existing `c0Nwsl`/`c0Nu`/etc.
5. PROVE the ADO path for real: `git clone` + `git push` + delete a
   throwaway branch against a real ADO repo, same as c01's proof above
   -- do not accept "GCM configured" alone as sufficient.
6. Install Docker CE (not Desktop integration), prove with a real
   container run, add the human user to the `docker` group.
7. Land `lserver` + `wwwrootsdx`, apply the `[boot]` command-line fix
   before `install-tmux-service.sh`, start both, confirm HEALTHY via
   each service's own status/health check.
8. Only after ALL FOUR boxes are individually green: revisit whether
   the fleet's SSH aliasing / `wsl-fleet-anchor` mechanism itself
   should change, as its own separately-reviewed commit -- not decided
   or assumed in this doc.

## Standing fix that remains correct regardless

`bin/gcm-hang-fix.sh` (committed `5f71d49`) and the matching
`provision-wsl.sh` change still stand and are NOT reverted by this
correction: the `nx`-owned fleet VM structurally cannot authenticate via
GCM (S4U accounts cannot complete an interactive OAuth/WAM flow — that
part of the original diagnosis was always correct), so resetting its
`credential.helper` to empty remains the right move for THAT VM — it
converts a permanent hang into a fast, honest failure. Once the
`bazhou`-owned VM is the fleet's operational path for a box, the
`nx`-owned VM's own credential.helper never needs to be anything other
than empty; `bin/ado-token-bridge.sh` remains available as a fallback
for boxes that have not yet had a `bazhou`-owned WSL installed.

## Rule

**"WSL can't do GCM/DPAPI" is not a WSL limitation — it is an
S4U/service-account limitation, wearing WSL's clothes.** Before
concluding a WSL-interop credential path is unfixable, check whether the
WSL VM under test is owned by an interactively-logged-on Windows account
or a service account — `wsl --list --verbose` run AS that account (not
as a different account SSH'd into the same VM) is the test, and a
control task landing in the RIGHT VM is how you know which one you
measured.

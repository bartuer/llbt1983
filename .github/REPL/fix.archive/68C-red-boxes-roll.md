# plan 68 Phase C -- c13, cj04, helix rolled to merge-43f1923 (2026-10-02, cj11_68_C)

Result: `recipes.sh core -t ctr` -> 31/31 CORE=ok, pin=94412517 (@85d461b).

## c13 / cj04
- c13: maint window, then `bin/oa-image-roll.sh`: image built and golden ok.  container-up rc=1 was
  only `CORE_BUNDLE=absent` because the Phase A bundle had not landed yet.  It is CORE=ok now.
- cj04 (driver): we split the roll.  The image build ran first (no downtime).  The recreate
  (from the `docker tag` line onward) waited until oa_smoke was WAIT.  Down for about 1 min,
  then CORE=ok.

## helix: Docker Desktop, no docker in WSL.  Four fixes, all on the box
1. The WSL docker CLI was there, but /var/run/docker.sock was missing.  Desktop
   `settings-store.json` had `IntegratedWslDistros: []`.  We set it to `["Ubuntu"]`, plus
   `AutoStart: true` so it comes back after a Windows reboot, then ran
   `docker.exe desktop restart`.  The first restart failed with `Wsl/Service/0x8007274c`
   (a timeout on `wsl -d ubuntu whoami`).  A second restart fixed it and the socket came up.
2. `yarn: not found`.  Node is nvm v24.14.0, and only `node` is symlinked into /usr/bin.
   The fix is to run the roll with `PATH=/usr/local/nvm/versions/node/v24.14.0/bin:$PATH`,
   because the postInstall step also needs `npm`.
3. `uv sync`: the repo needs uv >= 0.11.8, but helix had 0.8.14 in ~/.local/bin and nothing in
   /usr/local/bin.  We copied c13's /usr/local/bin/uv (0.12.22).
4. After that, oa-image-roll worked end to end: CORE=ok, golden ok.

# helix todo: close plan 02 item 1.4 (verify-as-a-diff against helix)

Recorded 2026-10-01T07:35Z from c00. A human must do this: it needs an
elevated shell on helix (CPC-bazho-DOABL), and helix's WSL interop is not
elevated.

## Does not block

AL smoke (augloop-workflows `02.augloop.smoke` CKP-3) is green without this:
23/23 boxes AL_SMOKE PASS (07:14Z).  WV2 149 only matters for cluster plan
02's eval legs (CDP port).  Do it when convenient.

## Why

`bin/verify-eval-box.sh helix` is plan 02's 1.4 test tool. helix is the
reference box, so it has to pass its own asserts. At 07:24Z it was RED:

| line | cause |
|---|---|
| `ASSERT_WV2_helix=FAIL rc1` | WebView2 149 pin drift: `policy_wildcard`, `env_var`, `autoupdate_locked False`. Running the pin from WSL fails with "Requested registry access is not allowed". |
| `ASSERT_HEALTH/API/MOUNTS_helix=FAIL` (empty) | helix's `ssh -N -L 6010:127.0.0.1:6010 c03` tunnel is gone; nothing listens on helix :6010. c03's `officeagent-dev` is healthy, so only the tunnel is missing. |

WV2 149 is required because it is the last version that still allows a CDP
port (user, 2026-09-07). The pin script is already on helix:
`C:\Windows\Temp\pin-wv2-149.ps1` (17896 B, 2026-10-01 07:24).

## Do

1. On helix, open PowerShell **as Administrator**.
2. Run the one-liner:
   `& C:\Windows\Temp\helix.todo.ps1`
   (copy it from `.github/REPL/fix.archive/helix.todo.ps1`, or paste its
   last line). It does three things:
   - runs the pin;
   - runs `-CheckOnly`, which should print `rc=0`;
   - starts the c03 tunnel if it is missing and prints its `/health`.
3. From any cluster box: `bin/verify-eval-box.sh helix`. Every
   `ASSERT_*` line should pass and the exit code should be 0.
4. Flip plan 02 item 1.4 to `[X]` (`.github/REPL/02.eval.wave.org.txt`,
   `:interrupt:` -> `:interrupt_TAKEN_AND_CLOSED:`), commit and push.

## Still open after this (not helix-only)

- `DIFF_EXCEL`: C01 has 16.0.20430 and helix has 16.0.20306. Downgrading
  Office is expensive, so either rule "pin helix forward" or accept the
  difference.
- The tunnel is started by hand and will not survive a reboot. Make it a
  service if 1.4 is going to be re-run.

## Also (2026-10-02, reboot postmortem): stop helix hibernating

Hibernate is AVAILABLE again. The 2026-10-01 dark window (14:02–15:17Z) was
hibernate → cold boot → no logon. In the same elevated PowerShell, run:

    powercfg /hibernate off
    powercfg /change standby-timeout-ac 0
    powercfg /change hibernate-timeout-ac 0

Verify with `powercfg /a` (no Hibernate). See helix-reboot-2026-10-01-postmortem.md.

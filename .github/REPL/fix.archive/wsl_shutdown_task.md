# Is there a Windows task that shuts WSL down? Searched, not found.

**2026-09-16.** User asked whether a Windows scheduled task is
responsible for shutting down WSL — a reasonable hypothesis given the
same-day recurrence recorded in `stopped-vm-not-a-firewall.md` (all five
boxes' WSL sshd went dark within the same window). Swept the whole
fleet before writing anything down.

## What was searched, and how

Fanned out across `c01win`–`c05win` (all five Windows hosts):

1. Every scheduled task whose **action** contains `wsl` AND `shutdown`
   together — `Get-ScheduledTask | Where { $_.Actions... -match 'wsl' -and
   ... -match 'shutdown' }` — **zero hits on any box.**
2. Every task whose **name or path** contains `wsl` (case-insensitive) —
   found only `fleet-wsl-boot` (the STARTER task documented in
   `stopped-vm-not-a-firewall.md`; its action is `wsl.exe -d Ubuntu -u
   root --exec ... systemctl start ssh ... sleep infinity`, the opposite
   of a shutdown) plus one unrelated per-box task (`WSLBridgeClone` on
   c01, `fleet-wsl-sshd` on c05) that clone a repo or configure sshd, not
   terminate anything.
3. Microsoft's own built-in `\Microsoft\Windows\*` task tree, filtered
   for `wsl` — **empty on every box.** There is no first-party scheduled
   task for WSL lifecycle on these images.
4. Every **session-state-change / logoff-triggered** task on every box —
   a long, IDENTICAL list of generic platform tasks (1ES Telemetry,
   OneDrive startup/reporting, Office feature updates, NCSI, policy
   configuration, calibration loader) — none reference `wsl` in their
   name, path, or action.
5. `.wslconfig` on every box: `vmIdleTimeout=-1` everywhere, confirmed
   (already established as correct and a red herring in the sibling
   doc — present precisely to PREVENT an idle reap, not cause one).

**Verdict: no scheduled task, first-party or fleet-authored, shuts WSL
down on any of the five boxes.** The measured table:

```
BOX      BOOT (fleet-wsl-boot)   HIBERNATION_AGENT
c01win   Running/267009          Ready
c02win   Running/267009          Ready
c03win   Running/267009          Ready
c04win   Running/267009          Ready
c05win   Running/267009          Ready
```

(`267009` = "task is currently running" — the normal in-progress code
for a live `sleep infinity`, not an error. All five recovered by the
same-day `/End`+`/Run` fix described in the sibling doc and have stayed
up since.)

## The one candidate found that is NOT ruled out

**`1ESDevBoxHibernationDelayAgent`** exists on all five boxes
(`C:\.tools\Setup\HibernationDelayAgent\...\1ESDevBoxHibernationDelayAgent.exe
--telemetryMode Production`, triggered on a time schedule). This is a
Microsoft 1ES Dev Box **platform** agent, not a fleet-authored task, and
its own name says its job is to *delay* hibernation, not cause it —
which makes it a plausible mechanism for a **fleet-wide coordinated**
interruption (Dev Box hibernating the whole VM would kill everything
inside, including the boot task's `sleep infinity` process, without
leaving a "task was shut down" trace anywhere in Task Scheduler) but its
last recorded run on c01 succeeded (`LastTaskResult=0`) shortly before
this check, which is not evidence either way.

`Get-WinEvent` for sleep/resume/hibernate event IDs (1, 42, 506, 507) in
the System log returned nothing usable — unrelated Secure Trustlet
(`NgcIso.exe`) noise crowded out anything at those IDs, and several
calls errored on a null result, meaning **this box's event log does not
retain the specific power-transition events that would prove or
disprove Dev Box hibernation as the trigger.** This is a real
measurement gap, not a finding — recorded so the next session does not
re-walk the same dead end.

## What this means for the sibling doc's open question

`stopped-vm-not-a-firewall.md` flags "why all five boxes' boot-task
processes exited at roughly the same time" as unexplained and lists a
"shared host-side maintenance window" as one plausible, unmeasured
cause. This search neither confirms nor refutes that — it rules out the
one thing that WOULD have made it simple (an explicit, fleet-authored
"shut down WSL" task) and leaves the Dev Box hibernation agent as the
most Dev-Box-shaped remaining candidate, unconfirmed.

## If this recurs again

1. Re-run the same five-box sweep above FIRST — if a new task now shows
   up with `wsl` + `shutdown` in its action, this doc's "not found"
   verdict is stale and should be corrected, not re-asserted.
2. Capture `Get-WinEvent -LogName 'Microsoft-Windows-Kernel-Power/*'`
   (not the generic System log) for power-transition events around the
   exact outage timestamp — the generic System log query used here does
   not carry these IDs on this platform image.
3. Check `1ESDevBoxHibernationDelayAgent`'s own log directory under
   `C:\.tools\Setup\HibernationDelayAgent\` for a timestamped record of
   an actual hibernation/delay decision, rather than inferring from the
   scheduled task's own `LastTaskResult` (which only reflects the
   *agent's* exit code, not whether hibernation happened).

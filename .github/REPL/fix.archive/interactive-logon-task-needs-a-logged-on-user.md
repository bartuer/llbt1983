# NEEDS_HUMAN_LOGON is literal: an Interactive scheduled task needs a logged-on user

MEASURED 2026-09-14 on c01-c04, lserver bundle sha256 `b216208133bc`
(byte-identical on all four boxes -- verified, see below).

## The symptom

After delivering the auth-fix bundle to c03/c04 and re-running the service
stage, both boxes still ended:

```
COMPLETION=NEEDS_HUMAN_LOGON:{"error":{"message":"Error: TOKEN_WSL_WAM_BRIDGE_FAILED ...
```

while c01/c02 reported `COMPLETION=ok` from the same bundle.

The full error, obtained by driving the real auth path with a VALID model
(see trap 1) rather than reading the truncated stage line:

```
TOKEN_WSL_WAM_BRIDGE_FAILED - Windows WAM bridge failed;
  refusing interactive device-code login in WSL -
TOKEN_WSL_WAM_SESSION_FAILED - WAM_SESSION_BRIDGE_FAILED -
  timed out waiting for FAREAST\bazhou task result=267011 detail=no task error detail
```

`267011` = `0x00041303` = **SCHED_S_TASK_HAS_NOT_RUN**. Not a crash, not a
denial: Windows accepted the task, accepted `Start-ScheduledTask`, and then
never ran it. That is why there is "no task error detail" -- the task body
never executed, so it never wrote an error file.

## The mechanism

`L-server/src/auth/run-wam-bridge-in-session.ps1:94` registers the bridge with

```powershell
$principal = New-ScheduledTaskPrincipal `
    -UserId $InteractiveUser `        # default "FAREAST\bazhou"
    -LogonType Interactive `
    -RunLevel Limited
```

`-LogonType Interactive` means *run inside that user's existing interactive
logon session*. It does not create one. With no session to attach to, the
task stays `Ready` forever and `Start-ScheduledTask` still returns success.

This is the WAM half of the same session split already written up in
`session-0-cannot-launch-excel.md`: a per-user Windows resource, requested
from WSL, that silently no-ops when the user is not logged on.

## The measurement

Ruled out the two cheap explanations first:

| check | c01 | c02 | c03 | c04 |
|---|---|---|---|---|
| bundle tarball sha256 | `b216208133bc` | `b216208133bc` | `b216208133bc` | `b216208133bc` |
| Task Scheduler service | Running/Auto | Running/Auto | Running/Auto | Running/Auto |

Same artifact, same scheduler. Then a repro with no L-server in it at all --
register a task that does nothing but `cmd /c echo ran > file`, start it,
wait, read `LastTaskResult`:

| principal | c01 | c02 | c03 | c04 |
|---|---|---|---|---|
| `FAREAST\bazhou` + `-LogonType Interactive` | RESULT=0 RAN=True | RESULT=0 RAN=True | **267011 RAN=False** | **267011 RAN=False** |
| `SYSTEM` + `-LogonType ServiceAccount` | - | - | RESULT=0 RAN=True | - |

and the variable that predicts it exactly:

| | c01 | c02 | c03 | c04 |
|---|---|---|---|---|
| `explorer.exe` count | 1 | 1 | 0 | 0 |
| `explorer.exe` SessionId | 2 | 2 | - | - |
| `COMPLETION` | ok | ok | NEEDS_HUMAN_LOGON | NEEDS_HUMAN_LOGON |

The SYSTEM row is the control: it proves the scheduler on c03 runs tasks
fine. Only the *Interactive* principal fails, and only where nobody is
logged on. The stage name was accurate all along -- `NEEDS_HUMAN_LOGON` is
not a vague "auth didn't work", it is a literal, satisfiable precondition.

## Consequence

c03/c04 cannot pass the service stage by any change to the bundle or the
scripts. Someone must open an RDP/console session as `FAREAST\bazhou` once;
the WAM bridge then has a session to run in. This is the same prerequisite
the Excel shim needs, so one logon unblocks both.

`bin/service-up.sh` is already correct here: it reports `NEEDS_HUMAN_LOGON`
and does not pretend. No script change is warranted -- what was missing was
the *diagnosis*, so the next person does not re-deliver the bundle a third
time expecting a different result.

## Traps

1. **A bad model name never reaches auth.** My first probe posted
   `"model":"gpt-4o"` and got back `Unknown model 'gpt-4o'. Available:
   gpt-54-mini, ...`. That is a 200-level request-validation reply that
   returns BEFORE token acquisition, so it looks like the auth path is
   healthy. Always drive the error path with a model the server lists.

2. **`sed`-editing a probe can invent the failure you are looking for.** I
   derived the SYSTEM variant by rewriting the Interactive script with two
   `sed` substitutions; it printed `RESULT=267011 RAN=False` and nearly
   became "SYSTEM fails too, so the session theory is wrong". The
   substitution had not applied cleanly. Re-running from a
   purpose-written script gave `RESULT=0 RAN=True`. Write the control
   probe, do not patch the treatment probe into one.

3. **Uniform output across the fleet is evidence about the PROBE.** Three
   separate win-tier attempts here returned `-` or `0` on all four boxes
   (`query session`, `$env:USERNAME`, an `-join` expression). None were
   real; all were quoting artifacts. The rule from
   `win-tier-probed-wsl-and-a-config-that-broke-the-next-box.md` held
   again: when four independent boxes agree perfectly, suspect yourself
   first. `@(Get-Process ...).Count` -- a single unquoted expression --
   was what finally worked.

4. **`ssh cNN` is the WSL host, not Windows.** `ssh c01 'powershell.exe ...'`
   with stdin redirection fails with `Stdio forwarding request failed`.
   The Windows tier is `cNNwin` (port 22); WSL is `cNNwsl` (2200).

5. **`Start-ScheduledTask` returning success means "the request was
   accepted"**, not "the task ran". The observable is `LastTaskResult`
   plus a side effect the body produces -- here, `LastRunTime` stays at
   the `11/30/1999` sentinel, which is the clearest tell that a task has
   never run.

## Bundle-weight note

`runtime/windows-node/node.exe` (91 MB) is present in the extracted bundle
and IS used by this path -- `acquire-token.js:203` passes it as
`-WindowsNode`. That does not retract
`lserver-bundle-weight-suggestion.md`: line 134 of the same file shows the
resolver already falls back to `L_WINDOWS_NODE` or a standard Windows
Node.js installation, which all four boxes have. The suggestion stands.

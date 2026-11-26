# `fleet ssh --script` silently fails past ~32 KB — the EncodedCommand wall

Found 2026-09-09 while running plan-01 item 9.19's `:test_tool:`
("`ssh C02win provision.ps1` -> still idempotent, exit 0").  It is not
idempotent; it does not run at all.

**This is a pre-existing defect, not a consequence of the 9.19 rename.**
Proved by running the *old* file content through the same verb:

```
git show HEAD:bin/provision-c01.ps1 > /tmp/old-prov.ps1
python3 bin/fleet.py ssh --box C02win --script /tmp/old-prov.ps1
  -> rc=255, stdout 0 bytes, stderr 0 bytes
```

## The failure

`v_ssh()` (bin/fleet.py) base64-encodes the script as UTF-16LE and sends
it as **one argv token**:

```python
f"powershell.exe -NoProfile -EncodedCommand {enc}"
```

UTF-16LE base64 inflates the payload by **~2.67x** (2 bytes/char, then
4/3 for base64).  Windows caps a command line at **32,767 characters**.
So any script over roughly **12.2 KB of source** exceeds the cap.

```
bin/provision.ps1   15,908 chars source
                 -> 42,424 chars base64
                 -> 42,466 chars full command line
                    vs 32,767 limit          = 1.3x OVER
```

## The threshold, measured rather than quoted

Sent synthetic payloads of increasing size through the real verb:

| source chars | full cmd chars | result           |
|--------------|----------------|------------------|
| 8,000        | 21,418         | `FRAG_OK=yes` ok |
| 11,000       | 29,418         | `FRAG_OK=yes` ok |
| 12,200       | 32,618         | `FRAG_OK=yes` ok |
| 12,300       | 32,882         | **rc=255, NO output** |
| 16,000       | 42,750         | **rc=255, NO output** |

The break sits exactly where the 32,767 limit predicts.

## Why this is the dangerous kind of bug

The failure is **silent**: rc=255 with **zero bytes on stdout AND
stderr**.  No "command line too long", no PowerShell error — because the
far side never got a command to run.  A caller that checks only for
output sees nothing and may read it as "no drift"; the earlier probe in
this session printed an empty result and looked like a clean run.

It is the same class the repo already documents for `fleet.sh` — a
plumbing fault that produces a *plausible wrong answer* rather than an
error.

## What still works (so do not over-correct)

The mechanism is fine below the cap.  A short EncodedCommand round-trips
correctly, quotes intact:

```
ssh C02win "powershell -NoProfile -EncodedCommand <enc of \"HELLO=$env:COMPUTERNAME\">"
  -> HELLO=CPC-bazho-PMBMN   rc=0
```

So the UTF-16LE/base64 design is right; it just has an unstated size
ceiling.

## The fix — APPLIED 2026-09-09 (plan-01 item 9.20)

Send the body on **stdin** instead of in argv, the way the `--wsl` branch
already does (`bash -s`, which has no such ceiling and is why the Linux
side never hit this).  The Windows equivalent:

```
ssh <box> "powershell.exe -NoProfile -Command -"   # script on stdin
```

**`-Command -` alone was tried first and is WRONG.** ssh -> cmd.exe eats
the `$` sigils before PowerShell parses them:

```
An expression was expected after '('.
```

The shape that works keeps **both** properties: `-EncodedCommand` carries
a *tiny fixed wrapper* (362 chars, never grows), and the real payload
rides on **stdin as base64**, decoded on the far side:

```python
wrapper = ("$b=[Console]::In.ReadToEnd();"
           "$s=[Text.Encoding]::Unicode.GetString("
           "[Convert]::FromBase64String($b));"
           "Invoke-Expression $s")
```

### Verified after the fix

| check | result |
|---|---|
| `fleet ssh C02win provision.ps1` run 1 | rc=0, 7 `KEY=value` stages |
| same, run 2 | byte-identical but the `DONE=` timestamp — **idempotent** |
| `fleet ssh C01win provision.ps1` | rc=0, same stages |
| `--wsl` branch | rc=0, no regression |
| stdin headroom | 48,028-char payload rc=0 (vs 42,424 needed) |
| quoting | `;` `&` `%` `|` `\` and `$env:` all survive |

### A trap worth recording

Two intermediate runs failed with `mux_client_request_session: read from
master failed: Broken pipe` and `Timeout, server 127.0.0.1 not
responding` — which look exactly like a size ceiling. Re-probing showed
40k and 48k payloads passing, so they were **transient relay/mux
flakiness**, not the limit. Bisecting rather than trusting a single
failed run is what told them apart.

Alternative (heavier): `scp` the script and run it by path.  That costs a
round trip and a temp file to clean up, and a fixed remote filename would
re-introduce the concurrent-run race that `fleet.sh` already suffered.

## Do not "fix" this back to a guard

An earlier in-tree edit asserted that **cmd.exe caps the line at 8191**
and refused anything over 7000 base64 chars. That number is wrong here
and was disproved directly: a **13,426-char command line succeeds**. A
7000-char guard rejects payloads that demonstrably work — and refusing
still leaves the provisioner un-runnable, which was the actual problem.

## Rule

**A payload size limit must be measured, not assumed — and a transport
ceiling is a bug to remove, not a limit to document.** Any transport that
embeds a body in argv has a ceiling; if the tool does not check it, the
ceiling surfaces as a silent wrong answer months later. Where the body
can ride on stdin instead, the ceiling should not exist at all.

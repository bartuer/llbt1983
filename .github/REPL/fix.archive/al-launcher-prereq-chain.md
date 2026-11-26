# Starting AL on a fleet box — four blockers, each hidden by the one before

Measured 2026-09-10 executing plan-01 item 9.3 on C01/C02. The item had
been parked for a day behind an assumed blocker that turned out not to
exist, and the real chain only revealed itself one link at a time.

## The assumed blocker was wrong

9.3 was recorded as blocked on an `office`-org ADO consent, a 32 GiB
clone, and node 24. None of those was the actual obstacle:

- **node 24** was already installed (9.21).
- **`@augloop-tools/cli` 3.14.19** was already installed *from the image*
  — the earlier probe read `C:\.tools\.npm-global` while npm's prefix on
  these boxes is `Q:\.tools\.npm-global`. Right mechanism, wrong drive.
- **the repo** never needed the consent: helix holds it and can
  authenticate, so it shipped as an artifact (4,016,600,210 B, sha16
  `bcabc00138438cd0`, byte-identical on arrival).

**Lesson:** a blocker recorded once should be re-measured before it is
believed. Two of three had expired.

## The chain, in the order it surfaced

Each of these was **invisible** until its predecessor was fixed.

### 1. The launcher resolved a PowerShell shim and fed it to node

```
augloop resolved via PATH -> Q:\.tools\.npm-global\augloop.ps1
node ... augloop.ps1 run -xl -d ...
  -> powershell.exe : Q:\.tools\.npm-global\augloop.ps1:2
```

`al_start.ps1` hard-codes `C:\.tools\.npm-global\...\bin\augloop`. That
path does not exist here, so it falls through to
`Get-Command augloop`, which returns npm's **PowerShell shim**
(`#!/usr/bin/env pwsh`). node cannot execute PowerShell.

Proof it was only a resolution bug — the real JS entry runs fine:

```
node Q:\.tools\.npm-global\node_modules\@augloop-tools\cli\bin\augloop --version
  -> 3.14.19
```

**Fix:** ask `npm root -g` and fall back to PATH only if that misses.
Applied on both boxes; `al_start.ps1.bak` kept, so it is one
`Copy-Item` to undo.

### 2. `yarn` absent while `package.json` pins `yarn@3.2.1`

```
ERROR Error: Command failed with exit code 1: yarn --version
YARN_CMD=NOT_FOUND       engines.yarn=^3.2.1       corepack=present
```

**Fix:** `corepack enable`. Corepack ships **with node 24**, so this
needed no feed access and no PAT — it is not blocked on 3.5.

Result: `yarn --version` → **3.2.1**.

> Trap: corepack's first run prints a `NativeCommandError` to stderr
> *while succeeding*. Read the value, not the stream. A check that
> asserts on "no stderr" reports a working install as broken.

### 3. mitmproxy — the current, genuine blocker

```
ERROR Mitmproxy is not installed, so we won't be able to start it.
      ... run `augloop setup` from admin terminal to install mitmproxy.
```

Measured after everything above:

```
AL_MASTER=none    AL_PORTS=none    NODE_PROCS=0
```

So 9.3's `:test_tool:` ("assert its port answers") still **fails**, and
the item stays open.

**Deliberately not run.** `augloop setup` installs a TLS-intercepting
proxy machine-wide and wants an admin terminal. That is a
security-posture change on a managed corporate box — the same class 9.17
declines to make unasked — and it should be a decision, not a step an
autopilot takes to turn a check green.

## The pattern worth keeping

**A failing start does not have one cause; it has a queue of them.** Both
this item and 10.3 (the container build) failed three-to-four times, each
on a different missing input, each invisible until the previous was
fixed. Two consequences:

1. **Do not report the first error as "the" blocker.** Fix it and re-run;
   budget for the next one.
2. **Do not treat a recorded blocker as still true.** Re-measure before
   planning around it — here, two of three had already expired.

## What 9.3 still owes

One named prerequisite (`augloop setup` → mitmproxy) instead of four
unknowns, plus the standing problem that `al_start.ps1` is **untracked**
in `augloop-workflows`: the path fix applied here lives on two boxes and
in no repository. On 31 boxes that file needs an owner, not a patch.

<!-- SENT COPY -- the original was delivered to the wam repo.
     Destination: host:/mnt/c/wam/.github/REPL/fix.archive/
                  release-bundle-size-suggestion-from-cluster.md
     Delivered:   2026-09-14 01:30, 4894 bytes.
     Status there: UNTRACKED (`??` on master) -- wam's owner decides
     whether to commit it, and a `git clean` there would remove it.
     THIS copy exists so the suggestion survives that, and so the
     cluster side can show what was actually sent. -->

# Suggestion from cluster: the release bundle can lose ~47 MB of 95 MB

Filed 2026-09-14 from `research/cluster` against
`archive/lserver.tar.gz` (95,640,533 bytes, sha `888e2948`, commit
`4bef9c51`) -- the pullable bundle produced by
`L-server/scripts/make-release.sh`.

Two items, both safe under a stated precondition, both measured.

## 1. `.github/REPL/fix.archive/` -- 12.7 MB compressed, unconditionally safe

51 MB uncompressed in the checkout, and it is two files plus noise:

```
17.9 MB  github.copilot-chat-0.38.2.extension.beautified.js
15.9 MB  vision_matches.txt
 0.3 MB  vscode_toolcalling.txt
 <0.1 MB each  the actual .md findings
```

A beautified VS Code extension dump and a grep-result dump. Nothing in
`src/`, `dist/`, `bin/` or `scripts/` reads them -- the only two
`fix.archive` mentions in the code are comments citing a *different*
repo's archive (`src/anthropic/routes.ts:115` names OfficeAgent's).

:trap: they look UNTRACKED inside the shipped bundle and are TRACKED
here. `git ls-files --error-unmatch` says untracked in the unpacked
artifact -- because the shipped `.git` is gc'd and pruned -- while the
same query in the source checkout says TRACKED, not gitignored. So a
`rm` does not fix it (they return on next checkout) and `.gitignore`
would not untrack them. **The fix belongs in the staging step.**

Suggested: `make-release.sh` stages by explicit `cp` (lines 31-37), so
add a size guard when copying `.github`:

```sh
find .github -type f -size +1M   # exclude these at stage time
```

A size guard over an explicit exclude list, because nobody *decided* to
ship 34 MB of dumps -- they accumulated, and the next one will too.

## 2. `runtime/windows-node/node.exe` -- 34.2 MB, safe IF the consumer provisions Windows node

This one we got wrong first, and the correction is the useful part.

`src/auth/acquire-token.ts:99` resolves the Windows node in this order,
first hit wins:

```
1. <bundle>/runtime/windows-node/node.exe     <- the vendored one, FIRST
2. $L_WINDOWS_NODE
3. /mnt/c/Program Files/nodejs/node.exe
4. /mnt/c/Program Files (x86)/nodejs/node.exe
```

Our first conclusion was "redundant, Windows node is on every box."
Measuring refuted it:

```
vendored node.exe                        v24.14.0
/mnt/c/Program Files/nodejs/node.exe     c01 v24.14.0  c02 v24.14.0
                                         c03 v18.20.6  c04 v18.20.6
```

Dropping it then would have silently demoted half our fleet to **Node
18** for WAM token acquisition -- an auth failure whose message never
mentions node.

So we fixed the fleet instead. Windows node is now a provisioned
STAGE-2 prerequisite on our side (`bin/win-node.ps1`,
`fleet.py --stage winnode`), and all four boxes are v24.14.0. With that
done, the decisive measurement:

```
sha256 (bundled runtime/windows-node/node.exe)     63c259c81e5d...
sha256 (C:\Program Files\nodejs\node.exe on c02)   63c259c81e5d...
```

**Byte-identical.** The vendored copy duplicates what the box already
has, and candidate #3 resolves to the same bytes.

### The precondition must ship with the change

Dropping the vendored runtime is safe **only** for a consumer that
provisions Windows node. One that does not gets candidate #3 or #4 --
whatever Windows happens to have -- which is the v18 trap above.

Options, in increasing safety:

- **(a) drop it and document the prerequisite** ("Windows node >= 24
  required"). Smallest bundle; pushes the burden to every consumer.
- **(b) drop it and ASSERT at startup** -- resolve the Windows node and
  refuse to start (or emit a loud diagnostic) below a minimum major.
  Turns a silent auth failure into a named precondition failure.
- **(c) make it an opt-in extra** -- ship a `-slim` artifact without
  `runtime/`, keep the full one for consumers that want it vendored.

We would pick **(b)**: the current failure mode is the problem, not the
34 MB. `TOKEN_WSL_WAM_BRIDGE_FAILED` on a Node-18 box reads exactly like
a broken WAM bridge, and nothing in the message points at node.

:trap: the vendored copy outranks `$L_WINDOWS_NODE`, so an operator who
sets that variable to pin a runtime is silently ignored while the bundle
is present. Worth fixing regardless of the size question -- an explicit
override should win over a default.

## Net

| change | saving |
|---|---|
| drop `.github/REPL/fix.archive/` | 12.7 MB |
| drop `runtime/windows-node/` | 34.2 MB |
| **total** | **~47 MB of 95.6 MB (49%)** |

The `.git` history (11.6 MB, already gc'd+pruned) is NOT the weight --
it is the repairability the repack was for, and it should stay.

## What is NOT being suggested

Nothing about `.git`/`.github` shipping. That decision
("we are not optimizing for size, we are optimizing for fast iteration
at place") is right and this changes none of it -- item 1 is about two
research dumps that happen to live under `.github`, not about the
directory's presence.

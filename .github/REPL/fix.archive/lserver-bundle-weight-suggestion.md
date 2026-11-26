# Suggestion: where the 95 MB L-server bundle's weight actually is

MEASURED 2026-09-13/14 against `archive/lserver.tar.gz`
(95,640,533 bytes, sha `888e2948`, commit `4bef9c51`).

This started as "47 MB looks droppable". **Measuring it refuted half the
claim.** Both halves are written up because the refuted one is the more
useful finding.

## Where the bytes are

| item | compressed | verdict |
|---|---|---|
| `L-server/runtime/windows-node/node.exe` | 34.2 MB | **DROP** (was KEEP) — see SUPERSEDED below |
| `.github/REPL/fix.archive/` | 12.7 MB | **DROP** — safe, see below |
| `.git/` (already gc'd + pruned) | 11.6 MB | keep — this is the repairability the repack was FOR |
| everything else | ~37 MB | src, dist, node_modules, pane assets |

Both droppable as of 2026-09-14: **95.6 MB → ~49 MB (49%)**.

## STATUS 2026-09-14 06:25 — a reduced bundle shipped, and it STILL carries node.exe

`archive/lserver.tar.gz` was re-released at **72,154,344 bytes**
(sha `b216208133bc`, HEAD `d381858`), down from 95,640,533. Verified:
`OWN_GIT=22 OWN_GITHUB=204`, **3760/3760 files match the manifest**.

But the reduction came from ELSEWHERE:

```
tar tzf archive/lserver.tar.gz | grep -c 'windows-node/node.exe'   -> 1
largest entry: 87.1 MB  l-server/L-server/runtime/windows-node/node.exe
```

So `node.exe` is still the single biggest item in the artifact, and the
34.2 MB it costs compressed is still on the table. The ~23 MB that WAS
saved came from the `.git` gc and the dropped dumps.

That matters for how the remaining suggestion is read: the auth fix
(`ee725aa "Run WAM auth in bazhou session"`) and the size reduction
landed in the SAME release but are INDEPENDENT. Dropping the vendored
runtime is still an open, separable change — and now an unblocked one,
because the precondition below is satisfied on every box.

## SUPERSEDED 2026-09-14 — `node.exe` IS now droppable, because we fixed the fleet

The refutation below stands **on the facts as they were**: c03/c04 ran
Windows node v18.20.6, so dropping the vendored copy would have demoted
them. The user's response was the right one and inverts the conclusion:

> "if we make node is prerequisite of service even on Windows? then we
>  will not bundle the Windows node! let's fix the Windows node at
>  cluster side"

DONE, cluster-side. `bin/win-node.ps1` + `fleet.py --stage winnode` now
provision Windows node as a STAGE-2 PREREQUISITE (the WAM bridge shells
out to it), and the fleet is uniform:

```
BOX  NODE          was
c01  v24.14.0      v24.14.0
c02  v24.14.0      v24.14.0
c03  v24.14.0      v18.20.6   <- provisioned 2026-09-14
c04  v24.14.0      v18.20.6   <- provisioned 2026-09-14
```

And the decisive measurement — the vendored binary is **byte-identical**
to the provisioned one:

```
sha256 (bundled runtime/windows-node/node.exe)   63c259c81e5d...
sha256 (C:\Program Files\nodejs\node.exe on c02) 63c259c81e5d...
```

So the 34.2 MB is now a duplicate of something the box already has, and
`acquire-token.ts`'s candidate #3 (`/mnt/c/Program Files/nodejs/node.exe`)
resolves to the same bytes on every box. **Both items are droppable:
95.6 MB → ~49 MB, a 49% cut.**

The precondition is a REAL one and must ship with the request: dropping
the vendored runtime is safe **only** for a fleet that provisions Windows
node. A consumer who does not gets candidate #3 or #4 — whatever Windows
happens to have — which is exactly the v18 trap below.

---

## The original refutation (kept — it is why the precondition exists)

## REFUTED AT THE TIME: do NOT drop `node.exe`

My reasoning was "Windows node is already on all four boxes, so the
bundled runtime is redundant." The first half is true and the conclusion
is wrong.

`L-server/src/auth/acquire-token.ts:99` resolves the Windows node in this
order, first hit wins:

```
1. <bundle>/runtime/windows-node/node.exe     <- the bundled one, FIRST
2. $L_WINDOWS_NODE
3. /mnt/c/Program Files/nodejs/node.exe
4. /mnt/c/Program Files (x86)/nodejs/node.exe
```

Two measurements kill the idea:

```
bundled node.exe                         v24.14.0
/mnt/c/Program Files/nodejs/node.exe     c01 v24.14.0   c02 v24.14.0
                                         c03 v18.20.6   c04 v18.20.6
```

Dropping the bundle's copy silently demotes c03 and c04 to **Node 18**
for WAM token acquisition. The bundled runtime is not redundant — it is
what makes the auth path identical on every box regardless of what
Windows happens to have installed. That is the whole point of vendoring
a runtime, and it is worth 34 MB.

:trap: **the bundled copy outranks `$L_WINDOWS_NODE`.** So an operator
who sets that variable to pin a different runtime is silently ignored
while the bundle is present. Worth knowing before debugging "my override
does nothing"; not worth changing here.

:trap: **"the file exists on the box" is not "the same runtime".** The
fallback path resolves 4/4 (`test -f` → yes), which is exactly the cheap
green that made dropping it look safe. The version is the question, and
it differs across the fleet.

## CONFIRMED: drop `.github/REPL/fix.archive/` from the artifact

12.7 MB compressed, and it is two files plus noise:

```
17.9 MB  github.copilot-chat-0.38.2.extension.beautified.js
15.9 MB  vision_matches.txt
 0.3 MB  vscode_toolcalling.txt
 <0.1 MB each  the actual .md findings
```

(uncompressed; the directory is 51 MB in the upstream checkout)

A beautified VS Code extension dump and a grep-result dump. They are
research scratch, not service content: nothing in `src/`, `dist/`,
`bin/` or `scripts/` reads them. The only two `fix.archive` mentions in
the code are comments citing a **different repo's** archive
(`src/anthropic/routes.ts:115` names OfficeAgent's).

:trap: **they look untracked inside the bundle and are TRACKED
upstream.** `git ls-files --error-unmatch` says untracked in the unpacked
artifact — because the shipped `.git` was gc'd and pruned — but the same
query in `/workspace/research/wam` says **TRACKED**, not gitignored. So:

- deleting them from the working tree does NOT shrink the bundle
  permanently; they come back on the next checkout;
- the fix belongs in the **release script's exclude list**, not in a
  `rm` and not in `.gitignore` (which would not untrack them anyway).

### Suggested change, upstream

`/workspace/research/wam/L-server/scripts/make-release.sh` stages by
explicit `cp` (line 31-37), so the `.github` copy that the `.git`+`.github`
repack added should exclude the archive's bulk. Two options, cheapest
first:

1. **Exclude the directory** — `.github/REPL/fix.archive/` is findings
   prose; the bundle needs `.github/copilot-instructions.md` and the
   skills, not the research dumps.
2. **Exclude by size** — `find .github -type f -size +1M` at stage time.
   Survives someone adding the next 16 MB dump without re-editing a list.

(2) is more robust and self-maintaining; (1) is clearer about intent. A
size guard also catches the general case, which is the failure mode here:
nobody *decided* to ship 34 MB of dumps, they accumulated.

### Expected result

95.6 MB → **~83 MB**, a 13% cut, with zero behaviour change. Not the 47 MB
the first estimate claimed, because 34 MB of that estimate was load-bearing.

## Evidence

Mined from this session's `events.jsonl` and re-verified live before
writing (a log line is a record of a past measurement, not a current
fact — so every row below was re-run).

- The bundled runtime and the installed one are the SAME BINARY, so the
  vendored copy duplicates what every box already has.
  [`sha256 63c259c81e5d472b — bundled runtime/windows-node/node.exe AND C:\Program Files\nodejs\node.exe on c02`]
- Windows node was the blocker and is now uniform, so the precondition
  for dropping it is satisfied fleet-wide.
  [`C03/C04 winnode ok: before=v18.20.6 action=installed:24.14.0 now=v24.14.0`]
- Re-measured live 2026-09-14 06:2x, not read from the log:
  `-t win node='node -v'` → **v24.14.0 on c01, c02, c03, c04**.
  [`fleet-ssh.sh -b c01,c02,c03,c04 -t win node='node -v'`]
- The resolution order means the bundled copy WINS while present, which
  is why dropping it is a real change and not a no-op.
  [`L-server/src/auth/acquire-token.ts:99-106`]
- The newly released bundle still ships it — 87.1 MB uncompressed, the
  largest single entry.
  [`tar tzf archive/lserver.tar.gz | grep -c windows-node/node.exe -> 1`]
- The release that reduced size also carried the auth fix, but the two
  are independent changes.
  [`ee725aa "Run WAM auth in bazhou session"`, `408bad8 "Reduce the self-contained release size"`]

## The meta-lesson

The two items looked equivalent — "big files nobody needs". They are not:

- one is **vendored on purpose**, and the fleet is heterogeneous in
  exactly the way that makes it necessary (c03/c04 on Node 18);
- one is **accumulated by accident**, tracked upstream, and read by
  nothing.

The distinguishing question is not "how big" but **"what breaks if it is
gone?"** — and that is answerable only by reading the resolution order
and measuring every box, not by reading a size column.

Had the original suggestion been acted on as written, c01/c02 would have
kept working (same version by luck) and c03/c04 would have silently
changed WAM runtimes — a fleet-heterogeneity bug that reproduces on half
the boxes, which is the hardest kind to find.

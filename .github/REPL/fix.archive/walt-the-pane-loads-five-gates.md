# The workbook add-up runs in real Excel, 5/5 — and the five gates it took

MEASURED 2026-09-19. Plan 17 `Goal [4/4]`.

```
BOX    RESULT
c01    CPC-bazho-RP0DF SMOKE_PASS answer=42 written=42
c02    CPC-bazho-PMBMN SMOKE_PASS answer=42 written=42
c03    CPC-bazho-8SBST SMOKE_PASS answer=42 written=42
c04    CPC-bazho-0U0P5 SMOKE_PASS answer=42 written=42
c05    CPC-bazho-ZLP0K SMOKE_PASS answer=42 written=42
```

`written=42` is the half that matters: a second `execute_script` reads B1
back, so a write that silently did nothing cannot pass. `success:true` is
never the acceptance.

## Five gates, ONE error message

Every gate produced the identical `Client connect timeout ... 120000 ms`,
which is why they could only be separated one at a time.

| # | gate | fix |
|---|---|---|
| 1 | manifest registered with a **WSL path** | `{posix, win}` pair; Excel reads the win spelling |
| 2 | workbook handed to Excel as a **POSIX path** | `posixPathToWin`, fails closed |
| 3 | pid matched by splitting a POSIX path on `\` | pass the win spelling, split on both separators |
| 4 | **Protected View** on the `wsl.localhost` UNC | Excel trusted location + `AllowNetworkLocations=1` (box state) |
| 5 | **the workbook never referenced the add-in** | per-session copy carrying the webextension |

## Gate 5 was documented years before it was implemented

`manifest.ts`'s own header states it:

> BOTH halves are required: the manifest declares the auto-show extension
> point, the workbook REFERENCES it.

Registering under `WEF\Developer` only makes the add-in **available**
(*Insert > My Add-ins*). The opener is an OOXML part inside the workbook.
`workbook-fixture.ts` already built those parts and had **no production
caller** — it applied only to workbooks the code GENERATES, while
`start_session`'s contract is a caller-named file. `excel-discovery.ts`
and `OPERATING.md` both promised a per-session copy that no code created.

**The answer was in the repo the whole time, in a comment above the code
that needed it.**

## The trap I walked into twice

Writing the per-session copy, I put it in `helperStateDir()` — `/tmp`.
The log said `+3 parts`, the copy existed, and Excel opened nothing:
**the same namespace bug I had fixed in the manifest path one commit
earlier.** A path consumed by Excel must derive from `helperStateDirWin()`,
always. Knowing a rule and applying it are different things; the second
occurrence is what makes it worth writing down.

## Fan-out found a different drift than predicted

The plan expected per-box drift in the containers. What actually bit:
**`dist/` is gitignored**, so pulling the source left 4/5 boxes running
the OLD code. Each peer needed `git checkout -- service/` (the
release-artifact state deletes `src/` and `tsconfig.json`), a rebuild, a
re-bundle and a restart before the sweep meant anything.

:trap: **A FAN-OUT OF A FIX THAT ONLY EXISTS IN `dist/` ON ONE BOX
MEASURES THE OLD CODE ON THE OTHER FOUR** — and reports it as a per-box
result. Assert the artifact carries the fix (`grep -c <symbol> dist/...`)
before trusting any row.

## Other traps worth keeping

- **Do not pipe `start_session` and `execute_script` together.** Both
  arrive at once and the script runs before the pane connects
  (`session N is starting, not ready`). The pane connect is a barrier.
- **Always `close_session`.** Killing Excel under a live session leaves
  the MCP socket refusing connections; `status` reports `BROKEN
  dead-socket` and the service needs a restart.
- **The session id is the service's, not yours.** A fixed id makes run two
  fail with `session 1 already exists`, which reads as a broken service.
- **A minimal 4-part `.xlsx` raises an Excel REPAIR dialog** that stalls
  the pane forever. The generated fixture carries styles/theme/docProps.
- **Stale `WEF\Developer` entries point at deleted files** and nothing
  prunes them, so "is the add-in registered?" can read `True` for another
  session's GUID.
- **`buildZip` writes STORED entries; real `.xlsx` are DEFLATED** (method
  8) — hence `zip-read.ts`, which reads the CENTRAL DIRECTORY rather than
  walking local headers (a streaming-bit entry reports `compressedSize=0`
  locally).

## Upstream commits

`wwwrootsdx` `467935b` (the pane connects), `a882091` (tests follow the
contract change; 32/32).

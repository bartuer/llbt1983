# REPL number-prefixed test scripts moved to .github/REPL/test/ (plan 42, a8aa31da)

Why REPL search was noisy and what the move actually required — measured,
not argued. Kept because the next person who moves a REPL script hits the
same three non-obvious traps.

## The noise
`ls .github/REPL` returned, for a plan number N, both `N.<slug>.org.txt`
(the ONE doc you wanted) and a fistful of `N.*.test.sh` / `N.*.py`
helpers. 11 such helpers sat at REPL root. They now live under
`.github/REPL/test/`; a number-search returns only the plan doc (+ the
`25.japan.east.peers` data dir).

## It is NOT a plain `git mv` — the deeper path breaks assumptions
Every script assumed it lived exactly two levels under repo root. One
level deeper breaks that unless each site is fixed:

- **8 shells** used `cd "$(dirname "$0")/../.."` to reach repo root →
  now `../../..`.
- **`39.odsp.proof.py`** used `os.chdir(...,"..","..")` → add a third `".."`.
- **`36.u3.fake-copilot.py`** is a SHARED fixture (3 tests exec it by
  path). It moved, so its 4 caller references
  `.github/REPL/36.u3.fake-copilot.py` → `.github/REPL/test/…`. Its own
  body is location-independent (uses `os.path.dirname(go)` on a runtime
  path), so no edit to the fixture itself.
- **8 sibling `*.org.txt`** cite these scripts as their `:test_tool:`;
  each citation was re-pathed to `test/` so a reader can still open it.

## Three non-obvious traps (the reason for this note)
1. **Not every script uses `$0`.** `34.session.fabric.test.sh` hardcodes
   `R=/workspace/cluster` (absolute) and never `cd`s — so it needed NO
   edit. A blanket sed on `dirname "$0"` would have missed nothing here,
   but the reverse trap (assuming all scripts are relative) would have
   "fixed" a file that was already correct. Verify each script's own
   root-finding form.
2. **`git mv` does NOT add an exec bit, and two of these were never
   executable.** `40.swarm.test.sh` and `41.anywhere.test.sh` were
   `100644` in HEAD (run via `bash x`, not `./x`). The verification tool
   must assert the file-mode is PRESERVED (equal to HEAD's mode per
   file), not blanket-require `+x` — requiring `+x` is both a false RED
   and scope creep (kiss).
3. **Plan-number collisions recur.** Mid-move, a concurrent workstream
   (`42.room.wait.final`) had ALSO grabbed prefix 42 and committed
   `42.a.test.sh` / `42.b.test.sh` at root. They are the SAME noise
   class but a DIFFERENT owner's `:test_tool:`s. They were NOT swept
   into this commit (that would mix two unrelated changes and rename
   another plan's tool without consent); instead a `decouple41` room
   task handed the move to that owner. Two `42.*.org.txt` plan docs
   coexisting is a plan-level clash but not REPL search noise — the
   `.org.txt` is exactly what a number-search should return.

## The arbiter
`.github/REPL/test/42.reorg.test.sh` (S1..S8) is model-free and needs no
fleet. It checks the STRUCTURE the move must preserve: nothing owned left
at root, all 11 present with mode preserved, every `.sh` reaches root and
parses, both `.py` compile, fixture callers rewritten, no stale org.txt
citation, git records the move as a rename (history kept), and the
fixture starts from repo root with no path/import error. Run it from repo
root in a shell separate from the one doing edits.

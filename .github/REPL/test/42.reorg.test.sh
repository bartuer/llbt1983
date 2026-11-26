#!/usr/bin/env bash
# 42.reorg.test.sh -- plan 42 (repl.test.reorg) :test_tool:  (Phase D)
#   Static + smoke gate proving the git-mv of 11 number-prefixed helper
#   scripts into .github/REPL/test/ broke NOTHING.  Model-free, no fleet;
#   it checks the STRUCTURE the move must preserve.  Run from repo root
#   in a shell SEPARATE from the one doing edits.
# Cases S1..S8 (RED on any).  Exit 0 iff ALL PASS.
set -uo pipefail
cd "$(dirname "$0")/../../.."            # repo root, from REPL/test/
R="$PWD"; T=".github/REPL/test"
fail=0
ok()  { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }

# The 11 scripts this plan owns (its scope; foreign 42.a/42.b excluded).
OWNED=(34.session.fabric.test.sh 36.cserver.test.sh 36.u2.next.test.sh \
       36.u3.dispatch.test.sh 36.u3.fake-copilot.py 37.cserver.service.test.sh \
       39.top.test.sh 39.watch.test.sh 39.odsp.proof.py 40.swarm.test.sh \
       41.anywhere.test.sh)

# ---- S1: no OWNED number-prefixed helper left at REPL root (G.2) --------
s1=0
for f in "${OWNED[@]}"; do
  [ -e ".github/REPL/$f" ] && { bad "S1 $f still at REPL root"; s1=1; }
done
[ "$s1" -eq 0 ] && ok "S1 no owned helper script left at REPL root"

# ---- S2: all 11 present under test/, git file-mode PRESERVED (not added) ----
# Contract is "don't break anything", i.e. keep each file's pre-move mode.
# Some scripts were 100644 in HEAD (run via `bash x`, never `./x`) -- adding
# +x would be scope creep (kiss).  So: assert the staged/working mode equals
# the mode the file had at its OLD path in HEAD, per file.
s2=0
for f in "${OWNED[@]}"; do
  [ -e "$T/$f" ] || { bad "S2 $f missing under test/"; s2=1; continue; }
  oldmode=$(git ls-tree HEAD -- ".github/REPL/$f" 2>/dev/null | awk '{print $1}')
  nowmode=$(git ls-files -s -- "$T/$f" 2>/dev/null | awk '{print $1}')
  # nowmode may be empty if only working-tree (not staged); fall back to fs bit
  if [ -z "$nowmode" ]; then
    if [ -x "$T/$f" ]; then nowmode=100755; else nowmode=100644; fi
  fi
  if [ -n "$oldmode" ] && [ "$oldmode" != "$nowmode" ]; then
    bad "S2 $f mode changed by move: HEAD=$oldmode now=$nowmode"; s2=1
  fi
done
[ "$s2" -eq 0 ] && ok "S2 all 11 under test/, git file-mode preserved"

# ---- S3: every test/*.sh reaches repo root & parses clean ----------------
# Owned .sh reach root either by cd .../../../.. OR by absolute R=/workspace
# (34.session.fabric hardcodes R=/workspace/cluster -- no cd).  None may
# still use the pre-move ../.. depth.
s3=0
for sh in "$T"/*.sh; do
  b=$(basename "$sh")
  [ "$b" = "42.reorg.test.sh" ] && continue          # self: skip depth rule
  if grep -q 'dirname "\$0"' "$sh"; then
    grep -qE 'cd "\$\(dirname "\$0"\)/\.\./\.\./\.\."' "$sh" \
      || { bad "S3 $b uses dirname cd but not ../../.. (repo root)"; s3=1; }
    grep -qE 'cd "\$\(dirname "\$0"\)/\.\./\.\."$' "$sh" \
      && { bad "S3 $b still has a pre-move ../.. cd"; s3=1; }
  else
    grep -qE '^R=/workspace/cluster|R="?/workspace/cluster' "$sh" \
      || { bad "S3 $b neither dirname-cd nor absolute R= -- how does it reach root?"; s3=1; }
  fi
  bash -n "$sh" || { bad "S3 $b bash -n syntax error"; s3=1; }
done
[ "$s3" -eq 0 ] && ok "S3 every test/*.sh reaches root & parses clean"

# ---- S4: py_compile on both moved .py --------------------------------------
s4=0
for py in "$T/39.odsp.proof.py" "$T/36.u3.fake-copilot.py"; do
  python3 -m py_compile "$py" 2>/tmp/42py.$$ \
    || { bad "S4 py_compile $(basename "$py"): $(cat /tmp/42py.$$)"; s4=1; }
done
rm -f /tmp/42py.$$
[ "$s4" -eq 0 ] && ok "S4 both moved .py py_compile clean"

# ---- S5: no stale fixture ref; 4 call sites resolve to a real test/ file ---
s5=0
# Exclude THIS test tool: it names the pattern in its own grep strings.
stale=$(grep -rn 'REPL/36.u3.fake-copilot.py' "$T"/ 2>/dev/null \
          | grep -v 'REPL/test/36.u3.fake-copilot.py' \
          | grep -v '42.reorg.test.sh' || true)
[ -n "$stale" ] && { bad "S5 stale non-test fixture ref: $stale"; s5=1; }
n=$(grep -rl 'REPL/test/36.u3.fake-copilot.py' "$T"/*.sh 2>/dev/null | wc -l)
[ "$n" -ge 3 ] || { bad "S5 expected >=3 caller files ref the moved fixture, got $n"; s5=1; }
[ -f "$T/36.u3.fake-copilot.py" ] || { bad "S5 moved fixture file absent"; s5=1; }
[ "$s5" -eq 0 ] && ok "S5 fixture callers rewritten & target exists"

# ---- S6: no org.txt cites a moved script at its OLD root path (G.4) ---------
# Exclude the plan-42 doc itself (it documents the OLD path deliberately).
s6=0
for f in "${OWNED[@]}"; do
  hits=$(grep -rn "REPL/$f" .github/REPL/*.org.txt 2>/dev/null \
           | grep -v "REPL/test/$f" \
           | grep -v '42.repl.test.reorg.org.txt' || true)
  [ -n "$hits" ] && { bad "S6 stale org.txt citation: $hits"; s6=1; }
done
[ "$s6" -eq 0 ] && ok "S6 no sibling org.txt cites a moved script at old path"

# ---- S7: git records the move as a RENAME (history preserved) ---------------
# Pre-commit, --follow can't cross the not-yet-committed boundary; the proof
# that this is `git mv` (not delete+add) is that the staged index shows a
# rename R<sim> from the old path to the new one.  Post-commit, --follow works
# too -- accept EITHER as green so the tool passes before and after E.1.
s7=0
# --name-status prints  R<sim>\t<old>\t<new>  (tab-separated, no "->").
renames=$(git -C "$R" diff --cached --find-renames --name-status -- .github/REPL \
            | grep -cE '^R[0-9]*'$'\t''\.github/REPL/[^\t]*'$'\t''\.github/REPL/test/')
sample="$T/40.swarm.test.sh"
follow=$(git -C "$R" log --follow --oneline -- "$sample" 2>/dev/null | wc -l)
if [ "$renames" -ge 1 ]; then
  ok "S7 git index shows $renames rename(s) into test/ (git mv, history kept)"
elif [ "$follow" -ge 2 ]; then
  ok "S7 committed: git log --follow shows $follow commits on sample (history kept)"
else
  bad "S7 no staged rename and --follow=$follow (<2): move may be delete+add"; s7=1
fi

# ---- S8: SMOKE -- fixture reachable from repo root, no path/import error ----
# Start the fixture; it should NOT die on ModuleNotFound / bad cwd. It waits
# on inotify for a 'go' file, so it will not exit on its own -> start it,
# give it a beat, assert alive (or a clean non-path exit), then kill.
s8=0
tmpout=$(mktemp)
setsid python3 "$T/36.u3.fake-copilot.py" >"$tmpout" 2>&1 &
fpid=$!
sleep 1.5
if kill -0 "$fpid" 2>/dev/null; then
  ok "S8 fixture started & alive from repo root (no path/import error)"
  kill -TERM -"$fpid" 2>/dev/null || kill "$fpid" 2>/dev/null
else
  wait "$fpid" 2>/dev/null; rc=$?
  if grep -qiE 'ModuleNotFoundError|No such file|Traceback|cannot|ImportError' "$tmpout"; then
    bad "S8 fixture died with a path/import error (rc=$rc): $(head -3 "$tmpout")"; s8=1
  else
    ok "S8 fixture exited cleanly (rc=$rc) with no path/import error"
  fi
fi
rm -f "$tmpout"

echo "------------------------------------------------------------"
if [ "$fail" -eq 0 ]; then echo "ALL PASS (S1..S8)"; else echo "SOME RED -- see FAIL lines above"; fi
exit "$fail"

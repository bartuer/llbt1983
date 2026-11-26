#!/usr/bin/env bash
# plan 42 B.2: quiet broken pipe (42-F2) on a scratch `*.test` channel.
#   1. 2 posts; `room -c C tail --all | head -1` prints exactly 1 line (the 1st post's
#      header: fmt puts the body on the next line),
#      tail exits 0, and its stderr has no `Traceback`.
#   2. same with `| grep -m1 <2nd body>` (the documented block-on-a-line).
#   3. no orphan: after the pipe closes, no `tail -c +1 -F` of C is left
#      running on this box (tail blocks in the hub's tail -F with nothing to
#      write, so without the stdout watcher it would hang forever).
#   4. control: `tail --all` into a file still streams both posts (the
#      watcher only fires on a closed pipe, not on a slow reader).
# No sleep/timeout (R-AWAIT): a closed pipe must end tail by itself; the
# control's reader is `grep -m1` on the file, fed by tail -F.
set -u
cd "$(dirname "$0")/../../.."
N=$$ C=s42b.$N.test S=/tmp/s42btest.$N; mkdir -p "$S"
HUBS=${ROOM_HUBS:-cj00wsl,c00wsl,c16wsl}
export ROOM_FROM=s42btest-$N
cleanup() {
    [ -n "${CT:-}" ] && kill "$CT" 2>/dev/null
    for h in ${HUBS//,/ }; do ssh -o BatchMode=yes "$h" "rm -f /var/lib/agent-room/$C.jsonl*" 2>/dev/null; done
    rm -rf "$S"
}
trap cleanup EXIT
fails=0
ok() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1  ($2)"; fails=$((fails+1)); fi; }
R() { bin/room.sh -c "$C" "$@"; }
I1=$(R post finding "s42b one $N")
R post finding "s42b two $N" >/dev/null

R tail --all 2>"$S/h.err" | head -1 > "$S/h.out"; rc=("${PIPESTATUS[@]}")
ok "head -1: 1 line"            '[ "$(wc -l < "$S/h.out")" = 1 ] && grep -qF "$I1" "$S/h.out"'
ok "head -1: tail rc=0"         '[ "${rc[0]}" = 0 ]'
ok "head -1: no Traceback"      '! grep -q Traceback "$S/h.err"'

R tail --all 2>"$S/g.err" | grep -m1 "s42b two $N" > "$S/g.out"; rc=("${PIPESTATUS[@]}")
ok "grep -m1: the 2nd line"     'grep -q "s42b two $N" "$S/g.out"'
ok "grep -m1: tail rc=0 grep 0" '[ "${rc[0]}" = 0 ] && [ "${rc[1]}" = 0 ]'
ok "grep -m1: no Traceback"     '! grep -q Traceback "$S/g.err"'
ok "no orphan hub tail -F"      '! pgrep -f "tail -c \+1 -F .*/$C\.jsonl" >/dev/null'

R tail --all > "$S/c.out" 2>"$S/c.err" & CT=$!
grep -m1 -q "s42b two $N" < <(tail -n +1 -F "$S/c.out" 2>/dev/null)
ok "control: file gets both"    '[ "$(grep -c "s42b .* $N" "$S/c.out")" = 2 ]'
ok "control: tail still alive"  'kill -0 $CT'

echo "42.b: $fails fail(s)"
[ "$fails" = 0 ]

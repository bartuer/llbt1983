# Garbage in the run-gates MS column: uutils `date` ignores the `3` in `%3N`

## Symptom
The verdicts are correct (15/15), but the timings are nonsense: `case-bench.sh PASS -1611914020953736083` and `assert-wpx-commands.sh PASS 91324200`.

## Cause
- On cj10 (Ubuntu 26.04), `/usr/bin/date` is **uutils coreutils 0.8.0** (Rust), not GNU.
- `date +%s%3N` prints `1791015617678123062`: seconds plus **9** nanosecond digits. GNU would print 3.
- `t1 - t0` therefore mixes digit widths and wraps around.
- `prg-ask.sh` already avoids this with `$(( $(date +%s%N) / 1000000 ))`.

## Affected scripts (all under .github/skills/prg)
- `bench/run-gates.sh` (lines 80 and 88)
- `prg-regress.sh` (lines 262–283)
- `prg-bench.sh` (`now_ms`)
- `bench/idx-bench.sh` (`now_ms`)
- `bench/corpus-bench.sh` (`now_ms`)

Benches that use `now_ms` report wrong ms on every uutils box. The pass/fail verdicts are not affected.

## Fix
Replace each use with `$(( $(date +%s%N) / 1000000 ))`, which works on both GNU and uutils. Afterwards, `grep -rn '%3N' .github/skills bin` should come back empty.

## Sessions
- **Seen by:** cj10_68_B, c10_267_bin2md-study and c12_267_prg-study (all ran run-gates in 70/A and 70/Z).
- **Fix owner:** any prg session. The change is mechanical, about 5 files.

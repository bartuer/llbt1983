# Retro 100-142: c00_wave share (122; also wave bak + integrate R.1-R.4)
No new bench was run for this retro.  The evidence is plan 122's MEASURED lines, the room logs and git.

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 122 wave 3 restart + onx beats offp (af03) + bench readiness | 3/4 DONE (user "wave3 actually success"; G3 c17 ws 05 carried) | 124 Z 38da255b: af03 onx c3 37/41, c3r2 38/41 > offp 34/41, 2 runs agree, 0 r0 PASS lost; U.1 9b97a0b6: 1M spec ask TERMS=1 380 s -> 79 s, SQL md5 identical; bench-ready 28/31 (08:10Z), drifted to 24/31 by 10-25 04:10Z | kept win (wave process + af03 beat + U.1 latency fix) | prg-ask.sh E4h rg -m cap + streamed reduce (always on); PRG_ASK_TERMS knob; room `wave`, cli wave tiles | keep U.1; keep PRG_ASK_TERMS only if 141 F inventory finds a live caller, else remove | cluster |

## Flags handed to 141 Phase F (cj03)
- CHECK PRG_ASK_TERMS: 122 U.1 made TERMS=1 output identical to TERMS=0, so pick one default and drop the knob.

## What worked / what cost too much / never again
- Worked: one orch per group in one room (`wave`) plus `cli wave` tiles, so 9 stalled plans restarted in about 12 h
  with every TODO phase holding a task or a recorded close.
- Cost too much: fleet pin drift.  READY went 28/31 -> 24/31 overnight because orchs pushed while benches were pinned.
  The repin-at-launch policy fixed it, but each bench still paid a resweep.
- Never again: two parallel splits or two claimants for one task (142 Z double claim, 143 double partition).
  First claim wins, and the others withdraw at once.

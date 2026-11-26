# Retro 100-142: cj04_w3g4_orch share (101 102 103 134)
No new bench was run for this retro.  The evidence is the ledgers (askbench-eval, deduped last verdict per case),
plan MEASURED lines, fix.archive docs and git (cluster 522dbb4f, ssg_agent 079ecfa, OA 32448c87dd4, EAEval 59cb816298).

| plan | Goal claimed | measured evidence | verdict | code still live (file:flag, default) | keep/remove/fix | repos |
|---|---|---|---|---|---|---|
| 101 S1-S4 pairwise demo | 6/8 (G7 J-mining, G8 h20 open) | h4.s{1..4}.pairwise: off 5/28 vs onx 26/28, LAND p=5.7e-06; offp arm (H) h4.offp28 17/28; fix.archive/101.pairwise.demo.md @0aeeb8ae | kept win (the pairwise harness + offp fair arm used by 103/105/110/112) | ssg wserver_leg.py:WSERVER_KEEP_OPEN (unset=close); cluster bin/h4-wide.sh H4W_ARMS (onx) / H4W_NAME / H4W_CASE_ROOT / H4W_CASES_FROM; ssg pair_bench.py arm offp; OA cihc-bench.py --invoke files | keep all (live in every h-set bench); G7/G8 ABORT: superseded by 112 (h20 in CD, h112e1 offp 10/19 onx 14/19); /workspace/.h4/h20 local j24 layout is dead | ssg_agent, cluster, OfficeAgent, CD users/cih/cdhard |
| 102 off-lane fail RCA | DONE 3/3 | 28/28 RCAs (A16 B3 C4 PASS5); scan forbidden 0; O: offp redo = fair gap onx 26 vs offp 17 (+9, raw off overstated +12); fix.archive/102.off.fail.rca.md | kept win (knowledge: led to the offp arm instead of an upload/jail WI) | cluster bin/h4-off-rca.py (no caller), bin/h4-off-scan.py (leak scan) | keep h4-off-scan.py (leak guard for any offp run); h4-off-rca.py = one-shot, archive candidate (remove in 141 F, doc keeps the result) | cluster, askbench-eval |
| 103 h30 | header said 0/4, but MEASURED 4/4 | h30.h30b offp 2/31 onx 25/31 -> h30f1 onx 29/31 (OA 9118f96cd9 keep-evidence rule) -> h30.h30f offp 1/31 onx 30/31, one cd_sha 919f96a9c5 (CD users/cih/h30); fix.archive/103.h30.md 04a5a56b | kept win (G1-G4 met; plan text never flipped) | OA 9118f96cd9 ctxcore SKILL keep-evidence rule (in HEAD, no flag); cihc-bench.py S5 + --cd-export/--cases-from; h4-wide H4W_CASES_FROM | keep; plan header fixed by this retro (D/E/F/Z DONE from ledgers) | OfficeAgent, cluster, askbench-eval, CD |
| 134 rule.assert w5 cbrb hc | W5 2/2; W6 0/2 NOT MET; W7 0/2 proposed | W5 D2 assert r1 43/49 r2 46/49; W6 137Z paired 41/40/40 of 43 vs cloud 40.7 (beat=no, CI [-.050,+.035]); fhb65 the only assert regression 0/3 | W5 = kept win (4 OA fixes + grounding staging); W6 = neutral (tie with cloud) | EAEval rbcb_suite.py groundingFiles staging (B) + --check missing-groundingFiles (E1); OA 9ac85a49720 howto, 8a98f34dc72 in-place col, d445b4c5cb2 per-group agg (all in HEAD, no flag); ssg 0817461+dd19af5 / a9aea09 selection (adopted by 132) | keep all; W7 HALT: W7.2 needs an x3 target smoke = new bench (token rule); W7.1 (0-call fhb65 diagnosis) can be done later from w6final run dirs | EAEval, OfficeAgent, ssg_agent |

## Flags handed to 141 Phase F (cj03)
- REMOVE cluster bin/h4-off-rca.py (one-shot plan 102 tool, no caller; result lives in fix.archive/102.off.fail.rca.md).
- KEEP WSERVER_KEEP_OPEN (default off; demo only, reap after use: idle window shows sign-in), H4W_ARMS/NAME/CASE_ROOT/CASES_FROM,
  offp arm, --invoke files, h4-off-scan.py, rbcb_suite.py groundingFiles staging + --check.
- No prompt text from 101-103/134 is measured flat: every OA rule above flipped targets (134 B smoke 6/8, 103 F +4).
- Data hygiene (not a flag): /workspace/.h4/h20 (101 K local j24) is unrelated to the CD h20 suite of 112; delete on boxes in R.3.

## What worked / what cost too much / never again
- Worked: the fair offp arm (101 H, from the 102 RCA) and one CD sha per ledger (103 G4): every later h-set gap is real, not a
  missing-input artifact, and the cases move by git+LFS, not rsync.
- Cost too much: the w5 final ran on an UNTRACKED stale rbcb09 suite (no groundingFiles on disk), which understated assert and
  sent wave 6 chasing a 0.7-case cloud gap; plus plan headers left at [0/4] after the work landed (103), so later orchs re-surveyed it.
- Never again: bench on a suite dir that is not a pinned git sha with its inputs checked; and never close a phase without
  flipping its checkboxes in the same commit as the result doc.

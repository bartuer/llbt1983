#!/usr/bin/env python3
"""plan-audit.py — verify an Org plan doc against ITSELF.  stdlib only.

WHY THIS IS PYTHON AND NOT A SHELL SCRIPT
It began as plan-audit.sh: 91 lines of shell of which 43 were one embedded
`python3` heredoc, against ~10 lines of real shell work.  That is the exact
"Python program wearing a shell costume" the repo's bin/ rule names, and it
cost a real bug — the wrapper reported the PIPE's exit status, so a drifting
plan doc returned rc=0 and read as clean.  Parsing structured text and doing
arithmetic on it is Python's job; there was never a binary to wrap.

WHY IT EXISTS AND `grep -c` DOES NOT DO IT
A plan doc's group counter `[d/t]` is written by hand and read by every later
session as if it were true.  Three DIFFERENT corruptions have happened here,
none of which a human eye or a single grep catches:

  1. SILENT DELETION  — a commit removed item 9.17 while its message claimed
     "no content was lost"; it verified against a baseline PREDATING the item.
  2. MISFILED ITEM    — items 9.20/9.21 were physically written INSIDE Phase
     10's span while being counted in Phase 9, so BOTH counters were wrong
     and each looked locally plausible.
  3. STALE COUNTER    — an item flipped [ ]->[X] without the header moving.

All three are the same class: the doc disagreeing with itself.  This
recomputes every counter from the items, so a counter is MEASURED rather than
asserted (R-MEASURE).

Usage:
    plan-audit.py [PLAN.org.txt ...]     # default: every *.org.txt beside it

Exit: 0 all counters reconcile · 1 drift or misfiled item · 2 bad args
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

HEAD_RE = re.compile(
    r'^\* (TODO|DONE|ABORT|HALT) (.*?)(?:\s*\[(\d+)/(\d+)\])?(?:\s*DONE)?$')
ITEM_RE = re.compile(r'^  - \[(.)\] ')
NUM_RE = re.compile(r'^  - \[.\] (\d+)\.')


def audit(path: Path) -> int:
    lines = path.read_text(encoding='utf-8').split('\n')
    heads = [i for i, l in enumerate(lines) if l.startswith('* ')]
    heads.append(len(lines))
    rc = 0
    print(f"\n=== {path}")
    for a, b in zip(heads, heads[1:]):
        m = HEAD_RE.match(lines[a])
        if not m:
            continue
        state, title, dec_d, dec_t = m.groups()
        body = lines[a + 1:b]
        items = [l for l in body if ITEM_RE.match(l)]
        done = [l for l in items if l.startswith('  - [X] ')]

        gm = re.search(r'Phase\s+(\d+)', title)
        gnum = gm.group(1) if gm else None

        problems: list[str] = []
        if dec_d is not None and (int(dec_d) != len(done)
                                  or int(dec_t) != len(items)):
            problems.append(
                f"COUNTER declared [{dec_d}/{dec_t}] real [{len(done)}/{len(items)}]")

        if gnum is not None:
            for l in items:
                im = NUM_RE.match(l)
                if im and im.group(1) != gnum:
                    problems.append(
                        f"MISFILED item {im.group(1)}.x under Phase {gnum}: "
                        f"{l.strip()[:60]}")

        tag = "ok   " if not problems else "DRIFT"
        cnt = f"[{len(done)}/{len(items)}]" if dec_d is not None else "[--]"
        print(f"  {tag} {cnt:9} {state:5} {title[:46]}")
        for p in problems:
            print(f"        !! {p}")
            rc = 1
    return rc


def main(argv: list[str]) -> int:
    here = Path(__file__).resolve().parent
    if argv:
        files = [Path(a) for a in argv]
        for f in files:
            if not f.is_file():
                print(f"plan-audit: no such file: {f}", file=sys.stderr)
                return 2
    else:
        files = sorted(here.glob('*.org.txt'))
    if not files:
        print("plan-audit: no plan docs found", file=sys.stderr)
        return 2
    # Audit EVERY file before returning: a non-zero from doc 1 must not hide
    # doc 2's state.  Report all, then fail once.
    return max(audit(f) for f in files)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

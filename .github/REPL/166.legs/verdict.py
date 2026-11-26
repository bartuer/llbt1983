#!/usr/bin/env python3
"""166 E.1: verdict.txt from askbench-eval dshc57 ledgers + agent_wall.py rows.  usage: verdict.py WALL_DIR"""
import glob, json, os, statistics as S, sys
H = os.path.dirname(os.path.abspath(__file__))
SUB = {('S5/' + c['id']): ('old30' if c['in162'] else 'new27') for c in json.load(open(f'{H}/subset.json'))['cases']}
GPT = {'old30': 2.2, 'new27': 2.7, 'all': 2.4}   # Chi gpt61-sol mean xlsx_js calls (plan 166 Context)
led, wall = {}, {}
for arm in ('H-MGF4', 'ctl'):
    for f in glob.glob(f'/workspace/askbench-eval/dshc.dshc57.{arm}.off.r[12]/shard.*/ledger.jsonl'):
        for r in map(json.loads, open(f)):
            led[(arm, r['iter'].rsplit('.', 1)[1], r['case'])] = r
for f in glob.glob(sys.argv[1] + '/*.jsonl'):
    for r in map(json.loads, open(f)):
        k = (r['arm'], r['rn'], r['case'])
        if k in led and (k not in wall or r['mt'] > wall[k][0]): wall[k] = (r['mt'], r['wall'])
XB = {k[2] for k, r in led.items() if r['box'] == 'CPC-bazho-O8YT8'}   # cj03: one aserver conversation per shard (166/E)
def m(arm, sp, x=False):
    ks = [k for k in led if k[0] == arm and (sp == 'all' or SUB[k[2]] == sp) and not (x and k[2] in XB)]
    w = [wall[k][1] for k in ks if k in wall]
    return 100 * sum(led[k]['verdict'] == 'PASS' for k in ks) / len(ks), sum(led[k]['calls'] or 0 for k in ks) / len(ks), S.mean(w), len(ks), len(w)
L = []
for sp in ('old30', 'new27', 'all'):
    cp, cc, cw, _, _ = m('ctl', sp)
    for arm in ('H-MGF4', 'ctl'):
        p, c, w, n, nw = m(arm, sp)
        L.append(f'ARM {arm} {sp} pass={p:.1f}% calls={c:.1f}/case wall={w:.0f}s dcalls={100*(c-cc)/cc:+.0f}% '
                 f'dpass={p-cp:+.1f}pt vs ctl; gpt={GPT[sp]} (n={n} runs, wall n={nw})')
p, c, _, _, _ = m('H-MGF4', 'new27'); cp, cc, _, _, _ = m('ctl', 'new27')
dc, dp = 100 * (c - cc) / cc, p - cp
L.append(f'{"LEVER" if dc <= -40 and dp >= -3 else "NULL"} new27: H-MGF4 dcalls={dc:+.0f}% (need <=-40%) dpass={dp:+.1f}pt (need >=-3pt) vs ctl; '
         f'calls {c:.1f} vs gpt {GPT["new27"]}/case')
p, c, _, _, _ = m('H-MGF4', 'new27', True); cp, cc, _, _, _ = m('ctl', 'new27', True)
L.append(f'# sensitivity: drop the {len(XB)} cj03 cases (H-MGF4 shared one aserver conversation per shard there) from BOTH arms: '
         f'new27 H-MGF4 pass={p:.1f}% calls={c:.1f} vs ctl pass={cp:.1f}% calls={cc:.1f} -> dcalls={100*(c-cc)/cc:+.0f}% dpass={p-cp:+.1f}pt; '
         'wall = last queryId span of the aserver trace (setup/grade excluded)')
print('\n'.join(L))

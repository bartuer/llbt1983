#!/usr/bin/env python3
"""163 Phase A -- extract the MGF4r2 office.js prompt from one L-server request.

Source: an OpenAI chat body logged by L-server on cj05 during the
dshc.dshc30.H-MGF4r2.off.r2 run (window 20:59:19Z..21:18Z, 2026-11-11).
Writes next to this file:
  ojs.system.md      messages[0].content verbatim
  xlsx_js.tool.json  {name, description, input_schema} of the one ojs tool
If the source is not on this box it is fetched from cj05 over ssh (read-only).
Usage: extract.py [SRC_JSON]
"""
import json, os, subprocess, sys
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = '/workspace/L-server/2026-11-11T21-04-38-879Z_424e0619.json'
SRC_BOX = 'cj05'
TOOL = 'mcp__xlsx_js__excel_interact_document'
WIN = ('2026-11-11T20:59:19Z', '2026-11-11T21:18:00Z')   # MGF4r2 off.r2 run window
FLIGHT_HDR = '### Minimize tool calls'   # rendered by OfficeAgent.Excel.EnableMinimizeToolCalls
EXPECT = {'system': 57572, 'description': 10602, 'program': 35873}   # measured 2026-11-12, cj05


def load(src):
    if not os.path.exists(src):
        cache = os.path.join('/tmp', '163.' + os.path.basename(src))
        if not os.path.exists(cache):
            subprocess.run(['scp', '-q', f'{SRC_BOX}:{src}', cache], check=True, timeout=60)
        src = cache
    with open(src) as f:
        return src, json.load(f)


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else SRC
    path, body = load(src)
    msgs, tools = body['messages'], body['tools']
    assert msgs[0]['role'] == 'system' and isinstance(msgs[0]['content'], str)
    system = msgs[0]['content']

    hits = [t for t in tools if t.get('function', {}).get('name') == TOOL]
    assert len(hits) == 1, f'{TOOL}: {len(hits)} matches in {len(tools)} tools'
    fn = hits[0]['function']
    params = fn['parameters']
    assert list(params['properties']) == ['program'], params['properties'].keys()

    # provenance: request time inside the MGF4r2 window + flight text present
    ts = datetime.strptime(os.path.basename(src)[:23], '%Y-%m-%dT%H-%M-%S-%f').replace(tzinfo=timezone.utc)
    lo, hi = (datetime.strptime(w, '%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=timezone.utc) for w in WIN)
    assert lo <= ts <= hi, f'{ts} outside MGF4r2 window {WIN}'
    assert FLIGHT_HDR in system, 'MinimizeToolCalls flight text missing'
    assert body.get('reasoning_effort') == 'high', body.get('reasoning_effort')

    with open(os.path.join(HERE, 'ojs.system.md'), 'w') as f:
        f.write(system)
    tool = {'name': TOOL, 'server': 'xlsx_js', 'tool': 'excel_interact_document',
            'description': fn['description'], 'input_schema': params}
    with open(os.path.join(HERE, 'xlsx_js.tool.json'), 'w') as f:
        json.dump(tool, f, indent=1, ensure_ascii=False)
        f.write('\n')

    got = {'system': len(system), 'description': len(fn['description']),
           'program': len(json.dumps(params['properties']['program']))}   # serialized schema, as the spec counts it
    print(f'src={path} ts={ts:%Y-%m-%dT%H:%M:%SZ} tools={len(tools)} ojs_tool=1 flight=MinimizeToolCalls')
    for k, n in got.items():
        ok = abs(n - EXPECT[k]) <= EXPECT[k] * 0.01
        print(f'{k:12s} {n:6d} chars ({n/1000:.1f}k) {"OK" if ok else "OFF"}')
        assert ok, f'{k} {n} vs {EXPECT[k]} +-1%'


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""164 A: extract a DSFEval zip next to itself (or --dest), skipping agent .claude dirs."""
import os, sys, zipfile, shutil
a = sys.argv[1:]
dest = a[a.index('--dest') + 1] if '--dest' in a else None
for zp in [x for x in a if x.endswith('.zip')]:
    d = dest or os.path.dirname(os.path.abspath(zp))
    n = sk = 0
    with zipfile.ZipFile(zp) as z:
        for i in z.infolist():
            if '/agent-conversation/.claude/' in i.filename:
                sk += 1; continue
            out = os.path.join(d, i.filename)
            if i.is_dir():
                os.makedirs(out, exist_ok=True); continue
            if os.path.isfile(out) and os.path.getsize(out) == i.file_size:
                n += 1; continue
            os.makedirs(os.path.dirname(out), exist_ok=True)
            with z.open(i) as s, open(out, 'wb') as f:
                shutil.copyfileobj(s, f)
            n += 1
    print(f"{os.path.basename(zp)[:-4]} files={n} skipped={sk}", flush=True)

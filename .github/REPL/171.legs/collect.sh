#!/usr/bin/env bash
# 171.legs/collect.sh BOX PB MODEL -> TSV rows: pb arm case turn intent pass wall_s lane verdict answer_head
# Reads the field container's run log /tmp/pb171-PB-MODEL.log (the playbook TSV) and the case's runs/*/rec.json.
BOX=$1 PB=$2 MODEL=$3
ssh "${BOX}wsl" "docker exec -i officeagent-on python3 - $PB $MODEL" <<'PY'
import json, re, sys, glob, os
pb, model = sys.argv[1], sys.argv[2]
log = open(f"/tmp/pb171-{pb}-{model}.log", errors="ignore").read()
rows = [l.split("\t") for l in log.splitlines() if re.match(r"^T\d+\t", l)]
case = (re.findall(r"/workspace/explore/(c[0-9a-f]{4})", log) or ["?"])[0]
runs = sorted(glob.glob(f"/workspace/explore/{case}/runs/*"))
for i, r in enumerate(rows):
    rec = json.load(open(runs[i] + "/rec.json")) if i < len(runs) and os.path.exists(runs[i] + "/rec.json") else {}
    a = open(runs[i] + "/answer.md").read() if i < len(runs) and os.path.exists(runs[i] + "/answer.md") else ""
    head = re.sub(r"\s+", " ", re.sub(r"[*`#|]", "", a))[:140]
    print("\t".join([pb, model, case, r[0], r[1], r[3], r[2], str(rec.get("lane")), str(rec.get("verdict")), head]))
PY

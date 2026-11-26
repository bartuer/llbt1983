#!/usr/bin/env python3
"""146 B.1: census existing local case traces, joined to their ledger verdicts."""
import json
import re
import socket
from pathlib import Path


root = Path("/workspace/askbench-eval")
host = socket.gethostname()
cohorts = [
    *[f"rbcb09.w6final.onx.r{i}" for i in (1, 2, 3)],
    "rbcb09.w7z3.onx.r1",
    "rbcb09.w7zf.onx.r1",
    *sorted(p.name for p in root.glob("hc3b.*") if p.is_dir()),
]
marker = re.compile(r"prg-ask (num-twin|twin): [^\r\n]+")
for cohort in cohorts:
    rows = {}
    for ledger in sorted((root / cohort).glob("shard.*/ledger.jsonl")):
        for line in ledger.read_text().splitlines():
            row = json.loads(line)
            if row.get("box") == host:
                rows[row["case"], row.get("q", "q1")] = row
    for row in rows.values():
        run = row.get("run", "").split("@")[0]
        repeat = cohort.rsplit(".", 1)[-1]
        arm = row.get("arm", "onx")
        trace_root = Path(run) / repeat / arm / "traces"
        case = row["case"].replace("/", "__")
        traces = sorted(trace_root.glob(f"{case}-*/aserver/*/events.jsonl"))
        hits = []
        asks = 0
        outputs = 0
        for trace in traces:
            for number, line in enumerate(trace.read_text().splitlines(), 1):
                event = json.loads(line)
                if event.get("type") != "tool.execution_complete":
                    continue
                content = event.get("data", {}).get("result", {}).get("content", "")
                if not isinstance(content, str):
                    continue
                outputs += 1
                if "prg-ask stage:" in content or "prg ask: answer.json" in content:
                    asks += 1
                for match in marker.finditer(content):
                    hits.append({
                        "kind": match[1], "marker": match[0],
                        "trace": str(trace), "line": number,
                        "tool": event.get("data", {}).get("toolCallId"),
                    })
        print(json.dumps({
            "host": host, "iter": cohort, "case": row["case"],
            "q": row.get("q", "q1"), "verdict": row["verdict"],
            "run": run, "traces": len(traces), "outputs": outputs,
            "asks": asks, "hits": hits,
        }, separators=(",", ":")))

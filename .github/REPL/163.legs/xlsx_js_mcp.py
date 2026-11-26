#!/usr/bin/env python3
"""163 B: stdio MCP server `xlsx_js` -> wwwrootsdx adapter.

One tool, excel_interact_document(program), with the name/description/schema
of the MGF4r2 request (xlsx_js.tool.json, Phase A).  Each call runs the program
through the adapter's execute_script on ONE Excel session opened at startup
from env WB, so dsh sees the tool name mcp__xlsx_js__excel_interact_document.

env:
  WB    workbook to open (required; WSL path, adapter copies it)
  OUT   on exit, save the open workbook here (optional)
  LOG   jsonl, one row per call: ts, ok, ms, chars, err (optional)
  WSERVER_MCP / WSERVER_STAGE  as in ssg-sim wserver_leg.py

Wire: newline-delimited JSON-RPC 2.0 (MCP stdio).  The adapter result is
returned as its JSON text unchanged (success/result/stdout/error); a failed
script (success:false) or an adapter error is returned with isError:true.
Stdlib only, plus a read-only import of wserver_leg (Mcp, start_session,
save_final, wait_card_clear).
"""
from __future__ import annotations

import json
import os
import shutil
import signal
import sys
import threading
import time
import uuid
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
sys.path.insert(0, os.environ.get(
    "SSG_SIM_DIR", "/workspace/ssg_agent/.github/skills/ssg-sim"))
import wserver_leg as wl  # noqa: E402  (read-only reuse, never edited here)

TOOL = json.loads((HERE / "xlsx_js.tool.json").read_text())
PROTO = "2025-06-18"


def log(msg: str) -> None:
    print(f"[xlsx_js_mcp] {msg}", file=sys.stderr, flush=True)


def wrap(program: str) -> str:
    """The OA tool runs a program body (top-level await, `return x`); the
    adapter evaluates an expression -> an async IIFE around the body."""
    return "(async () => {\n" + program + "\n})()"


class Excel:
    """The one adapter session, opened in the background at startup so the
    MCP initialize handshake is not held up by Excel's ~12 s start."""

    def __init__(self, wb: str):
        self.lock = threading.Lock()
        self.ready = threading.Event()
        self.m: wl.Mcp | None = None
        self.sid: str | None = None
        self.err: str | None = None
        self.staged: Path | None = None
        self.wb = wb
        self.started = False

    def start(self) -> None:
        """163 E: open on the first tools/call, not at spawn -- dsh spawns the
        server twice per case and SIGKILLs one, so an eager open leaked one
        Excel session per case and filled the wserver's 6-session cap."""
        if not self.started:
            self.started = True
            threading.Thread(target=self._open, args=(self.wb,), daemon=True).start()

    def _open(self, wb: str) -> None:
        try:
            stage = Path(os.environ.get("WSERVER_STAGE", wl.DEFAULT_STAGE))
            stage.mkdir(parents=True, exist_ok=True)
            src = Path(wb)
            self.staged = stage / f"xjs-{uuid.uuid4().hex[:8]}{src.suffix or '.xlsx'}"
            shutil.copyfile(src, self.staged)
            self.m = wl.Mcp(wl.adapter_cmd())
            rec: dict[str, Any] = {"case": src.stem, "name": "163 xlsx_js"}
            self.sid = wl.start_session(self.m, self.staged, rec)
            card: dict[str, Any] = {}
            wl.wait_card_clear(self.m, self.sid, None, card)
            if card.get("infra") == "signin_card":
                raise RuntimeError("signin card did not clear")
            log(f"session {self.sid} on {src}")
        except Exception as e:  # noqa: BLE001 -- reported on every call
            self.err = f"start_session failed: {type(e).__name__}: {e}"[:500]
            log(self.err)
        finally:
            self.ready.set()

    def run(self, program: str) -> tuple[bool, str]:
        self.start()
        self.ready.wait()
        if self.err or not self.m or not self.sid:
            return False, json.dumps({"success": False, "error": self.err})
        with self.lock:
            try:
                r = self.m.call("execute_script", sessionId=self.sid,
                                script=wrap(program)) or {}
            except Exception as e:  # noqa: BLE001 -- adapter error -> isError
                return False, json.dumps({"success": False,
                                          "error": f"{type(e).__name__}: {e}"})
            # 163 D: dsh's MCP close() is stdin-EOF 2 s -> SIGTERM 2 s -> SIGKILL,
            # too short for the adapter save at exit -> save OUT after each ok call
            out = os.environ.get("OUT")
            if out and r.get("success"):
                try:
                    wl.save_final(self.m, self.sid, Path(out))
                except Exception as e:  # noqa: BLE001 -- exit save still tried
                    log(f"save_final (per call) failed: {e}")
        r = {k: v for k, v in r.items() if k not in ("sessionId", "requestId")}
        return bool(r.get("success")), json.dumps(r, ensure_ascii=False)

    def close(self) -> None:
        if not self.started:
            return
        self.ready.wait(timeout=180)
        with self.lock:
            if self.m and self.sid:
                out = os.environ.get("OUT")
                if out:
                    try:
                        wl.save_final(self.m, self.sid, Path(out))
                        log(f"saved {out}")
                    except Exception as e:  # noqa: BLE001
                        log(f"save_final failed: {e}")
                try:
                    self.m.call("close_session", sessionId=self.sid)
                except Exception as e:  # noqa: BLE001
                    log(f"close_session failed: {e}")
            if self.m:
                self.m.close()
            if self.staged:
                self.staged.unlink(missing_ok=True)
            self.m = self.sid = None


def first_line(s: str) -> str:
    try:
        e = json.loads(s).get("error")
    except (ValueError, AttributeError):
        e = s
    return str(e or "").strip().splitlines()[0][:300] if e else ""


def log_row(ok: bool, ms: int, chars: int, text: str) -> None:
    path = os.environ.get("LOG")
    if not path:
        return
    row = {"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "ok": ok,
           "ms": ms, "chars": chars, "err": "" if ok else first_line(text)}
    with open(path, "a") as f:
        f.write(json.dumps(row) + "\n")


def tool_list() -> list[dict[str, Any]]:
    return [{"name": TOOL["tool"], "description": TOOL["description"],
             "inputSchema": TOOL["input_schema"]}]


def handle(xl: Excel, msg: dict[str, Any]) -> dict[str, Any] | None:
    method, mid = msg.get("method"), msg.get("id")
    if mid is None:
        return None  # notification (initialized, cancelled, ...)
    p = msg.get("params") or {}
    if method == "initialize":
        res: Any = {"protocolVersion": p.get("protocolVersion") or PROTO,
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": TOOL["server"], "version": "163.B"}}
    elif method == "ping":
        res = {}
    elif method == "tools/list":
        res = {"tools": tool_list()}
    elif method == "tools/call":
        if p.get("name") != TOOL["tool"]:
            return {"jsonrpc": "2.0", "id": mid,
                    "error": {"code": -32602, "message": f"unknown tool {p.get('name')}"}}
        program = str((p.get("arguments") or {}).get("program") or "")
        t = time.perf_counter()
        ok, text = xl.run(program) if program.strip() else \
            (False, json.dumps({"success": False, "error": "empty program"}))
        log_row(ok, int((time.perf_counter() - t) * 1000), len(program), text)
        res = {"content": [{"type": "text", "text": text}], "isError": not ok}
    else:
        return {"jsonrpc": "2.0", "id": mid,
                "error": {"code": -32601, "message": f"method not found: {method}"}}
    return {"jsonrpc": "2.0", "id": mid, "result": res}


def main() -> int:
    wb = os.environ.get("WB")
    if not wb or not Path(wb).is_file():
        log(f"env WB must name an existing workbook (got {wb!r})")
        return 2
    xl = Excel(wb)
    done = threading.Event()

    def stop(*_: Any) -> None:
        if not done.is_set():
            done.set()
            xl.close()
        os._exit(0)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            out: dict[str, Any] | None = {"jsonrpc": "2.0", "id": None,
                                          "error": {"code": -32700, "message": "parse error"}}
        else:
            out = handle(xl, msg)
        if out is not None:
            sys.stdout.write(json.dumps(out, ensure_ascii=False) + "\n")
            sys.stdout.flush()
    done.set()
    xl.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())

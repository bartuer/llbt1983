# "We need WebView2 installed" — it already is. The version is the problem.

Searched `eval/host` for an install path, as asked. There isn't one, and
that is correct rather than a gap.

## Office brings the runtime

`eval/host/infra/shell/start-excel-native-cdp.ps1:113` states the
precondition and why it is free:

> WebView2 Runtime installed (it ships with all M365 builds since 2107)

The only `MicrosoftEdgeWebView2Setup.exe` in the whole tree is
`install/build-recovery-bundle.ps1:193`, which **caches** an installer for
disaster recovery. It is not the provisioning path, and treating it as one
would be cargo-culting a backup into a setup step.

## Measured on C01 — present and healthy

    WV2_RUNTIME=153.0.4234.32
    WV2_TREES=153.0.4234.32,PlatformExperiencesHelper,SetupMetrics

So "we need WebView2 installed" is already satisfied. **Installing it
again would install 153 again and change nothing.**

## The actual defect is the version

WV2 **150.x and later**, in Office-embedded-webview mode, strips
`WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` from the browser command line. So
`--remote-debugging-port=9223` never reaches the loader, CDP :9223 is
dead, and every eval times out. C01 runs 153 — past that boundary.

The fix is a **downgrade-and-pin to 149.0.4022.98**, plus an auto-update
lockdown so the next Intune sync cannot undo it
(`install/pin-wv2-149.ps1`).

**The finish line is CDP :9223 answering from the pinned build** — not
"WebView2 installed". A box can have a perfectly healthy WV2 and be
useless for eval.

## The real blocker: where 149 comes from

`pin-wv2-149.ps1` extracts its tree from the offline installer in
EdgeUpdate's download cache. Measured on C01:

    EDGE_CACHE=153.0.4234.32
    HAS_149=no

Only 153 is cached; 149 has been garbage-collected. The script would exit
2 ("installer missing"). Its own remedy line: fetch from the CDN *"or copy
from another host"*.

## Another host already has it

helix:

    C:\WebView2Pinned\149.0.4022.98     661 MB, 412 files,
                                        msedgewebview2.exe present
    C:\WebView2Pinned\150.0.4078.48

The **extracted tree** exists — no CDN fetch, no PE-resource dump, no
nested-7z extraction needed. What remains is a 661 MB transfer, and the
route matters:

| route | measured rate | 661 MB |
|-------|---------------|--------|
| ssh relay | 124 KB/s | **91 min** |
| ADO LFS | 4.2 MB/s | 2.6 min |
| mesh (same subnet only) | ~50 MB/s | 0.2 min |

The relay is disqualified by measurement.

## The lesson

**"Install X" and "X is usable" are different claims**, and the gap
between them is where the real work lives. The question assumed absence;
the measurement found presence plus a version defect. Probing first —
three commands — changed the task from "find an installer" to "move 661 MB
of an already-extracted tree", which is a completely different problem
with a completely different answer.

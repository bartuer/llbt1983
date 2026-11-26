# Bringing the Copilot pane up on a fleet box — the link back to OfficeAgent

Asked 2026-09-11: *"in this repo REPL find the link back to OfficeAgent
oagent-mcp work, compare the implement/mechanism and bring our pane ASAP"*.

The link exists, the mechanism is fully documented, and the gap to a
working pane on C01/C02 is **four artifacts and one registry value** — no
new design, no human step.

## The link back

| our REPL | says | points at |
|---|---|---|
| plan 01 §7.1 | reads the two OfficeAgent plan trees; names the CURRENT one | `OfficeAgent/.github/REPL/45.sdxpane.org.txt` |
| plan 01 Phase 8 (ABORT) | "make oagent-mcp + wwwrootsdx run on a Dev Box" | the whole job |
| plan 01 §8.1 | the measured helix baseline a fresh box must match | Excel/WV2/pane/container |
| `fix.archive/wsl-provides-five-things.md` | the runtime topology, measured from inside the container | `:6011` bridge → ws → pane |

## The mechanism, as OfficeAgent implements it

**Route A** (plan-45, current — plan-29's transport is historic):

```
pane composer -> ws opened INSIDE the pane -> container ws://127.0.0.1:6010/ws
             -> api-server -> oj response -> executor
```

and the driving side, measured from inside `officeagent-dev`:

```
oagent-mcp --HTTP--> :6011 bridge --ws--> the pane --Office.js--> Excel
```

Both `:6010` and `:6011` are **in-container localhost**, which is why
`oagent-mcp` needs no host networking.

**The pane itself is selected by ONE env var.** From
`resolve-wwwroot.ts`:

```ts
const override = env.OAGENT_WWWROOT?.trim();
if (!override) return path.join(dirname, 'office-shim/wwwroot/');
```

`OAGENT_WWWROOT=…/wwwrootsdx` swaps the default shim pane for the real
Copilot-pane mirror. Every other per-instance property (http port, add-in
GUID, manifest path, CDP port, WebView2 user-data dir) is already
per-instance, so swapping only the wwwroot **keeps parallel sideloading
intact** — that is what makes ~6 concurrent Excel legs possible.

A bad override fails loudly on a missing `index.html`, deliberately:
`express.static()` on a bad path would serve 404s and surface later as an
unexplained pane timeout.

## The gap — measured, helix vs our boxes

| component | helix (works) | C01 / C02 | gap |
|---|---|---|---|
| `C:\OfficeAgent` | present | **ABSENT** | copy |
| `wwwrootsdx` pane | **311 files** | **ABSENT** | copy |
| `C:\WebView2Pinned` | `149.0.4022.98` | **ABSENT** | copy |
| WV2 policy stamp for `EXCEL.EXE` | → `149.0.4022.98` | **empty** | one HKLM value |
| Excel build | `16.0.20306.20002` | `16.0.20501.20002` | **drift — see below** |
| container + `:6010` | up | **up** (Phase 10) | none |

## Why WebView2 149 is not negotiable

From `pin-wv2-149.ps1`'s own header: WV2 **150.x strips
`WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS`** from the browser command line, so
`--remote-debugging-port` never reaches the loader → **CDP dead** → every
smoke times out. It is a *capability* pin, not a version preference.

Note the trap plan 01 §8.1 already records and got wrong once: the
**system** runtime being 150/152 does **not** mean the pin drifted. Excel
loads the *pinned* tree via the policy stamp. Both are true at once, and
reading only the system version inverts the conclusion.

## The Excel build difference is NOT the known-bad one

helix runs the pinned `16.0.20306.20002`; our boxes run
`16.0.20501.20002`. The hard rule is "**not 20301**" (deterministic crash,
12+ APPCRASH events) and "20306.20002 **or later**" — so 20501 satisfies
the rule as written. Treat it as **unverified-but-permitted**, not as a
blocker, and re-measure if a smoke fails.

## What to do, cheapest first

1. **Copy `C:\OfficeAgent` + `wwwrootsdx`** to the boxes. Bytes go over
   the **mesh** box-to-box (measured 212 s for the 4.2 GB OfficeAgent
   tree), not OneDrive — and `helix → box` must go via OneDrive once
   because helix is off-subnet.
2. **Copy `C:\WebView2Pinned\149.0.4022.98`** the same way. This is
   exactly the artifact copy item **9.2** predicted and deferred.
3. **Write the policy stamp** —
   `HKLM\SOFTWARE\Policies\Microsoft\Edge\WebView2\BrowserExecutableFolder`
   value `EXCEL.EXE`. Machine-wide (R-MULTIUSER), and one
   `Remove-ItemProperty` to undo.
4. **Set `OAGENT_WWWROOT`** to the `wwwrootsdx` path when launching the
   add-in manager.
5. **Assert on CDP, not on files** — a pane that is present but whose CDP
   port is dead is the failure this pin exists to prevent.

## Rule

**The pane is a copy job, not a build job.** Everything needed already
exists and is measured on helix; the fleet boxes differ by four artifacts
and one registry value. The only genuine *decision* is the Excel build
delta, and the plan's own rule already permits it.

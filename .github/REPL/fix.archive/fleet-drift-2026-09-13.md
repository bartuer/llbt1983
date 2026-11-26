# Fleet drift, 2026-09-13 — what nine recipes found in one pass

Measured with `fleet_ssh` recipes against c01-c04. Recorded because the
split is **not random**: c01/c02 and c03/c04 are two distinct
generations, and every column below falls the same way.

## The split

| probe | c01 | c02 | c03 | c04 |
|---|---|---|---|---|
| node | v24.20.0 | v24.20.0 | **v24.21.0** | **v24.21.0** |
| GHCP CLI | 1.0.84-2 | 1.0.84-2 | **1.0.83** | **1.0.83** |
| officeagent image | 1 | 1 | **0** | **0** |
| dotnet | – | **10.0.112** | – | – |
| listeners | 8 ports | 8 ports | **4 ports** | **4 ports** |
| docker footprint | 22.6 GB | 22.97 GB | **5.4 GB** | **5.4 GB** |

c03/c04 are **provisioned but not harnessed**: they have the base
manifest, the runtime, lserver and :11434, and they are missing exactly
the eval stack — no officeagent image, no 5000/6010/6020/2222.

`harness` says the same thing in one table:

```
BOX  H1_CTR           H1_2222  H2_PANE  H3_EMACS  H3_GHCP
c01  officeagent-dev  2        9        y         NO
c02  officeagent-dev  2        9        y         NO
c03  -                0        0        -         -
c04  -                0        0        -         -
```

## Two things that are uniform, and one that is uniformly wrong

- `base` is **y across all 24 cells** — rg, jq, parallel, git, git-lfs,
  tmux. The bootstrap layer is genuinely even.
- `service` is green on all four: lserver pane non-empty, :11434 ok,
  mcp socket present, :47390 LISTEN. So c03/c04 are *alive*, just not
  carrying the harness.
- `H3_GHCP` is **NO on c01 and c02** — the two boxes that are otherwise
  complete. Uniform failure on the finished boxes is a different shape
  from the c03/c04 gap and should not be filed with it.
  **Re-checked independently** rather than trusted, because a uniform
  column is the shape a broken probe makes:

  ```
  BOX  CTR              INCONTAINER
  c01  officeagent-dev  MISSING
  c02  officeagent-dev  MISSING
  ```

  `command -v copilot` inside `officeagent-dev` really does find
  nothing, so the red is genuine. Note this is about the container's
  `PATH` — the HOST has GHCP CLI on all four boxes (`copilot` recipe
  returns a version everywhere), so "GHCP is installed" and "GHCP is
  reachable from the harness" are two different facts.

## Why the newer boxes have the OLDER copilot

c03/c04 run node **v24.21.0** (newer) but GHCP CLI **1.0.83** (older).
That inverts the usual "newer box = newer everything" assumption, so it
is worth stating: the CLI is pinned by whatever seeded the box, not by
the image date. Do not infer one version from another.

## The trap this pass exposed in the tooling itself

The `tmux` recipe reported `-` on every box while `lserver` had been
running for a day. tmux keys its server on the **user**, and the probe
asked root. A uniform answer is not a verdict — **4/4 identical is
exactly what a broken probe looks like**, and it is the second time this
repo has been bitten by that specific shape (the earlier one was an
`awk` quoting failure returning NONE on 4/4).

Check a suspicious uniform column against a single box by hand before
believing it.

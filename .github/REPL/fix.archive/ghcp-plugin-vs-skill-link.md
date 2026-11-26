# GHCP plugins vs our skill-link deploy: what a plugin would add

- **Date:** 2026-10-18 (c03, GHCP CLI 1.0.103, OA `@github/copilot-sdk` 1.0.7 + `@github/copilot` 1.0.73)
- **Question (user):** We deploy prg/purl/... by symlinking into `~/.copilot/skills` on every session tier,
  including the OA container. The flow is purl fetch -> prg ask (bin2md) -> ctxcore commits.
  What would a GHCP CLI **plugin** add in infra feasibility and simplicity?
- **Short answer:**
  - A plugin does **not** replace the symlink. Our symlink already gives the one thing that matters
    most here: a live, git-pinned skill on every tier.
  - It is worth adopting for **one** reason: to make **one versioned unit** of skills + cserver MCP +
    hooks, with `${PLUGIN_ROOT}` paths. Adopt it in a later step, not as a migration.
  - The highest-value piece is **hooks**, which make the step order of purl -> ask -> commit
    enforceable instead of prose.

## 1. Current design (measured)

| piece | how it ships today | where |
|---|---|---|
| general skills (`org_plan exec_plan kiss frontier prg purl room fleet_ssh`) | `bin/skills-link.sh`: `rm -rf` + `ln -sfn` into `~/.copilot/skills`, then asserts each link with `readlink -f` | called by `provision-wsl.sh`, `container-up.sh` and `core-install.sh` |
| ssg skills (`ssg-sim ssg-debug`) | same script, from `/workspace/ssg_agent/.github/skills` | same |
| cserver MCP | hand-written `~/.copilot/mcp-config.json` (`python3 /workspace/cluster/bin/cserver.py`) | separate from skills |
| prg in aserver | `CTXCORE_PRG_ASK='$HOME/.copilot/skills/prg/prg-ask.sh'` (OA `variants/layers/ctxcore.ts:30`); HOME=/root in container | relies on the same symlink |
| ctxcore | OA in-repo prompt skill `agents/excel-agent/src/prompts/1.0.0/skills/ctxcore/` (+ `ctxcore-officejs.js`), copied to `.claude/skills` and passed to the SDK via `skillDirectories` (`native-skills.ts`) | hot-synced by `scripts/ctxcore-hotsync.sh` (OA plan 53) |
| step order purl -> ask -> commit | prose in SKILL.md + ctxcore layer guidance ("never end your turn on a plan ... stop only after WRITE has run") | not enforced |

Properties that are good, and must be kept:
- **Live:** `git pull` in `/workspace/cluster` updates every session tier. In the container this
  works because `/workspace` is bind-mounted. The fleet pull puts the same sha on all 62 rows.
- **Pinned by repo sha:** bench `impl prg:<sha>` is exactly the cluster HEAD.
- **Zero install state** beyond one symlink per skill.

## 2. Measurement: does the "project replaces personal" scope trap still hold?

`skill-scope-project-replaces-personal.md` (MEASURED 2026-09-21, c05) says a cwd with a project
skills dir loads **none** of `~/.copilot/skills`. If that were still true, a plugin would
only be worth adopting if plugin skills survived it. Re-measured today:

- Installed a throwaway plugin `fleetplug` (local path) with one skill, `plugprobe`.
- Ran `copilot -p "list available_skills"` from two cwds, then uninstalled the plugin.

| cwd | skills listed | `prg` (OA project) | `purl` `room` `ssg-debug` (personal, not in OA) | `plugprobe` (plugin) |
|---|---|---|---|---|
| `/workspace/OfficeAgent` | 97 | yes | **yes** | **yes** |
| `/tmp` | 13 | yes (personal) | yes | yes |

Sessions: `da36a042` (OA) and `e858972c` (/tmp). `purl`, `room` and `ssg-debug` are not under OA
`.github/`, `.claude/` or `.agents/` (find returned nothing), so they came from personal scope.

**Finding:** on CLI 1.0.103, project, personal and plugin skills **merge**. The 09-21 exclusion
does not reproduce. The per-repo `OfficeAgent/.github/skills/fleet_ssh` symlink workaround is
no longer needed for this CLI version; old notes should be read with their CLI version in mind.
So "plugins fix the scope trap" is **not** an argument for adopting them, because nothing is
broken any more.

Also seen: a direct local-path install prints
`Direct plugin installs (repos, URLs, local paths) are deprecated. Only plugin@marketplace installs
will be supported`. So a real rollout needs a **marketplace**. A local-directory marketplace
in the cluster repo is fine; ADO hosting cannot use the GitHub `OWNER/REPO` shorthand.

## 3. What a plugin adds, mapped to our pain points

| plugin feature | today | gain | verdict |
|---|---|---|---|
| **one unit**: skills + `mcpServers` + hooks + agents + LSP in `plugin.json` | 3 separate mechanisms (skills-link, mcp-config.json, nothing for hooks) | cserver MCP ships with the skills; a new box takes 1 install instead of link + hand-edited json | **simplicity +** |
| **`${PLUGIN_ROOT}` / `${PLUGIN_DATA}`** expansion in MCP args, env, cwd | hardcoded `/workspace/cluster/...`, `$HOME/.copilot/skills/prg` | removes the class of bug behind Z2.1 (agent guessed `$HOME/.copilot/skills/ctxcore/ctxcore-officejs.js` -> MODULE_NOT_FOUND). `PLUGIN_DATA` is a sanctioned persistent dir for `~/.copilot/prg-cache`-style state | **robustness +**, but only for MCP/hook config; SKILL.md prose still needs a pinned path |
| **hooks** (sessionStart, preToolUse, postToolUse, postToolUseFailure, agentStop, subagentStop) | step order is prose only | see section 4: the flow becomes enforced. This is the one thing a skill **cannot** do | **biggest gain** |
| **extensions / tools** (a real `prg_ask` tool, not bash) | `bash prg-ask.sh DIR "q"` | typed args, no quoting death, a tool-level permission. But cserver MCP can already expose `prg_ask` as an MCP tool with no plugin | MCP gives the same; neutral |
| **agents** (custom agent with its own `mcp-servers`, tools, skills) | none | an `ask` sub-agent scoped to prg + bin2md tools, which keeps the main context small | nice-to-have |
| **versioning**: marketplace entry pins `sha`/`ref`; `plugin update`; `autoUpdate` | git HEAD of the cluster pull | a bench iter can pin the plugin sha exactly. We already get this from the repo sha | neutral |
| **enabledPlugins** in repo `.github/copilot/settings.json` | `skills-link.sh` per box | a repo can opt sessions in. The cloud agent reads only repo `enabledPlugins` | only matters if we use the cloud agent |
| **live edits** | symlink = live | installed copies are **frozen** in `~/.copilot/installed-plugins/`. Only a local-directory-marketplace path source loads from the real dir | **cost** if done wrong |

## 4. Hooks applied to the purl -> ask -> commit flow

The flow fails today in ways that SKILL.md prose cannot prevent: it ends the turn on a plan
message, skips WRITE, reads whole files instead of ASK, or `cat`s a large json. Hooks are
deterministic code at fixed points:

| step | hook | what it does |
|---|---|---|
| prerequisites | `sessionStart` (command) | check `bin2md`, `jq`, `sqlite3`, `prg-ask.sh`; inject `additionalContext` "bin2md v2 ok, D=..." or the missing tool. This removes a whole class of runs that fail on a missing tool mid-way |
| fetch | `postToolUse` on the purl tool or bash | record the fetched dir as `$D` in `${PLUGIN_DATA}/turn.json` |
| ask | `preToolUse` on `bash` | **deny** `cat`/`head` of a large `.json`/`.xlsx`, or a hand-written `sqlite3 ... SELECT` over the corpus. Return a reason that says "use prg-ask.sh" |
| ask result | `postToolUse` on `prg-ask.sh` | attach `ask dir`, intent, cell counts as context; save telemetry (this replaces later scraping of events.jsonl by `rootcausepath`) |
| failure | `postToolUseFailure` | one recovery hint (e.g. MODULE_NOT_FOUND -> the pinned `$SCRIPTS_DIR`) |
| commit | `agentStop` | **block** the stop when `commits.json` exists and no `ctxcore-officejs.js --answer` has run since. This forces the WRITE step, which is the "never end on a plan message" rule as code |

Limits:
- Hook commands have a 30 s default timeout.
- `http` hooks need https, or localhost with `COPILOT_HOOK_ALLOW_LOCALHOST=1`.
- `prompt`-type sessionStart fires only in new interactive sessions.

Hooks **do not need a plugin**: repo `.github/hooks/*.json` and user `~/.copilot/hooks` also
work. A plugin only bundles them with the skills they guard.

## 5. Feasibility per tier

| tier | runtime | plugin path | notes |
|---|---|---|---|
| WSL sessions (31 boxes) | GHCP CLI 1.0.103 | `copilot plugin marketplace add /workspace/cluster/.github/plugin` + `install fleet@cluster`, or settings `enabledPlugins` | path-source marketplace = live from the repo, so `git pull` still updates it |
| container interactive CLI (`officeagent-dev`) | same CLI, own `~/.copilot` (bind-mount `/root/.officeagent/copilot`) | same commands once; persists across container rebuild through the bind mount | one more install target, which `skills-link.sh` would call |
| **aserver excel-agent** (the OA runtime that runs ctxcore) | `@github/copilot-sdk` 1.0.7 in-process | **`SessionConfig.pluginDirectories?: string[]`** (SDK `dist/types.d.ts:1861-1875`): Open Plugins-format local dirs, "slot between project (cwd) sources and personal/home"; also `skillDirectories`, `hooks` (`onPreToolUse`, `onPostToolUse`, `onPostToolUseFailure`, `onSessionStart`...), `customAgents`, `mcpServers` | OA **already** uses SDK hooks in code (`excel-agent.ts:3183 onPreToolUse`, plan-mode hooks), so in aserver the ctxcore guard of section 4 belongs **in TypeScript**, not in a plugin's `hooks.json`. `pluginDirectories` could replace the `$HOME/.copilot/skills/prg` path dependence: pass `/workspace/cluster/.github/plugin/fleet` |

So **feasible on all three tiers**. In aserver it is an SDK option, not the CLI plugin
system, which means it is one code change in OA rather than an install.

## 6. Costs and risks

1. **Frozen copies.** `plugin install <path>` copies into `installed-plugins/`, so the plugin
   no longer updates on `git pull`. A bench then runs a different sha than the repo HEAD it
   reports, which breaks `impl prg:<sha>` in the ledgers. Mitigation: use only a local
   **directory marketplace with a path source** (loads live), or `--plugin-dir`.
2. **Deprecation churn.** Direct installs are already deprecated (warning above), and the format
   has two schemas (Agent Plugins 1.0 `$schema` vs legacy). We would chase the format.
3. **Install state per tier.** Plugin state lives in each `~/.copilot`, and WSL and the container
   differ. That is the same as the symlinks, but the state now has more parts (marketplace
   registry, installed list, settings.json).
4. **Startup-only loading** is unchanged (`skills-load-at-session-start.md`). A plugin does not
   give hot reload; `/restart` or a new session is still needed.
5. **No duplicate names.** If the plugin and `~/.copilot/skills` both carry `prg`, precedence
   decides which one loads. Remove the symlink when the plugin goes live, or
   `rootcausepath` will chase the wrong copy.
6. **aserver is not the CLI.** CLI `enabledPlugins` does nothing for the excel-agent. It needs
   `pluginDirectories` in OA code (a product-repo change and a flight).

## 7. Recommendation (KISS)

| step | do | size |
|---|---|---|
| 0 | **keep `skills-link.sh`** as the deploy. It is live, pinned and measured fleet-wide | 0 |
| 1 | drop the per-repo `OfficeAgent/.github/skills/fleet_ssh` symlink workaround after one more box confirms section 2 (CLI ≥ 1.0.103) | -1 link |
| 2 | add **hooks first, without a plugin**: `cluster/.github/hooks/ask-flow.json` (sessionStart prereq check + agentStop commit guard), linked like the skills. Measure on the bench (WRITE-skipped count before vs after) | ~40 lines |
| 3 | only if step 2 pays off: wrap skills + `cserver` MCP + hooks as `cluster/.github/plugin/fleet/plugin.json` in a **path-source directory marketplace** (live from the repo); `skills-link.sh` becomes `marketplace add` + `install` | ~1 file + script edit |
| 4 | aserver: replace `CTXCORE_PRG_ASK='$HOME/.copilot/skills/prg/...'` with a `pluginDirectories` / `skillDirectories` entry, and put the commit guard in the existing `onPreToolUse`/agent-stop path | OA plan item |

Sketch for step 3 (legacy format; paths relative to the plugin dir):

```json
// .github/plugin/fleet/plugin.json
{ "name": "fleet", "version": "0.1.0",
  "skills": "skills/",                 // symlinks to ../../skills/{prg,purl,room,...}
  "hooks": "hooks.json",
  "mcpServers": { "cserver": { "command": "python3",
                  "args": ["${PLUGIN_ROOT}/../../../bin/cserver.py"] } } }
// .github/plugin/marketplace.json
{ "name": "cluster", "plugins": [ { "name": "fleet", "source": "./fleet" } ] }
```

Open questions (measure before step 3):
- Do symlinked skill dirs inside a plugin `skills/` resolve? Copy semantics may break them.
- Does a path-source marketplace really reload on `/restart` after a `git pull`? The docs say yes; measure it.
- In the container, can the plugin live under `/root/.officeagent/copilot` across a rebuild?

## 8. Discussion log (2026-10-18, c03 session): plugin vs skill, and why hooks

**Q: what is the difference between a GHCP CLI plugin and a skill?**
- A **skill** is one folder: `SKILL.md` (prose plus frontmatter) and scripts. The model reads it and chooses to follow it. It
  is loaded from project `.github/skills`, personal `~/.copilot/skills`, or a plugin.
- A **plugin** is a package (`plugin.json`). It can carry skills **and** `mcpServers`, hooks, custom agents and LSP config.
  It is installed or enabled through a marketplace or `enabledPlugins`, and has version/sha pinning and `${PLUGIN_ROOT}`/`${PLUGIN_DATA}`.
- So a skill is content and a plugin is a distribution unit. The two things only a plugin adds are **bundling** and
  **hooks**. Hooks also work without a plugin (section 4).

**Q: what extra does a plugin give that a skill lacks?** Section 3 has the full table. In short:
- hooks (enforced flow);
- MCP servers shipped with the skills;
- path variables that remove hardcoded `/workspace/cluster` and `$HOME/.copilot/skills/prg` paths;
- custom agents;
- marketplace versioning.

Everything else (live edits, startup-only loading, scope merge) is the same or worse (frozen installed copies).

**Q: what is the main benefit of a hook?**
- A hook is **code the CLI runs at a fixed point on every turn**, so a step is enforced instead of being prose the model can skip.
- The failures we see in the ask flow are of the "model skipped or reordered a step" kind:
  - ended on a plan message with no WRITE;
  - `cat` of a big json instead of ASK;
  - hand-written SQL instead of `prg-ask.sh`;
  - a guessed script path giving MODULE_NOT_FOUND.

  Prose in SKILL.md lowers the rate of these; a hook makes them impossible or self-correcting.

  | failure | hook | effect |
  |---|---|---|
  | turn ends before ctxcore WRITE | `agentStop` | block the stop; reason = "run ctxcore --answer" |
  | whole-file read / hand SQL | `preToolUse` (bash) | deny, with reason "use prg-ask.sh" |
  | missing bin2md/jq mid-run | `sessionStart` | prerequisite check, injected as context |
  | wrong script path | `postToolUseFailure` | one path hint |
  | later RCA scrapes events.jsonl | `postToolUse` | structured telemetry at the source |

- Side benefits:
  - 0 prompt tokens, since a hook is not prose in context;
  - no plugin needed (repo `.github/hooks/*.json` or `~/.copilot/hooks`);
  - aserver already has the same hook points in the SDK (`onPreToolUse` used at `excel-agent.ts:3183`).
- Limits:
  - 30 s default timeout;
  - a hook can only allow, deny or add context; it cannot rewrite the model's plan;
  - `agentStop` blocking needs a loop guard (max N re-prompts).

## 9. Measured: what hooks alone would save (h105, closed 2026-10-25: 0 preventable)

The user asked (2026-10-18): in `/workspace/askbench-eval`, how many **prose failures** (the model ignored or skipped
a SKILL.md rule) would be saved by **hooks only, no plugin**? The scope is h105 and its ancestors.
- **h105** = hc3b 44 + af03 42 + h19 19 (plan `126.h3b.af03.h19.h105.org.txt`; aug-7 = h20a7, 7 S5 cases inside h19).
- Run dirs present on c03: `hc3b.{r0,r0g,c118,c123,c125,c125b,smoke}*`, `af03.{r0,c1,c2,c2r2,c3,c3r2}*`, and the
  `115*`/`117 Y` aug-7 runs. h105 itself has no b0 run yet (126 D.1 open).
- Existing cause tables to classify against: EAEval `report/hc3b.c125b.causes.tsv` (spec 10, join, built, sql, grader,
  infra) and `report/af03.c3.causes.tsv`.
- Method:
  1. For every non-PASS case, read the aserver `events.jsonl` tool chain (`prg-leg.sh` / `jq/leg-chain.jq`).
  2. Tag each one hook-preventable (the class in the section 8 table, plus the hook that would fire) or not
     (grader, join/SQL logic, spec content, infra).
  3. Count per sub-eval.
- Output target: `askbench-eval/hook.h105/` (per-case tsv plus a summary), with the summary copied back here.

### Result (plan 129 A, 2026-10-25, c03)

46 non-PASS rows: hc3b c125bg (26), af03 c3g + c3r2g (9), h20a7 h119ss r1..r4 (11). 45 traces were pulled from
c00/c01/c02/c05/c06/c07 into `askbench-eval/hook.h105/traces/` (fetch.sh); collection-coverage_55 is an infra RETRY
with no trace.

| sub_eval | grader | infra | join/sql logic | spec | total | hook-preventable |
|----------|-------:|------:|---------------:|-----:|------:|-----------------:|
| hc3b     | 1 | 1 | 7  | 17 | 26 | 0 |
| af03     | 6 | 2 | 1  | 0  | 9  | 0 |
| h20a7    | 0 | 0 | 6  | 5  | 11 | 0 |
| TOTAL    | 7 | 3 | 14 | 22 | 46 | **0** |

Trace facts behind the 0:
- **write_skipped 0.** Every one of the 45 traces runs `ctxcore-officejs.js --apply`, and readback.applies = 1.
- **hand_sql 0.** No bash SQL ran outside ctxcore/prg-ask. The "raw SELECT *" in cc_34/71/139 came from ctxcore's own
  route ("direct" = spec/route gap), and a tool-name hook cannot see it.
- **whole_read 0.** Only cd12 r3 (7) and cd18 r4 (2) use `view`, and all of those are ranged (`view_range`). finbench_205's
  825 KB is a ctxcore JOIN result, not a file read.
- **bad_path / missing_tool 0.** The 9 failed tool calls are all Office.js script errors (load-before-read, `return`
  syntax, a table-move). The model fixed each one in the next call.
- Remaining causes are what hooks cannot touch: route/spec (direct, model-build), JOIN/GROUP BY logic, grader/gold,
  and infra.

Implication: the hook step adds **no accuracy** on h105 lineage failures. Any hook value is guard-rail
or latency only (it is not measured here), so plan 129 Z G1 must be re-set (hitl).

## 10. Bundle as plugin: what one unit buys over link + json + nothing (measured 2026-10-25, c03, CLI 1.0.103)

Today the fleet toolkit reaches a session through THREE unrelated mechanisms:
`bin/skills-link.sh` symlinks (skills), a hand-written `~/.copilot/mcp-config.json` (cserver),
and nothing at all for hooks/agents/commands. A plugin collapses these into ONE unit.

### Probe (throwaway `fleetb` plugin in a local-dir marketplace, removed afterwards)
| claim | result |
|---|---|
| path-source install copies nothing | PASS: CLI said "loaded live from /tmp/plugmkt/plugins/fleetb ... nothing was copied"; `plugin list --json` -> `source:"live"` |
| a skill dir that is a SYMLINK inside `skills/` loads | PASS: `zzprobe` (symlink -> /tmp/realskill/zzprobe) listed |
| an edit after install shows up with no `plugin update` (= `git pull` model) | PASS: the skill was swapped after install and the next `copilot -p` listed it |
| `${PLUGIN_ROOT}` expands for a stdio MCP server | PASS: `/tmp/fbx.root` = `/tmp/plugmkt/plugins/fleetb`; cserver came up as `fbx-community_*` (11 tools) |
| one toggle removes the whole bundle | PASS: `plugin disable` -> the next session had no zzprobe skill and no fbx server (only github-mcp-server, cserver) |
| fleet-auditable | `plugin list --json` -> `{name,marketplace,version,enabled,source,installedFrom}` |
| trap | a plugin skill named like a user skill (`kiss`) is shadowed silently; this is the same precedence trap as §2 |

So the "frozen copy" cost in §6 does NOT apply to a path-source marketplace: the plugin can live
inside the cluster checkout and stay `git pull`-live exactly like today's symlinks.

### Main benefit, ranked
1. **One atomic unit means no partial-deploy drift.** Today a box can have the skills linked but cserver missing (or the reverse,
   or a stale path in mcp-config.json), and each of the three provision paths (provision-wsl, container-up, core-install)
   must repeat both steps. With a bundle, `marketplace add <cluster>` + `install fleet@cluster` is one idempotent step.
2. **Portable paths.** `${PLUGIN_ROOT}` (MCP args/env/cwd, LSP, agent `mcp-servers`) replaces `/workspace/cluster/...`
   and `$HOME/.copilot/skills/prg/...` hardcoding, so the OA container (`/root/.officeagent/copilot`) and WSL use the same manifest.
   `${PLUGIN_DATA}` gives cserver a persistent writable dir for free.
3. **One toggle + one audit line per box.** `disable`/`enable` takes the whole toolkit in or out (A/B a bench leg with
   and without fleet skills) with no unlinking; `plugin list --json` + version is a cheap `fleet_ssh` readiness column.
4. **It is the only carrier for the pieces we can't ship today:** hooks (§4/§9), agents with their own scoped MCP,
   slash commands, rules, LSP. Skills+MCP alone don't need a plugin; the moment hooks land, they do.
5. **Policy reach.** A repo `.github/copilot/settings.json` `enabledPlugins` turns it on per repo, and org/MDM can pin it,
   which isn't possible with a symlink.
6. **Second consumer.** SDK `pluginDirectories` (copilot-sdk 1.0.7) lets aserver/ssg-sim load the SAME bundle instead
   of a parallel skill copy.

### What it does NOT buy
- No hot reload inside a running session (startup-only, same as today).
- No extra capability for skills or for cserver itself; prg/ask/purl behave identically.
- No version pinning in live mode: version = repo sha, as now. A frozen copy (`OWNER/REPO` install) pins but drifts.
- Name collisions with the existing `~/.copilot/skills` links: migrate by REMOVING the links, never by running both.

### Verdict
The benefit is operational (one unit, portable, toggleable, auditable) rather than functional. Today it is worth it only
as a thin `plugin.json` at the cluster root pointing at the existing `.github/skills` + cserver, installed from a
path-source marketplace. Ship it together with the first hook (§9), since that is the item a plugin uniquely carries.
Migration cost is about one manifest plus replacing `skills-link.sh` + the mcp-config edit in the 3 provision scripts.

## Sources

- docs.github.com Copilot CLI: "About CLI plugins", plugin reference, hooks reference (fetched 2026-10-18)
- `@github/copilot-sdk` 1.0.7 `dist/types.d.ts` (`skillDirectories`, `pluginDirectories`, hooks handlers)
- OA `agents/excel-agent/src/variants/layers/{ctxcore,native-skills}.ts`, `excel-agent.ts:3183`
- OA REPL `51.ctxcore.org.txt` (B3 prg path), `53.ctxcore.devloop.org.txt` (Z2.1)
- cluster `bin/skills-link.sh`; fix.archive `skill-scope-project-replaces-personal.md`,
  `skills-load-at-session-start.md`, `copilot-state-and-skill-scopes.md`, `prg.ask.sql.pipeline.md`

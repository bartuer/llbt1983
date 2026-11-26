# BYOK model capped at 128k -> compaction loop (opus-5-5, 2026-11-12)

## Symptom

An orch session stops making progress and keeps compacting. The checkpoint
count climbs fast: G6 (cj06) went 95 -> 364 in about 90 minutes, and G8/G9
showed the same pattern. In `events.jsonl`, every `session.compaction_start`
looks about the same:

| field                   | value       |
|-------------------------|-------------|
| `systemTokens`          | ~52.5k      |
| `toolDefinitionsTokens` | ~21k        |
| `conversationTokens`    | ~50-57k     |
| `tokenLimit`            | **128000**  |

`compaction_complete` reports a pre-compaction count of ~126k and a
post-compaction count of ~125k. That is no real reduction, so the next turn
compacts again. Each pass removes only 3 of the ~7 messages.

## Root cause

The CLI (1.0.109) resolves token limits in this order:
**env vars -> built-in model catalog -> defaults**
(see `topic:providers-env#model-configuration`).

`claude-opus-5-5` is served by our lserver through the BYOK `openai`
provider and is not in the CLI's catalog. The CLI warns "not in the
built-in catalog" and falls back to a 128k prompt limit. It ignores the
`context_window: 1000000` that lserver reports at `/v1/models`.

The fixed system prompt for the cluster repo is ~52k tokens (the large
`copilot-instructions.md` plus the skill catalog), and tool definitions add
~21k. That leaves less than 55k for the conversation. A few large
grep/ls tool results, such as listings of `/workspace/datasets/dshc`, fill
that space, and compaction can no longer free enough room.

Trimming skill events out of `events.jsonl` does **not** help, because it
does not reduce `systemTokens`.

## Fix

Set the limits in the environment the CLI starts from. For example, put
these in `~/.bashrc` next to the existing `COPILOT_PROVIDER_*` exports:

```bash
export COPILOT_PROVIDER_MAX_PROMPT_TOKENS=900000   # prompt + output must fit in 1M
export COPILOT_PROVIDER_MAX_OUTPUT_TOKENS=64000
```

Measured on cj06 with `copilot --model claude-opus-5-5 -p "say ok"`:

| launch env                  | `maxPromptTokens` in events.jsonl |
|-----------------------------|-----------------------------------|
| `~/.bashrc` only            | 128000                            |
| with the two exports above  | 900000 (output 64000)             |

A running CLI keeps the environment it started with. Relaunch it from a
fresh environment with the session_resume skill (`/tmp/resume.<sid>.sh`).
Sourcing `~/.bashrc` in its pane does nothing.

Verify:

```bash
grep -o '"maxPromptTokens":[0-9]*' ~/.copilot/session-state/<sid>/events.jsonl | tail -1
```

## Rescue a session already in the loop

1. Stop the CLI. Match on `copilot-linux-x64`, **not**
   `pgrep -f resume=<sid>`: run inside `ssh '...'`, that pattern also
   matches the ssh shell and kills it.
2. Back up `events.jsonl` and `checkpoints/` (`*.bak.<tag>.<ts>`).
3. Cut `events.jsonl` right after the `session.compaction_complete` of the
   last healthy checkpoint, i.e. the last one where `postCompactionTokens`
   is clearly below the limit (`head -n <line>`). Delete
   `checkpoints/NNN-*.md` for later checkpoints and drop their rows from
   `checkpoints/index.md`.
4. Relaunch with the token exports and `--resume=<sid>`. The prompt should
   name the restore checkpoint and tell the agent to write large listings
   to a file and show only a head or count.

Example: G6 (`cbffffd2-...`) was cut to checkpoint 89 (line 16771, from
19193). Backups are kept as `*.bak.g7.1794449442`.

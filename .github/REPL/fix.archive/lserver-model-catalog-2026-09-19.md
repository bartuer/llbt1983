# Which models `:11434` actually serves — and `gpt-56-sona` is not one

MEASURED 2026-09-19 on c02, `GET /v1/models` plus a real completion per id.

## The catalog

```
gpt-54-mini      dev-gpt56-sol    gpt-6-astra      mai-code-1-flash
claude-sonnet-4-5  claude-sonnet-4-6  claude-sonnet-5
claude-opus-4-5  claude-opus-4-6  claude-opus-4-7  claude-opus-4-8  claude-opus-5
```

## Tested by completion, not by presence in the list

| model | verdict |
|---|---|
| `gpt-55-reasoning` | **400 Unknown model** — deprecated, confirmed |
| `gpt-56-sona` | **400 Unknown model** — does not exist here |
| `dev-gpt56-sol` | 200, answered `42` |
| `mai-code-1-flash` | 200, answered `42`, ~1000 ms |

**`:11434` does NOT support `gpt-56-sona`.** The nearest real id is
`dev-gpt56-sol`. `mai-code-1-flash` also works and is the fast option.

## Where the dead id lives

`gpt-55-reasoning` appears **14 times in the container's `/agent/logs`**,
not in `wwwrootsdx`:

```
rg -o -i "gpt-5[0-9a-z.-]*" /workspace/wwwrootsdx/pane/*.js
    -> only display strings: "GPT-5.2", "GPT-5.4", "GPT-5"
```

So the deprecated id is coming from the **OfficeAgent api-server side**,
not from the pane. Changing `wwwrootsdx` would not fix it.

:trap: **`max_tokens` TOO LOW RETURNS `content: null` WITH `http=200`.**
At `max_tokens:16` `mai-code-1-flash` returned a null content and I read
it as a broken model. At 32 the same prompt returned `42` with
`finish_reason:stop`. A null content is a truncation artifact, not a
verdict on the model — re-test with more headroom before concluding.

:trap: **PRESENCE IN `/v1/models` IS NOT SUPPORT.** The catalog is static;
the only proof is a completion. This is the same rule plan 06 G1 already
records for lserver health — `/v1/models` answers green on a dead
upstream.

## Not yet done

The api-server still sends `gpt-55-reasoning`. Fixing it means finding
the config on the OfficeAgent side and choosing a replacement —
`dev-gpt56-sol` (closest to the requested `gpt-56-sona`) or
`mai-code-1-flash` (fast). Both are measured working.

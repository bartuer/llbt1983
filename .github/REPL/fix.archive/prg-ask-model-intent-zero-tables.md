# prg-ask with model intent picks 0 tables (plan 70/Z gap): two separate causes

## Symptom
In c10's Z bench run 2 (`ASK_BENCH_MODEL=1`), p50 was 2988 ms. Five xlsx cases came back with cells=0:
- soc-29-1031
- soc-29-2036
- soc-17-3011
- soc-19-1012
- soc-11-2032

## Cause 1: on WSL, the model path silently falls back to keywords
- `prg-llm.sh` defaults to `PRG_LLM_URL=http://host.docker.internal:11434`. That name resolves only inside containers.
- On cj10 WSL, prg-llm exits 3 ("proxy unreachable"). prg-ask then uses keyword intent without saying so, finishing in about 300 ms. So a "model" bench run on WSL is really a keyword run.
- The proxy is reachable at `http://127.0.0.1:11434`, where `/v1/models` answers.
- **Fix:** probe 127.0.0.1 first, then host.docker.internal. Also print `intent_src: model|keyword` in the answer, so a bench can tell which path ran.

## Cause 2 (the real 0-table bug): matching is case-sensitive
- `hits()` lowercases the column tokens (`toks`) but not the model's terms.
- With `PRG_LLM_URL=127.0.0.1`, the model returned exactly the right column names for soc-17-3011:
  `["TAG","OPER WT","CURB","CURB L","CURB W","TOTAL","Tenant 102"]`, task=compare.
  This took 3377 ms and picked **sql=0**.
- `hit("tag";"TAG")` is false. Multi-word terms ("OPER WT") never match a single-word token either.
- The keyword path lowercases the question first, which is why it never shows the bug.
- **Fix, a one-line change in prg-ask.sh step 1:** normalise the model's terms with `[.term[]|ascii_downcase|scan("[a-z0-9]+")|select(length>=3)]|unique`. Then add a bench check that model terms in upper case still pick a table.

## Cost
- About 2.5 s of the 3 s is the model call. Corpus and SQL take under 150 ms.
- Keep keyword intent as the default for speed. Use the model only when the keyword pick is empty.

## Sessions
- **Found by:** c10_267_bin2md-study (Z bench, fix.archive/prg+bin2md.bench.md).
- **Root-caused by:** cj10_68_B.
- **Fix owner:** a prg session (c12_267_prg-study knows prg-ask, or c03_267_R, who wrote it in 70/C). After the fix, re-sync the bin2md mirror (Z4).

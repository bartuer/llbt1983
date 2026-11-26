# askbench-eval: why one repo ranges from 184M to 60G across the fleet

MEASURED 2026-10-05 ~01:20Z with `fleet_ssh -b all`, running `du -sh /workspace/askbench-eval`.

## Short answer

The **git repo** is the same everywhere. The **directory** is not.
- `.git` is 21–24M on 30 of 31 boxes. cj09 is the exception at 45M.
- The tracked tree is about 161M and is the same on every box.
- 30 of 31 boxes are at the same HEAD, 56397ba. The outliers are c02, c05, c06 and helix. helix is at bff66bc because it was copied from c09 before c09 pulled.

So every box carries a baseline of about 184M, which is `.git` plus the tracked files. c14, c15, c16 and cj11 are at exactly that baseline because they have never run the benchmark.

Everything above 184M is **untracked run output** from benchmarks that ran on that box.

## Why: the whitelist `.gitignore` is the design (plan 75 D2)

```
# whitelist (plan 75 D2): only questions, gold, ledgers, sets, taxonomy are tracked.
# Run dirs (iter*/shard.*/<case>/<qid>/run.*) stay untracked on the box that ran them;
# a ledger row's `run` = path@box locates them.
```

Only `ledger.jsonl`, `meta.json`, `taxonomy.json`, `sets/` and `e1224/` questions/gold are tracked. Each `run.*` dir (transcripts, sql, answer.json, err logs) stays **on the box that ran it**, and the ledger points at it as `path@box`. A box's size is therefore a measure of **how much eval work it has hosted**. It does not measure repo drift.

## The breakdown (biggest two top-level dirs per box, excluding .git)

| box | size | top dirs |
|---|---|---|
| c14 c15 c16 cj11 | 184M | e1224=144M sets=4M (baseline, never ran) |
| cj02 cj03 | ~270M | e1224 + one small hc.agent.sol.2 |
| c00–c12, c17 | 1–5G | iter2, iter3, hc.* |
| c13 | 11G | iter1, iter1g, ~3.7G each |
| c10 | 24G | hc.dups.k3=5.3G, hc.dups.k1=4.6G |
| cj09 | 33G | **iter1=25.7G** |
| cj01 | 60G | **hc.agent.1.rg194=11G**, iter1=3.2G, ... |

## The two outliers have real bloat, and it is avoidable

1. **cj09, `answer.json` written twice and huge.** In `iter1` there are 470 `answer.json` files over 10M, totalling **19G**. Each run writes both `run.*/answer.json` and `run.*/ask/answer.json`, which are byte-identical copies of 56–115M each (e.g. `t3654v2/c3`: 115M). An answer that is tens of MB is a model dumping the whole result set into the answer. That is a bench finding in its own right, not just a disk cost.
2. **cj01: 18 copies of the `cluster` checkout inside run dirs, made by the harness and not by the agent.** Under `hc.agent.1.rg194/shard.1/<case>/c*/run.*/ask/` there are 18 `.git` dirs. Each is a byte copy of cj01's own `/workspace/cluster`: same reflog, HEAD 194ad63, `box-pull.lock`, and one copy carries 2.3G of LFS. All 18 were written in 08:38–08:41Z on 2026-10-04.
   - **Root cause:** `eval-run.sh` at 194ad63 ran `ADR=$(readlink -f "$AD")`. The source iter `hc.agent.1` has `ask_dir: null` (its `ask/` is 4K), so `AD=""`. **`readlink -f ""` prints the current directory and exits 0.** The agent arm runs from `cd "$GIT"` (= `/workspace/cluster`), so ADR became `/workspace/cluster`. The guard `case "$ADR" in ""|...` only skips an *empty* string, so it fell through to `cp -r /workspace/cluster/. "$RD/ask/"`. That happened once per question with a null ask_dir.
   - **Fixes:** f05aa7d checks `[ -n "$AD" ]` before readlink, and b78bed4 sets `ADR=""` on regrade. This commit also refuses any dir holding a `.git` on both copy sites, at lines 125 and 148.
   - **The trap:** `readlink -f ""` and `realpath ""` both resolve to the cwd. A guard that tests for an empty string *after* resolving the path can never fire.

## So: should they be the same?

- **The repo state (HEAD plus tracked files): yes.** Checking it is `git rev-parse HEAD`, plus `git status` being clean. Use that, not `du`.
- **`du` of the work dir: no, by design.** It is the sum of local, untracked run outputs, and those are the only copy of each transcript. **Do not "equalize" with rsync `--delete` or `git clean -fdx`**; that destroys the raw runs the ledgers point at.

## If disk becomes a problem (not done; needs an owner ruling)

- Dedupe `ask/answer.json` → `answer.json`, using a hardlink or dropping one copy in the harness. That alone saves about half of cj09's iter1 overhang.
- In the harness, delete any `ask/**/.git` (or `.git/lfs`) at run end, since a repo copy is not evidence. The 18 dirs are reclaimable with `rm -rf hc.agent.1.rg194/shard.*/*/*/run.*/ask/{.git,.github,bin,archive}`, but get the owner's OK first. That saves about 11G on cj01.
- Cap or truncate `answer.json` at the grader boundary; anything over a few MB is already a wrong answer.

## Probe used (reproducible)

```bash
fleet-ssh.sh -b all git='du -sh /workspace/askbench-eval/.git | cut -f1' \
  head='git -C /workspace/askbench-eval rev-parse --short HEAD' \
  top='cd /workspace/askbench-eval && du -s --exclude=.git * | sort -rn | head -n 2'
```

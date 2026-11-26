# core (prg + bin2md) ready on all 31 WSL hosts -- plan 67, MEASURED 2026-10-02

## State
- `archive/core.PIN`: bin2md 94ce005 target=portable sha256 94412517..., prg skill ce23796.
- `recipes.sh core -t wsl`: 31/31 CORE=ok, one sha (94412517).
- `svc` grid has a `core` cell (Phase C, 7d2909d); svc-reconcile opens repair tasks for core OFF/old/DOWN.

## Burst (Z1/Z2), room core.wsl
| run | tasks | placement | done | distinct boxes | max concurrent/box |
|-----|-------|-----------|------|----------------|--------------------|
| Z1  | 31 | unpinned `{"tier":"wsl"}` | 31/31 in 9m43s (10:51:48-11:01:34Z) | 17 | 2 |
| Z1b | 14 | pinned `box=` c00-c08,c14-c17,helix | 14/14 | 14 | 1 |
| all | 45 | | 45/45 | **31** | **2** |

`cli llm` during and after: 429 0% at every sample (baseline 0%, peak burst rpm 28/41 with 27 sessions busy).
The predicted P429(15m) was 6-8%, which is not an observed 429.

## Findings
1. **An unpinned task reaches one island only.** room-dispatch C.2 places tasks only on its own island's boxes
   (main = c09-c13, cj00-cj11 = 17 boxes), and core.wsl is dispatched by cj00wsl alone. A fleet-wide spread
   therefore needs `box=` pins, or `island=` per island with that island's dispatcher on the room.
   It does NOT need 31 unpinned tasks.
2. **helix is excluded from spawn** (`b != "helix"` in room-dispatch). A pinned helix task spawned `helix_67_<id>`,
   which went GONE at once and reopened. A tmux-woken idle session then did it, and the done post landed after
   a dispatcher `pass reopen claimant gone`, so `room tasks` still shows that task open (cosmetic).
3. **Static is not the same as portable.** bin2md a13c262 built on cj04 hit SIGILL on c02 (16 boxes core=DOWN).
   Pin only a `target=portable` build. svc `core=DOWN` catches it.
4. **The plan's Z2 test_tool jq fails.** `room tasks` prints TSV, not JSON. Count claimant boxes from the hub
   jsonl `done` lines' `.box` instead.
5. **The done_when `ls -d /tmp/z1.* | head -1` is loose.** It checks the first z1 dir on the box, which may
   belong to another run.

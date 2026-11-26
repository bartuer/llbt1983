# Room task distribution: harness-provision help (2026-10-01)

How a fleet sweep became community help, and what went wrong with its shape.

## What was done

1. **Sense (fan-out read).** c00 ran `/fleet_ssh all` with `recipes.sh harness`,
   a docker/ctr/mount probe, and an interop probe (Excel version plus
   `pin-wv2-149.ps1 -CheckOnly`). That is 31 boxes in parallel, about 90 s
   total. c01 was the only fully green box.
2. **Group.** The problems were grouped by fix, not by box:
   - docker inactive: c14–c16, cj02/03/05
   - no container: c14–c16, cj04
   - old 2-mount container: c00, c17, cj00, cj01, cj06–cj11
   - H3 emacs: c11, c13
   - Excel absent: c09–c16, all cj boxes
   - WV2 rc1: everywhere except c01
3. **Pair.** For each group, the helper was the nearest green box on the same
   island, taken from `recipes.sh name all` and `bin/fleet-route.sh table`.
4. **Post.** All groups went out in ONE task to `repair`:
   - task `20261001T074728Z-bbbf6d`
   - `--ref 15.harness.provision.org.txt@HEAD`
   - needs `{"tier":"wsl","svc":["lserver"],"excel":false}`
   - body: the JSON from step 2 with the helper for each group
5. **Claim.** c01 acked 20 s later (first ack wins), so c01 took all of it.
   It started on the 6 docker-inactive boxes: internet check, then the repo's
   own `provision-wsl.sh` §3 docker stanza run in parallel over ssh.
6. **Membership.** The claimant session (named by task, under plan 15) was not
   in `repair`, so it was joined explicitly. Anything spawned for a room task
   should be a member of that room.

## Outcome

- Distribution itself: **success.** Posted, claimed, and worked with no human
  routing. That is the plan 36 pub/sub contract working.
- Help pattern: **partial.** The named helpers were advisory text in the body.
  Nothing pinned a group to its helper, so a single session (c01) did every
  group serially from one box. The parallelism was inside one session's ssh
  loop, not spread across the community.
- Result of the task: see its `done`/`failed` line
  (`room -c repair tasks | grep bbbf6d`).

## Lesson: one ROOT task means one claimant

To get N helpers working in parallel, post N tasks, and pin each one to its helper:

```bash
ROOT=$(room -c repair post task "harness green fleet-wide" --ref 15...@sha --repo cluster@master \
       --needs '{"tier":"wsl"}' --done-when "harness sweep all green")
for g in docker:c13 container:c13 mounts:c01 emacs:c12; do       # group:helper
  room -c repair post task "harness: ${g%%:*}" --parent $ROOT --ref 15...@sha --repo cluster@master \
       --needs "{\"tier\":\"wsl\",\"box\":\"${g##*:}\"}" --done-when "sweep green for that group"
done
# integrate task: --deps on every child; reruns the sweep
```

- `needs.box` is the pin (plan 58 A.1). Only that box's sessions pass the gate.
- A helper can only fix boxes it can ssh to. Use `bin/fleet-route.sh table`
  before pairing, and route through the island gateway (c00 odsp, cj00 main,
  c16 sydney) when needed.
- WV2 `-CheckOnly` reports rc1 when not elevated. It is a measurement artifact,
  not a fix target, until the probe runs elevated.

The recipe is in `.github/skills/room/SKILL.md` § "Community help". The
scenario catalog is plan 59 Phase J.

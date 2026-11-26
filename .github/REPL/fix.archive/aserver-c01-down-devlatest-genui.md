# c01 aserver DOWN: devlatest image cannot run the fddb959 checkout (repair a38dfd, 2026-10-01)

Symptom: `recipes.sh svc -b c01` reported `aserver=DOWN`. The container was up (devlatest, "unhealthy", FailingStreak 64), but nothing was listening on :6010.

Cause: this is the trap that `aserver-tip-roll-720bb0.md` predicted. After the checkout rolled to fddb959, the api-server tmux re-ran dev-loop, and node died with `Cannot find module '@officeagent-skills/genui'` (required by ask-user-clarification-handler.js). `officeagent:devlatest` (2 weeks old) does not have that module. `officeagent:merge-93615ff` (plan 49 S.1 build) does have it, and 93615ff is an ancestor of fddb959.

Fix: `bin/container-up.sh` with no `IMAGE=` set now uses the newest local `officeagent:merge-*` image, and falls back to devlatest only if none exists.

Repair on c01:

    docker rm -f officeagent-dev && bin/container-up.sh     # IMAGE=dd1a212ec3ca, API healthy

Other boxes: the same failure hits any box whose checkout is at fddb959 and whose container restarts on devlatest. Run the same two commands on that box, provided `docker images officeagent` lists a merge-* tag. If it does not, build per OfficeAgent plan 49 S.1 first.

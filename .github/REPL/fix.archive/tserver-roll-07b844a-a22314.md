# tserver old:657a8f9/b2aa4b5 -> 07b844a fleet-wide (repair task a22314, 2026-10-17)

Cause: one release, no box faults. e290263 (106 J) rebuilt archive/tserver.tar.gz at 07b844a and bumped the
bench-manifest. Every box's /opt/fleet-token still ran the previous bundle until it was rolled.
The task text says want=b2aa4b5 because the sweep ran mid-roll; the expected value comes from archive RELEASE.json, which is 07b844a.

- **Diagnosis on cj01:** /opt/fleet-token/RELEASE.json was already 07b844a and the unit restarted at 18:02:10Z. It was rolled with
  `sudo bin/fleet-token-install.sh archive/tserver.tar.gz` (the same journal line is on cj04, from root@cj00 10.12.0.153).
- **Roll:** cj01/02/03/11 were done at 18:02Z, and c00-c07, c16, c17 and cj00-cj10 at 18:06-18:07Z, each as one install per box.
  I did not need to run a second roll.
- **Result:** `recipes.sh svc` shows 0 tserver problem rows on the reachable boxes, and done_when (cj01,cj02,cj03,cj11) is 0.
- **Not rolled:** c08-c15 and helix are `?` (dark, no logon; G.143). token-heal / provision will
  install archive 07b844a when they come back.

## Follow-up: repair task 20261017T185235Z-9f4ffc, 18:52Z (c09-c15 old:657a8f9)
- The same release as above. The dark boxes from G.143 came back and were swept before they converged.
- They healed without a second roll. Each box journal shows a local root `sudo bin/fleet-token-install.sh archive/tserver.tar.gz`
  (c09 18:54:40Z, c10-c15 18:55:10-12Z), and fleet-token restarted with /opt/fleet-token/RELEASE.json at 07b844a.
- **Verified 18:57Z:** `recipes.sh svc -b c09..c15` shows PROBLEM 0/7 and T 07b844a 7/7, and done_when is 0.
  helix is still dark and outside this task.

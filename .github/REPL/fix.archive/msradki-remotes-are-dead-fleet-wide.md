# Every `msradki` remote is unreachable — and `wwwrootsdx` has no other

MEASURED 2026-09-19 on c02, fleet-confirmed 5/5.

## The finding

I claimed in a prior summary that `wwwrootsdx` had "no remote configured".
**That was wrong** — it has one, on 5/5 boxes:

```
BOX  WSDX_REMOTE  CLUSTER_REMOTE
c01  msradki      msradki,origin
...  (identical 5/5)
```

The real fault is worse and quieter: **the `msradki` remote is configured
and unusable.**

```
git ls-remote msradki HEAD
remote: TF401019: The Git repository with name or identifier wwwrootsdx
        does not exist or you do not have permissions ...
fatal: repository 'https://dev.azure.com/MSRADKI/Excel/_git/wwwrootsdx/' not found
```

## It is NOT a missing repo, and NOT a wrong URL

Both were checked rather than assumed. Asking the ADO REST API with the
fleet token:

```
MSRADKI repos matching www/sdx   ->  wwwrootsdx
project=Excel  url=https://MSRADKI@dev.azure.com/MSRADKI/Excel/_git/wwwrootsdx
```

The repo **exists**, and the configured URL is **byte-correct** — same
org, same project, same name. `ardincubation` does not host it at all
(checked, zero matches), so there is no second home to point at.

## The control that localises it

The same helper and the same token, against the cluster repo:

```
git ls-remote origin  HEAD   ->  ab47054...  OK      (ardincubation)
git ls-remote msradki HEAD   ->  TF401019            (MSRADKI)
```

So it is not the credential helper, not the token, and not one repo:
**every MSRADKI remote fails, for every repo, on this identity.** The
cluster repo merely hides it, because `origin` (ardincubation) works and
nobody ever pushes its `msradki` remote.

`wwwrootsdx` has NO ardincubation remote, so it has no working remote at
all — which is why its two fixes from 2026-09-18 (`8a323a2`, `a4ed6e2`)
are still local-only.

## The token is fine — this is an ACCESS GRANT

```
aud   499b84ac-1321-427f-aa17-267ca6975798   (Azure DevOps)
appid 04b07795-8ddb-461a-bbee-02f9e1bf7b46
scp   user_impersonation
upn   bazhou@microsoft.com
```

A full-scope ADO token for the right user. The REST API accepts it and
lists the repo; git rejects it for the same org. That combination means
the identity can *enumerate* but not *clone/push* — an org-side
permission, which no amount of client configuration will fix.

:trap: **`TF401019` SAYS "does not exist OR you do not have
permissions" AND MEANS THE SECOND ONE HERE.** Read as "does not exist" it
sends you to re-derive the URL, which is already correct. The
disambiguator is the REST API: if it lists the repo, the URL is right and
the failure is access.

:trap: **A CONFIGURED REMOTE THAT 401s IS WORSE THAN NO REMOTE.** `git
remote -v` shows it, every sweep reports it as present, and the repo looks
backed up. It fails only at push time, which may be days after the commits
that needed saving.

:trap: **ONE WORKING REMOTE HIDES A BROKEN SIBLING.** `cluster` has both;
its `msradki` remote has presumably been dead this whole time and nothing
surfaced it, because `origin` answers every command that matters.

## What must change (two halves, R-REPEATABLE)

1. **The boxes** — `wwwrootsdx` needs a reachable remote. Either the
   MSRADKI grant is fixed for `bazhou@microsoft.com`, or the repo is
   mirrored to `ardincubation/Succinct` (which demonstrably works for
   this identity) and a second remote added.
2. **The provisioner** — stage 2 must *verify remotes are reachable*,
   not merely present. `git remote -v` is not a check;
   `git ls-remote <remote> HEAD` is. A repo whose only remote 401s should
   be a red cell, and today it is invisible.

This is a service-stage (plan 06) gap because it is exactly the class
that stage owns: a thing that looks provisioned and is not.

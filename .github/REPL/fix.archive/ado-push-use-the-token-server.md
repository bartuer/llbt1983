# Pushing to a gated ADO org: use the token server, not GCM

MEASURED 2026-09-21 on `CPC-bazho-ZLP0K` (c05 distro), pushing plan-48
commits to `office/ISS/OfficeAgent`.

**Supersedes `ado-credential-is-org-scoped.md`, whose conclusion was
WRONG.** That file read the `office` org as an identity gate needing a
human. It is not gated. The box mints an `office` token in ~2 s through
infrastructure this repo already owns; I had simply used the wrong
minter and then over-generalised a negative result. The observations in
that file are accurate — its *verdict* is what this one replaces.

## The answer, in full

```bash
cd /workspace/OfficeAgent
TOK=$(/workspace/cluster/bin/fleet-token.sh ado)
GIT_TERMINAL_PROMPT=0 git -c credential.helper= \
  -c http.extraheader="AUTHORIZATION: bearer $TOK" \
  push origin HEAD:<branch>
```

```
eb5bc3fb90..05c95cd905  HEAD -> dki_research/excel_agent_ghcp_container
```

Both `-c` flags are load-bearing:

- `credential.helper=` **resets the list**. The helper list runs IN
  ORDER, and the box's own `~/.gitconfig` points at GCM — without the
  reset, GCM runs FIRST, finds nothing, and blocks before the header is
  ever used.
- `http.extraheader` carries the bearer token, so no credential helper
  is consulted at all.

## Why GCM hangs and the token server does not

They are different identities on the same box:

| minter | identity | `office` token |
|---|---|---|
| GCM (`git-credential-manager.exe`) | Windows Credential Manager, **per-Windows-user**, via `/mnt/c` interop | blocks, then rc=124 |
| `fleet-token.sh` → :11435 | WAM broker owned by the box, `upn=bazhou@microsoft.com` | **2475 chars, rc=0** |

`GCM_INTERACTIVE=Never` is set in the session environment, so GCM may not
prompt; and on this distro `cmd.exe` is not even executable (`No such
file or directory`), so the Windows interop the helper depends on is
absent. It therefore cannot mint anything and cannot say so — it stalls.

The token server has no such dependency. It is a local HTTP service
(`systemctl is-active fleet-token` → active/enabled) holding a WAM
identity in memory.

## :trap: `len=0` FROM A HAND-ROLLED `credential fill` MEANS NOTHING

Four consecutive probes returned `len=0` — on c05, and on c01/c03 over
ssh — using `ado-auth.sh`'s local-mint idiom (`cd /mnt/c` + a built-up
`credential fill` + `2>/dev/null`). That reads as "the fleet lost its
credential."

It was the probe. The **control** is what exposed it: the same idiom
returned `len=0` for the `ardincubation` path too, on a box whose push to
that very repo had succeeded minutes earlier. `2>/dev/null` hides the
reason, and a detached `git -c` invocation does not carry the repo's own
config.

**A credential probe needs a known-good control in the same run, and its
stderr kept.** Four zeros with no control sent me to a wrong verdict and
into a write-up defending it.

## :trap: DO NOT CONCLUDE "GATED" FROM ONE MINTER FAILING

The deeper error: GCM failing proves GCM failed. It says nothing about
whether the *org* is reachable. Plan 01 item 9.3 had already made this
exact mistake in the other direction — filing `office` as "needs one
interactive consent" when helix could mint non-interactively all along
(`:*** THE_AUTH_GATE_IS_OPEN_2026-09-10, AND "ONE_HUMAN_CONSENT" WAS
NEVER_TRUE ***`). I reproduced the same class of error with a different
minter, one file later.

**Before declaring an identity wall, enumerate the minters this estate
owns** — `bin/fleet-token.sh` (:11435), `bin/ado-token.mjs`,
`bin/ado-auth.sh`'s ssh-to-helix arm — and try each. R-IDENTITY says the
agent holds no identity of its own; it does NOT say the box has none.

## Verify the push from the remote, not the push output

```bash
git -c credential.helper= -c http.extraheader="AUTHORIZATION: bearer $TOK" \
    ls-remote --heads origin '<branch>'
```

Compare that SHA to `git rev-parse HEAD`. A push that prints a happy
range and a remote that actually moved are two different claims.

## Blocked on ADO token? (rule 2026-10-02)

User: "if block by ADO token resolve it by tserver or use token in neibur tserver".

1. Local tserver first: `T=$(bin/fleet-token.sh ado)`; expect ~2.4k chars, rc=0.
2. Local :11435 down / empty → borrow from a neighbour's tserver over the
   existing ssh (never mount keys, never write the token to disk):
   `T=$(ssh <neighbour>wsl /workspace/cluster/bin/fleet-token.sh ado)`
3. Use it per-command only:
   `git -c credential.helper= -c http.extraheader="AUTHORIZATION: bearer $T" -c http.version=HTTP/1.1 push ...`
4. Report token length only. Fleet check 2026-10-02T03Z: 31/31 boxes rc=0 ~2.4k.

## 2026-10-02: no more manual `-c` flags -- scoped helper + neighbor fallback

User: *"if block by ADO token resolve it by tserver or use token in neibur tserver"*.

1. **Scoped helper, fleet-wide** (GCM stays for github etc.):
   ```bash
   git config --global --unset-all 'credential.https://dev.azure.com.helper'
   git config --global --add 'credential.https://dev.azure.com.helper' ''   # reset: GCM never runs for ADO
   git config --global --add 'credential.https://dev.azure.com.helper' /workspace/cluster/bin/git-credential-fleet
   ```
   Plain `git push`/`fetch` to dev.azure.com now uses the local tserver token.
   MEASURED c11: `git credential fill` -> username=fleet + token; `git ls-remote origin` ok.
2. **Neighbor tserver** -- `bin/fleet-token.sh` probe_base: after 127.0.0.1 and
   host.docker.internal, scans `~/.fleet/fleet-ips.json` box IPs (1 s each),
   first healthy `:11435/health` wins (stderr names it).  Explicit:
   `FLEET_TOKEN_URL=http://<ip>:11435`; disable: `FLEET_TOKEN_NO_NEIGHBOR=1`.
   MEASURED c11 with local blocked: `using neighbor http://10.12.0.153:11435` (cj00), len=2464.
   Reachability is per island (10.30 odsp boxes do not reach each other's
   :11435 from c11; cj* 10.12 do) -- the scan just takes whatever answers.

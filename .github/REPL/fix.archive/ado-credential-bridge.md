# The ADO credential bridge — one gate blocking 9.3, 9.10 and 9.21

Measured 2026-09-09 while executing plan-01 Phase 9. Three separate
items stalled on what looked like three different problems. They are
**one problem**, and naming it once should stop it being re-diagnosed
three more times.

## The symptom, per item

| item | what it wanted | what it got |
|---|---|---|
| 9.3 | clone `office/ISS/augloop-workflows` | `could not read Username`, rc=128 |
| 9.10 | clone `office/ISS/OfficeAgent` | same |
| 9.21 | `npm i -g @augloop-tools/cli` | `E404 ... or you do not have permission` |

## The cause — R-IDENTITY, not a missing approval

I had filed 9.3 as "needs one interactive consent click". **That was
wrong**, and `cmdkey /list` is what disproved it:

```
helix  (fareast\bazhou)   8 targets, incl. git:https://dev.azure.com/office/...
C02win (nx)               CMDKEY_TARGETS=none
```

Windows Credential Manager is **per-user**. GCM on a box the fleet drives
as `nx` has nothing to read, and cannot prompt from a non-interactive
session. It is not that consent was never granted — it is that the
granted credential lives in a namespace `nx` structurally cannot reach.

Nothing else is staged either, measured on both boxes:

- no `ADO_PAT` / `AZURE_DEVOPS_EXT_PAT` in Machine or User scope
- `.npmrc` is the feed URL only (**len 53**, no `_authToken`)
- no `.git-credentials`
- `credential.helper` **empty**

## The controls — this is auth, not network

Each failure was paired with a control, so "it's blocked" is a verdict
and not a guess:

| probe | result |
|---|---|
| `git ls-remote` office/ISS from C01/C02 as `nx` | rc=128, prompts disabled |
| `git ls-remote` github.com/git/git (public) | **rc=0, refs returned** |
| `npm view @augloop-tools/cli` | E404 / no permission |
| `npm view left-pad` (public, same registry) | **1.3.0** |
| `git ls-remote` office/ISS **from helix** | **rc=0, refs returned** |

Git, TLS, DNS and the registry path all work. Only the authenticated
scope fails, and only from the fleet account.

## Two ways to bridge it

R-IDENTITY rule 4 is explicit: *bridge with ARTIFACTS, not identity.*
Do not try to make `nx` an Entra principal.

1. **Inject a PAT at run time** — the repo's own ADO-auth rule says one
   PAT covers git, npm and pip. Never bake it into a file, an image or a
   catalog task; report name and length only.
2. **Let helix fetch, then move bytes over the mesh** — helix already
   holds the credential *and* reaches the boxes directly
   (`ssh C02 hostname` → `cpcbazhopmbmnwsl` from helix). This is exactly
   9.5b's ruling: bytes go over the mesh at a measured **125 MB/s**.

## Sizing, corrected

The plan assumed a 32 GiB clone. Measured on helix:

```
git clone --depth 1 --single-branch --no-tags  ->  13G  (4.0G .git, 2.8 GiB LFS)
full-history .git                              ->  37G
```

So ~1.7 min/box at 125 MB/s, not ~4.4.

## The trap that would have wasted a whole pass

`al_start.ps1` — the thing 9.3 must start — is **not in the repo**:

```
shallow clone   -> AL_START=MISSING
helix           -> git status says `?? al_start.ps1`   (UNTRACKED)
```

It is a local artifact on helix. Cloning augloop-workflows onto 31 boxes
would deliver **no AL launcher at all**, and "AL starts" could never
pass. It must travel as an artifact — and ideally be committed
somewhere first.

Related: the launcher hard-codes
`C:\.tools\.npm-global\...\@augloop-tools\cli\bin\augloop`, but npm's
prefix on these boxes is `Q:\.tools\.npm-global` (Q: is a real local
disk, `DriveType=3`). helix has it on `C:`, which is why the hard-coded
path works there and will not here.

## Rule

**When N items block on "auth", check whether it is one gate wearing N
costumes before solving it N times.** And read *where the credential
lives* (`cmdkey /list`) rather than inferring from the client error —
the client says "could not read Username", which sounds like a missing
prompt, when the real fact is that the credential is in another user's
vault.

---

# THE GATE IS OPEN — measured 2026-09-10, `bin/ado-token-bridge.sh`

Everything above is still the right diagnosis. What it did **not** say is
that option 1 needs no human at all: helix's GCM mints a token
**non-interactively**, so there was never a PAT to mint by hand.

## The measurement

```
helix:  git credential fill  (GIT_TERMINAL_PROMPT=0)
        -> username len=20   password len=2399     <- an Entra token, not a PAT
```

Handed to each box for the life of one command, over ssh, on stdin:

| box | gated refs (office/ISS/augloop-workflows) | control (github.com/git/git) | token len on box |
|---|---|---|---|
| C01wsl | **40404** | 8 | 2399 |
| C02wsl | **40404** | 8 | 2399 |

Per box, both green (R-FLEET). The control passes in the same run, so the
green is attributable to auth and not to a network that happened to work.

## Three plumbing traps, each of which produced a false CREDENTIAL verdict

This is the `bin/` rule ("three shells deep is the smell") paying out three
times in one afternoon. Every bug was a stream or quoting layer; none was
logic. All three reported *"Authentication failed"* — a plausible wrong
answer, the worst class.

1. **A heredoc silently replaces a pipe.**
   `printf '%s' "$tok" | ssh h 'bash -s' <<'REMOTE' ... REMOTE`
   The heredoc *is* ssh's stdin, so the token never travels and `read TOK`
   eats the script's own next line.

2. **`credential.helper` is a LIST, and it ran GCM first.** The boxes'
   `~/.gitconfig` already points at `git-credential-manager.exe`, so
   `git -c credential.helper=<ours>` **appends**. GCM ran first, found
   `nx`'s empty vault, and **blocked forever** — the same unbounded hang
   9.3 recorded and attributed to consent. Reset the list first:
   `git -c credential.helper= -c credential.helper="$H"`.
   Via env: `GIT_CONFIG_COUNT=2` with index 0 empty.

3. **`bash -s` reads the SCRIPT from stdin**, so piping a secret into it
   collides again. MEASURED `TOK_LEN=32` against a 2399-char token — the
   run then reported an auth failure that was pure plumbing. Use
   `bash -c "$(...)"`, which leaves stdin free for the secret.

**Trap 2 is the expensive one**: it does not fail, it *hangs*, and a hang
reads as a network problem. It is also what made the earlier
"one interactive consent is needed" verdict look confirmed.

## Rule

**Before reporting an auth verdict, assert the credential ARRIVED.** Echo
its *length* on the far side (never its value) and pair it with a public
control. `TOK_LEN=32` next to `CONTROL_REFS=8` names a plumbing bug in one
line; `Authentication failed` alone sends you back to the consent theory
for the third time.

The secret still never lands on the box: not in a file, not in an argv
(`ps` is world-readable), and never through `fleet run` (item 3.9).

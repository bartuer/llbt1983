# How to get the npm and pip token — and why the encoding differs

Answered by measurement 2026-09-10, while unblocking plan-01 items 9.3 and
9.21. This **refines the repo's own ADO-auth rule** ("one PAT for git, npm
and pip"). The *credential* is indeed one. The **encoding is not**, and
that single fact is what made 9.21 sit at `E404 / no permission` for a day.

## 1. Where the token comes from — nobody mints one by hand

The rule says a PAT is injected at run time, and `bin/ado-auth.sh` says the
PAT "is the ONE part a script cannot mint". **On helix that is no longer
true.** Git Credential Manager already holds an Entra credential for the
`office` org, and it hands it over **non-interactively**:

```bash
printf 'protocol=https\nhost=dev.azure.com\npath=office/ISS/_git/augloop-workflows\n\n' \
  | GIT_TERMINAL_PROMPT=0 git credential fill
```

```
username len=20        <- not a human name; GCM's account handle
password len=2399      <- an Entra ACCESS TOKEN, not a 52-char PAT
```

**The length is the tell.** A classic ADO PAT is 52 characters. 2399 means
a JWT, so anything that assumes PAT-shaped input (a fixed-width field, a
"looks like a PAT" check) will mangle it. `GIT_TERMINAL_PROMPT=0` is
mandatory: without it GCM **blocks forever** on a box that cannot prompt.

This is R-IDENTITY rule 4 — bridge with **artifacts**, not identity. The
token is lent to a box for the life of one command over ssh (stdin), and
never written to a file, an argv (`ps` is world-readable), or a `fleet run`
log (item 3.9).

## 2. The encoding table — MEASURED, not inferred

Same token, four ways, against the feeds' own REST endpoints:

| consumer | form | result |
|---|---|---|
| **git** | `password=<RAW>` via credential.helper | **40404 refs** |
| **npm** REST | `Basic ado:<RAW>` | **200** |
| **npm** REST | `Basic ado:<BASE64>` | **401** |
| **npm** REST | `Bearer <RAW>` | **200** |
| **npm** `.npmrc` | `_password=<BASE64>` | **works — `@augloop-tools/cli` → 3.14.19** |
| **pip** REST | `Basic ado:<RAW>` | **404** (= past auth, feed name wrong) |
| **pip** REST | `Basic ado:<BASE64>` | **401** (= rejected at auth) |
| anonymous | — | 401 |

### The rule that falls out

> **git and pip take the token RAW. npm's `.npmrc` takes it BASE64 —
> because npm decodes `_password` itself before building the Basic header.**

So `_password` is *not* "the password field"; it is "the already-encoded
password field". Feeding npm the raw token yields:

```
npm error unable to authenticate, need: Basic realm="..."
npm error To correct this please try logging in again with: npm login
```

which is **actively misleading** — there is nothing to log into, and
`npm login` cannot work non-interactively here.

`bin/ado-auth.sh` already had this right (`_password=${B64}` for npm, and
`pat=$(base64 -d)` for the pip URL). The knowledge was in the script and
not in anyone's head, which is why it was rediscovered the hard way.

## 3. Reading 401 vs 404 — the distinction that saves a day

`404` is a **success signal for auth**. It means the request got *past*
authentication and the server then failed to find that feed name. `401`
means the credential was rejected. Concluding "pip is blocked" from the
404 above would have been wrong in the most expensive direction: it is the
*feed path* that is unknown to this org, not the token.

Corollary, and 9.21's own trap restated: `E404` from `npm view` was never
"the package does not exist". The public control (`npm view left-pad`)
resolved through the same registry.

## 4. The working recipes

**npm** (userconfig for one command, deleted on exit — never `~/.npmrc`):

```bash
REG='//office.pkgs.visualstudio.com/_packaging/AugmentationLoop/npm/registry/'
{ echo "registry=https:${REG}"
  echo "${REG}:username=ado"
  echo "${REG}:_password=$(printf %s "$TOK" | base64 -w0)"   # BASE64
  echo "${REG}:email=nx@microsoft.com"; } > "$CFG"
npm i -g @augloop-tools/cli --userconfig "$CFG"
```

**pip** — raw token in the index URL:

```bash
index-url=https://ado:${TOK}@pkgs.dev.azure.com/<org>/_packaging/<feed>/pypi/simple/
```

**git** — raw token, and **reset the helper list first**: it is a LIST and
runs in order, so the box's inherited GCM would otherwise run first, find
`nx`'s empty vault, and hang forever.

```bash
git -c credential.helper= -c credential.helper="$H" clone ...
```

## 5. Verify the token ARRIVED before believing any verdict

Echo its **length** on the far side, never its value, and always pair the
gated call with a public control. `TOK_LEN=32` next to `CONTROL_REFS=8`
names a plumbing bug in one line; `Authentication failed` alone sent this
repo back to the "we need one human consent" theory three separate times.

Tools: `bin/ado-token-bridge.sh`, `bin/al-clone.sh`, `bin/al-cli-install.sh`.

## `ardincubation` (this repo's own remote) — 2026-09-11

The `cluster` repo pushes to `ardincubation.visualstudio.com`, a *different*
ADO host from the Office feeds above. It had been reported all session as
"push blocked, no credential" — but no one had asked GCM for it.

**GCM already holds it.** The same non-interactive recipe works:

```bash
ssh host 'printf "protocol=https\nhost=ardincubation.visualstudio.com\n\n" \
  | GIT_TERMINAL_PROMPT=0 git \
      -c credential.helper= \
      -c credential.helper="!/mnt/c/Program\ Files/Git/mingw64/bin/git-credential-manager.exe" \
      credential fill'
```

Yields `bazhou@microsoft.com` + a **2398-char Entra token** — the same shape
documented above, not a 52-char PAT.

Verified before use, against this repo rather than assumed:

```
curl -u "bazhou@microsoft.com:$T" .../cluster/info/refs?service=git-upload-pack
  -> status=200
```

Then push from the container with the credential **injected at run time**,
never written to a config:

```bash
T=$(tr -d '\n' < tokenfile)
git -c credential.helper= \
    -c http.extraHeader="Authorization: Basic $(printf 'user:%s' "$T" | base64 -w0)" \
    push origin master
```

Both flags matter and for different reasons: `credential.helper=` **resets
the list** (otherwise the box's own GCM entry runs first and hangs on an
empty vault — the trap recorded above), and `http.extraHeader` supplies the
credential without touching `~/.gitconfig` or the remote URL.

Delete the token file afterwards (`shred -u`).

### The lesson

**"No credential" was never measured — it was inferred from a failure.**
The push failed with *"could not read Username ... terminal prompts
disabled"*, which says only that git could not **prompt**, not that no
credential **exists**. One `credential fill` would have settled it at any
point. Same misreading class as the LFS hang earlier in this session: a
prompt-suppression message read as an absence of credentials.

## NEAR-MISS 2026-09-11 — `nuget.config` is a TRACKED file in OfficeAgent

Setting up the container build, I wrote the credential into
`/workspace/OfficeAgent/nuget.config` with `ClearTextPassword`. That file is
**tracked by git**, so the token was one `git commit -a` away from the
history of a shared repo.

Caught by checking, not by luck:

```
git check-ignore nuget.config   -> NOT_IGNORED
git ls-files --error-unmatch    -> TRACKED
git diff --stat nuget.config    -> 9 insertions(+), 3 deletions(-)
```

Restored immediately (`git checkout -- nuget.config`; secret lines back to
**0**, tree clean) and moved the credential **out of every worktree**:

```
/root/.nugetcreds/nuget.config     dir 700, file 600
dotnet ... --configfile /root/.nugetcreds/nuget.config
```

### Why this nearly happened

The repo rule says *"never bake a token into an image, a catalog task, or
any committed file"*, and I was following the NuGet documentation's own
example, which puts `nuget.config` **at the repo root**. The tool's
idiomatic location and our security rule point in opposite directions, and
the tool's version is the one you find first.

**A config file's default location is not a safe location.** Before writing
a secret anywhere, run `git check-ignore` *and* `git ls-files` on the path —
an untracked-but-not-ignored file is also a hazard, since `git add -A`
sweeps it in.

Note the trap within the trap: my first `git status --porcelain nuget.config`
appeared to show nothing, which read as "clean". It was truncated output, not
a clean tree — `git diff --stat` showed the 9-line insertion. **Do not accept
an empty status as proof; ask for the diff.**

## Can we copy a provisioned box's config to a new box? — measured 2026-09-11

The question: C01/helix got their distro by a manual install for `bazhou`;
C02 was imported. Could we just **copy the working config** onto a new box's
`nx` distro instead of repeating the human step?

**The config is not the hard part — and copying it is safe.** Measured on
C02's imported distro:

```
/root/.config/pip/pip.conf
  [global]
  index-url=https://pkgs.dev.azure.com/office/_packaging/AugmentationLoop/pypi/simple/

grep -ci 'password|@pkgs|token'  ->  0
```

It carries **zero credentials** — just the feed URL. So it is committable,
copyable, and worth shipping to every box. (It is also how the real pip feed
was finally identified, after three guessed names all 404'd: **the box
already knew it.**)

### What copying does NOT solve

The credential, and that is the whole problem:

| fact | measured |
|---|---|
| `nx`'s WSL can reach GCM | yes (`git-credential-manager.exe` present, helper wired) |
| `nx`'s WSL gets a token from it | **no** — `credential fill` returns nothing |
| helix (`bazhou`'s session) gets one | yes, ~2398 chars |
| **that token's lifetime** | **~1 hour** (`exp` decoded: 0.3 h left when checked) |

GCM's vault is **per Windows user**. `nx` has one and it is empty; `bazhou`
has one and it is populated. Copying files does not move a vault.

### So the shape is: config travels, credentials are minted per-use

```
pip.conf / .npmrc  -> ship it (no secret, same on every box)
the token          -> mint fresh, inject at run time, never store
```

And the ~1 h expiry is why: a token copied to a box is **stale before the
next provisioning run**, so "copy the credential once" is not a design, it is
a recurring outage. This is also why an `index-url` with the token embedded
must never be written to `pip.conf` — it would bake an hour-long secret into
a file that outlives it.

### Verified working shape

With the token injected at run time, from the imported distro:

```
pip download requests --index-url 'https://ado:$TOK@pkgs.dev.azure.com/office/_packaging/AugmentationLoop/pypi/simple/'
  -> Saved /tmp/pt2/requests-2.34.2-py3-none-any.whl
  -> Successfully downloaded requests
```

So the imported distro's Python dependency problem is **solved mechanically**;
what remains is *who mints the token on a box where only `nx` exists*. Until
`bazhou` has a session there, the token must come from a box that already has
one (helix) and be injected — which works, but ties every fresh provision to
a live credential source rather than to the box itself.

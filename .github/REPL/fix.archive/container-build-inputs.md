# Building officeagent-dev on a fleet box — three inputs the repo does not contain

Measured 2026-09-10 executing plan-01 item 10.3 on C02. The build failed
**three times**, each time on a *different* missing input, and each one
was invisible until the previous was fixed. Recorded so the next box
costs one pass instead of four.

## The shape of the problem

`docker compose build` looks self-contained. It is not. The repo carries
the *recipe*; three of its *inputs* live outside git:

| # | missing input | where it lives | size |
|---|---|---|---|
| 1 | `OFFICEAGENT_CODEEXEC_IMAGE` | nowhere — must be passed as a build arg | — |
| 2 | `docker/vendor/node_modules` | gitignored working tree | 375 MB |
| 3 | a base image with `playwright-browsers` | MCR, and **the tag has drifted** | 6.4 GB |

`git archive HEAD` — the correct way to get a clean build context — by
definition ships none of them.

## 1. The base-image arg is never supplied by compose

```
failed to solve: base name (${OFFICEAGENT_CODEEXEC_IMAGE}) should not be blank
```

`docker/Dockerfile` line 26-27:

```dockerfile
ARG OFFICEAGENT_CODEEXEC_IMAGE
FROM ${OFFICEAGENT_CODEEXEC_IMAGE}
```

but `docker-compose.yml` passes only `EXT_BUILD_SPEC=dev` in `args`.
**Setting the environment variable does not help** — compose only
forwards build args it declares. Measured: `env OFFICEAGENT_CODEEXEC_IMAGE=…
docker compose build` fails identically. Use `docker build --build-arg`,
or add the arg to compose.

## 2. `docker/vendor/node_modules` is gitignored and required

```
failed to compute cache key: "/docker/vendor/node_modules": not found
```

Measured on helix:

```
EXISTS_ON_HELIX=yes   TRACKED=0   SIZE=375M
git check-ignore docker/vendor/node_modules -> yes
```

The Dockerfile both `COPY`s from it and bind-mounts it
(`--mount=type=bind,source=./docker/vendor/node_modules`). It is a real
build input that git will never carry — same class as `al_start.ps1`
(10.7): *a build input applied by hand.*

Shipped via the OneDrive bus: 389 MB gz, sha `a75573ba94397b1f`,
hydrate 47 s, extract into place, verified 375 M on C02.

## 3. THE BASE TAG DRIFTED — and this one is not fixable by shipping

```
find: '/app/officepy/playwright-browsers': No such file or directory
```

Both published tags **lack** the directory the Dockerfile expects:

```
codeexecutionjupyterext1:latest              -> MISSING_IN_LATEST
codeexecutionjupyterext1:16.0.20412.43255    -> MISSING_IN_PINNED
```

But helix's *built* image has it (`chromium-1200`,
`chromium_headless_shell-1200`, `ffmpeg-1011`). The dates explain it:

| artifact | age |
|---|---|
| helix `officeagent:devlatest` built | **2026-08-08** |
| both `codeexecutionjupyterext1` tags | **4 weeks old** |
| layers inside helix's image, from `officepyjupyterbase4:16.0.20224.44901` | **2 months old** |

So the base was republished *after* helix built, on a newer upstream that
no longer ships `playwright-browsers`. **The current Dockerfile and the
current base are incompatible**, and no amount of shipping repo files
fixes that — the derivation itself is broken upstream.

## Consequence for 10.0's transport rule

10.0 says *"ship what cannot be derived; derive the rest"*, and rejected
shipping the image because it was derivable. **That premise expired.**
The image is no longer derivable on a fleet box, so it moves into the
"cannot be derived" column and gets shipped:

```
docker save officeagent:devlatest | gzip -1   ->  5,036,574,758 bytes
                                                  sha16 1d45962c9bd6e12e
                                                  328 s
```

Note the size correction too: the plan assumed **18.7 GB** (and rejected
shipping on a ~580 GB fleet-wide estimate). The image is **4.7 GB**, 5.0 GB
gzipped — so the real fleet-wide cost is ~155 GB, and over OneDrive it
costs the uploader *once*, not 31 times.

## Rule

**A green build on one box does not mean a reproducible build.** helix
builds because it holds a base image pulled two months ago that no longer
exists upstream. Pin base images **by digest**, not by tag, or the
"rebuild from the repo" strategy silently becomes "rebuild from whatever
upstream published last".

And: **when a build fails, fix one input and re-run — do not assume the
first error is the only one.** Three distinct missing inputs surfaced
serially here; stopping at the first would have produced a confident,
wrong diagnosis.

## Re-verified 2026-09-11 — still broken, and a SIZE CORRECTION

Re-measured on C02 rather than cited from this document, because "the
upstream may have been fixed" is exactly the kind of assumption that
deserves a command:

```
docker pull mcr.microsoft.com/officepy/codeexecutionjupyterext1:latest
  -> rc=0                                    (the box CAN reach MCR)
docker run --rm --entrypoint sh <that image> -c 'ls /app/officepy/playwright-browsers'
  -> ls: cannot access ...: No such file or directory
```

So one month on, the base still lacks the directory the Dockerfile
expects. **The image remains underivable on a fleet box.** Network reach
was never the problem — the derivation is broken upstream, which is why
"just build it on the box" does not work and cannot be made to work from
our side.

### Two sizes, both correct, measuring different things

Do not treat these as a contradiction or "size drift":

| number | what it measures |
|---|---|
| **20.9 GB** | `docker image inspect --format '{{.Size}}'` — the sum of uncompressed layers on disk |
| **5.0 GB** | `docker save \| gzip -1` — the compressed wire/transfer artifact |

Quote **5.0 GB for transport** (that is what crosses the network) and
**20.9 GB for disk provisioning** (that is what the box must have room
for). Using the wire number for capacity planning under-provisions disk
by 4x; using the disk number for transport over-estimates the transfer
by the same factor, which is what made shipping look infeasible earlier.

### Can an OLDER base tag rescue the build?  No — probed 2026-09-11

Before concluding "underivable", the cheap alternatives were tried:

```
codeexecutionjupyterext1:latest             -> dir MISSING
codeexecutionjupyterext1:16.0.20412.43255   -> dir MISSING
codeexecutionjupyterext1:16.0.20224.44901   -> PULL_FAILED (tag gone)
```

And the browsers were not merely *moved*:

```
find / -type d -name '*playwright*' -o -type f -name 'chrome-headless-shell'
  -> (nothing)
ls /app/officepy
  -> bin compiler_compat conda-meta etc include lib man sbin share ssl
```

`/app/officepy` is now a **conda prefix**, not an app directory with a
browser bundle. The content did not relocate; it is gone, and the tag that
had it is no longer published. So there is no pin, no path fix, and no
older tag that restores the derivation.

### What the broken step actually does — and why that matters

`docker/Dockerfile:54-60` uses the directory only to publish **symlinks**
so tools probing common Chromium names resolve:

```dockerfile
RUN CHROME_BIN="$(find /app/officepy/playwright-browsers ... )" \
    && test -n "$CHROME_BIN" \
    && ln -sf "$CHROME_BIN" /usr/bin/chromium ...
```

The `test -n` turns a missing bundle into a **hard build failure**. So the
blocker is not that the image needs Chromium to function — it is that the
build asserts a layout the base no longer has.

That makes this a genuinely fixable upstream/Dockerfile question rather
than a law of nature — but **it is not ours to fix silently**: removing the
guard would produce an image whose screenshot helper breaks at RUNTIME
instead of at build time, which is strictly worse than a loud failure. The
owning team should decide whether to (a) restore the bundle in the base,
(b) install Playwright browsers explicitly in the Dockerfile, or (c) make
the symlink step conditional and accept the degraded helper.

**Until then `officeagent:devlatest` is shipped, not built, and helix is
the only machine that can still produce it — a single point of failure
worth naming out loud.**

## CORRECTION 2026-09-11 — "underivable" was WRONG; the repo builds the base

Everything above about the *published* base tags is accurate and still
reproduces. The **conclusion drawn from it was not**: I wrote that the image
cannot be built on a fleet box, having never looked for a local build path
before concluding. There is one, and it is supported.

```
yarn build:with-base
  -> gulp buildDockerImage --build-base
       buildBaseDockerImage  -> docker/Dockerfile.base
       buildCodeExecImage    -> builds from NuGet package
                                Microsoft.OfficePy.CodeExecutionJupyter
                                @16.0.20330.43250  (Office ADO feed)
```

So the codeexec layer is **built**, not pulled from the broken MCR tag.

**And `Dockerfile.base` re-creates the exact directory the published base
dropped** — which is what overturns the old conclusion:

```dockerfile
:211  ENV PLAYWRIGHT_BROWSERS_PATH="/app/officepy/playwright-browsers"
:240  playwright==1.57.0
:287  RUN /app/officepy/bin/playwright install chromium chromium-headless-shell
:298  RUN cd /app && npx playwright install chromium chromium-headless-shell
```

Nothing upstream has to be fixed. The bundle is installed by our own build.

### What survives from the original finding

Do not discard the earlier sections — they are still the reason a *naive*
build fails:

- the published `codeexecutionjupyterext1:*` tags really are missing the
  directory (three probed; `16.0.20224.44901` is no longer published);
- a build that starts **FROM** those tags still dies at `Dockerfile:54-60`'s
  `test -n` guard.

The fix is to **build the base**, not to patch the guard. Deleting the guard
converts a loud build failure into a runtime one.

### The build-vs-ship trade is not obvious — measure it

| route | cross-region bytes |
|---|---|
| ship `docker save \| gzip` | **5.0 GB** |
| build on the box | **11.5 GiB** clone + NuGet + tsc + docker CPU |

A build moves *more* bytes than shipping the image. Its real advantage is
**shape**: it needs no mesh seed and reaches all three regions equally —
like LFS, but with no repo hosting 5 GB. Decide per region.

**It also inherits the 3.5 credential gate**: the NuGet source is
`office.pkgs.visualstudio.com`, and GCM cannot complete from a BatchMode ssh
session. Working interactively on helix does not prove it works unattended.

### The lesson

**"Not derivable from the published artifact" is not the same as "not
derivable."** I checked the base image three ways and never checked whether
the repo builds its own. Before declaring something underivable, look for
the build path in the project that consumes it.

## Building on a fleet box — executed 2026-09-11, how far it gets

Acting on the ruling "build on box, because build from scratch supports
switching branch for test purposes". Measured on C02 (Ubuntu 26.04).

### Prereq ladder, in the order it actually bites

| prereq | state found | action |
|---|---|---|
| `/workspace/OfficeAgent` | present | — |
| `docker` | present | — |
| `node` | v24.20.0 | — |
| `yarn` | 1.22.22 (corepack self-download) | watch under BatchMode |
| `dotnet` | **absent** | installed |
| `dotnet package download` | **verb missing** | needed MS build |
| Office ADO feed | **401** | blocked on the PAT |

### Two dotnet traps, in sequence

**1. The distro SDK is not sufficient.** `apt-get install dotnet-sdk-10.0`
succeeds (rc=0, `10.0.112`) and looks like the prereq is met. It is not:

```
$ dotnet package --help     # Ubuntu 10.0.112
  add · list · remove · update          <- no `download`
```

`gulp-tasks/docker.mjs:836` calls `dotnet package download` and comments it
".NET 10+". The verb is not in Ubuntu's 10.0.112, so "install .NET 10" does
not satisfy the requirement — the *build* of .NET matters, not just the
version.

**2. The Microsoft-built SDK has it.**

```
bash <(curl -sSL https://dot.net/v1/dotnet-install.sh) \
     --channel 10.0 --install-dir /opt/dotnet-ms
/opt/dotnet-ms/dotnet --version   -> 10.0.401
/opt/dotnet-ms/dotnet package --help
  add · list · remove · update · download
```

One script, no repo change, reversible. Prefer this over patching the
gulp task.

### Where it stops: 401, and that is the good failure

```
dotnet package download Microsoft.OfficePy.CodeExecutionJupyter@16.0.20330.43250 \
  --source https://office.pkgs.visualstudio.com/_packaging/Office/nuget/v3/index.json
-> FatalProtocolException: Unable to load the service index
   ---> HttpRequestException: Response status code does not indicate success:
        401 (Unauthorized).
```

**A 401 is the endpoint answering.** It means the verb ran, DNS resolved,
TLS completed, and the server refused an anonymous client — which is
strictly more informative than the hang that the sibling LFS finding
records, where a missing credential looked like a client bug. Always
distinguish *hang* (no answer, cause unknown) from *401* (answered, cause
named).

So the build is blocked on **one credential and nothing else**: every other
prereq on C02 is satisfied. That is the same E401 already measured for
npm/pip against Office feeds, so it is one PAT to wire, not a new problem.

**Do not route around it.** This is an internal Office package; a public
mirror that appears to serve it is a supply-chain smell, not a shortcut.

## The .NET prereq is BUILDER-ONLY — and it installs "successfully" broken

Two traps beyond the missing-verb one above, both measured 2026-09-11.

### Scope: build needs it, run does not

`dotnet` is invoked **once** (`gulp-tasks/docker.mjs:838`) to fetch and
unzip a `.nupkg`. Nothing in the *running* container touches the host SDK.

```
BUILD a box  -> dotnet (+libicu) in the WSL host
RUN an image -> neither
```

So this must **not** go in the base provision: that would put ~800 MB of SDK
on all 31 distros for a step most never perform. It is a *builder role*,
applied to the one box per region that builds.

### libicu: the install reports success and leaves an unrunnable binary

Same command, two boxes, opposite outcomes:

| box | `dotnet-install.sh` | `dotnet --version` |
|---|---|---|
| C02 | success | `10.0.401` |
| C01 | success | **FailFast** — "Couldn't find a valid ICU package" |

C02 already had `libicu`; C01 did not. The installer does not check, so it
drops a working-looking binary and exits 0. Install `libicu` *before* the
SDK, and verify by **running** `dotnet --version`, never by testing that the
file exists.

This is the same shape as the LFS raw-blob and OneDrive 0-byte traps: **the
artifact is present and does not work.** A per-box difference in a base
library is precisely what a "worked on my box" runbook cannot survive.

### The lighter path, and why it is not scripted yet

A `.nupkg` is a zip on an ordinary HTTPS endpoint, so the whole SDK
dependency can be replaced by:

```bash
curl -u :$PAT <feed>/flat2/<pkg>/<ver>/<pkg>.<ver>.nupkg -o pkg.zip
unzip pkg.zip -d docker/packages/<pkg>/<ver>
```

`curl` and `unzip` are already present, and nothing persistent is added to
the distro. Same credential either way — a plain `curl` of the feed index
also returns 401 — so this does not dodge the PAT; it removes ~800 MB of
toolchain.

**Not implemented yet, deliberately.** The `flat2` layout is the NuGet v3
standard, but the 401 blocks reading the service index that publishes the
real resource URLs, so the shape is *standard but unverified against this
feed*. Confirm it when the PAT lands rather than guessing a URL into a
script.

## The 401 is CLEARED — 2026-09-11, and the credential existed all along

The build was reported blocked on "3.5's PAT, which does not exist yet".
Following the repo's own ADO recipe (`credential fill` against GCM on
helix) produced a working credential in one call, and **the same token that
pushes to `ardincubation` also authenticates the Office NuGet feed**:

```
curl -u "bazhou@microsoft.com:$T" .../Office/nuget/v3/index.json
  from helix -> 200
  from C02   -> 200
```

### But curl-200 does NOT mean NuGet works — one more trap

Embedding the credential in the source URL still failed:

```
--source 'https://user:TOKEN@office.pkgs.visualstudio.com/.../index.json'
  -> 401 (Unauthorized)
```

`curl` honours a URL-embedded credential; **NuGet does not** — it looks up
`packageSourceCredentials` by source *key*. So a 200 from curl and a 401
from NuGet at the same instant is not a contradiction and not a flaky feed;
it is two different credential mechanisms. Use a `nuget.config`:

```xml
<packageSources>
  <clear />
  <add key="Office" value="https://office.pkgs.visualstudio.com/_packaging/Office/nuget/v3/index.json" />
</packageSources>
<packageSourceCredentials>
  <Office>
    <add key="Username" value="bazhou@microsoft.com" />
    <add key="ClearTextPassword" value="$TOKEN" />
  </Office>
</packageSourceCredentials>
```

then `dotnet package download <pkg>@<ver> --source Office`:

```
NUGET_RC=0
-> microsoft.officepy.codeexecutionjupyter.16.0.20330.43250.nupkg  (28 MB)
```

### The package contents — now MEASURED, not inferred

An earlier section here inferred the `.nupkg` was "a delivery envelope
carrying a Dockerfile + init4.py" from how gulp consumes it, and flagged
that as indirect. Opening it settles the matter:

```
ENTRIES     42
DOCKERFILE  ['Dockerfile']
INIT4       ['init4.py']
```

Confirmed: no compilation, no library — a Dockerfile plus its Python
payloads. The `.NET SDK` is genuinely just an authenticated downloader.

### Where this leaves the build

Every prereq on C02 is now satisfied **including the credential**:
repo, docker, node, dotnet 10.0.401 with the `download` verb, and a NuGet
source that returns rc=0. The next step is the actual
`yarn build:with-base`, which is a long CPU-bound run, not another gate.

### The lesson (again)

**"The credential does not exist" was inferred from a prompt-suppression
message, never measured.** One `credential fill` settles it. This is the
third instance today of the same misreading — LFS hang, ardincubation push,
and this 401 — where *"git/GCM could not prompt"* was read as *"no
credential is available"*.

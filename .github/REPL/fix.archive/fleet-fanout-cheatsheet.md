# Fleet fan-out — the command lines

Measured on 4 boxes, same work: **serial 3.48s → parallel 1.03s = 3.4x**.
At 31 boxes the serial arm scales linearly while the parallel arm is
bounded by the slowest box, so the gap widens.

## 1. USE `parallel --tag`. It solves labelling and atomicity for free.

```bash
printf '%s\n' c01 c02 c03 c04 \
  | parallel --tag -j4 'ssh -o BatchMode=yes {}wsl "node -v" 2>/dev/null'
```

```
c01	v24.20.0
c02	v24.20.0
c03	v24.21.0
c04	v24.21.0
```

No `sh -c`, no capture variable, no `| sort`. `--tag` prefixes the job's
argument to **every output line**, and GNU parallel **buffers each job and
emits it whole**, so the interleaving trap below cannot occur.

**Out-of-order stops mattering once every line is self-labelled.** Sorting
was only ever a workaround for unlabelled rows.

Two things `--tag` does that the `xargs` form cannot:

**Multi-line output stays attributed.** The `xargs` idiom captures into one
variable and can only ever emit one line per box:

```bash
printf '%s\n' c01 c03 | parallel --tag -j2 \
  'ssh -o BatchMode=yes {}wsl "hostname; node -v; git --version" 2>/dev/null'
```
```
c01	c01wsl
c01	v24.20.0
c01	git version 2.53.0
c03	c03wsl
c03	v24.21.0
c03	git version 2.53.0
```

**Atomicity is guaranteed, not lucky.** Stress-tested with 12 jobs making
deliberately staggered partial writes — the exact shape that shreds under
`xargs`:

```bash
seq 1 12 | parallel --tag -j12 'printf "A"; sleep 0.0{}; printf "B"; sleep 0.0{}; printf "C\n"'
```
12/12 rows intact (`1 ABC` … `12 ABC`). Under `xargs -P` the same pattern
interleaves.

Still load-bearing: **`-o BatchMode=yes`** — a box that would prompt hangs
the fan-out.

## 1b. The `xargs` form (only when parallel is unavailable)

```bash
printf '%s\n' c01 c02 c03 c04 \
  | xargs -P4 -I{} sh -c 'r=$(ssh -o BatchMode=yes {}wsl "node -v" 2>/dev/null); printf "%-5s %s\n" "{}" "$r"' \
  | sort
```

Here `r=$(...)` + a single `printf` + `| sort` are all **mandatory
workarounds** for what `--tag` gives natively. Prefer §1; `parallel` is
installed fleet-wide (it is in `bin/packages.bootstrap.txt`).

## 2. The non-trivial probe — put it in a FILE

Quoting dies through `sh -c` → `ssh "..."` → remote shell. Don't fight it:

```bash
cat > /tmp/probe.sh <<'EOF'
printf "node=%s docker=%s git=%s\n" \
  "$(node -v 2>/dev/null)" \
  "$(docker --version 2>/dev/null | awk '{print $3}' | tr -d ,)" \
  "$(git --version 2>/dev/null | awk '{print $3}')"
EOF

printf '%s\n' c01 c02 c03 c04 \
  | xargs -P4 -I{} sh -c 'r=$(ssh -o BatchMode=yes {}wsl "bash -s" < /tmp/probe.sh 2>/dev/null); printf "%-5s %s\n" "{}" "$r"' \
  | sort
```

The quoted heredoc (`<<'EOF'`) plus `bash -s` means the remote shell sees
the script **verbatim** — no layer gets to reinterpret it.

## 3. Ship a real script to every box

```bash
printf '%s\n' c01wsl c02wsl c03wsl c04wsl \
  | xargs -P4 -I{} sh -c 'r=$(ssh -o BatchMode=yes {} "bash -s" < bin/harness-images.sh 2>/dev/null); printf "%-8s %s\n" "{}" "$r"'
```

## 4. Copy a file, then verify it

`scp` needs its own `sh -c` so each job gets its own stdin:

```bash
printf '%s\n' c01wsl c02wsl c03wsl c04wsl \
  | xargs -P4 -I{} sh -c 'scp -q -o BatchMode=yes archive/wwwrootsdx.tar.gz {}:/tmp/w.tgz 2>/dev/null;
      r=$(ssh -o BatchMode=yes {} "sha256sum /tmp/w.tgz | cut -c1-16" 2>/dev/null);
      printf "%-8s sha=%s\n" "{}" "$r"' | sort
```

## Traps, all of them measured here

**Two `printf`s per job shred the rows — under `xargs` only.**
`printf "%s " $(hostname); cmd` is two writes; under `xargs -P4` they
interleave (verified harmless under `parallel --tag`, which buffers):

    c01wsl GitHub Copilot CLI 1.0.84-2.
    c03wsl c02wsl c04wsl GitHub Copilot CLI 1.0.83.   <- three boxes, one row
    GitHub Copilot CLI 1.0.83.

It is a **race**, so it often survives — which is worse than always
failing. Capture first, print once.

**`xargs` eats stdin.** `... | xargs -P4 -I{} ssh {} 'bash -s' < script.sh`
silently sends nothing: xargs already owns stdin. Wrap in `sh -c` so the
redirect belongs to the job.

**Uniform failure means suspect the PROBE.** A quoting bug returned
`git=NONE lfs=NONE` on 4/4 while the fleet was fine — and 4/4 identical
*looks* like a real finding. A genuine fault rarely lands the same way on
four boxes built at different times; a broken probe always does. Confirm
with one direct, unquoted ssh first.

**Label fields; never position them.** A probe emitting two bare lines,
read with `head -1`/`tail -1`, collapsed on boxes where the first command
printed nothing — the listener count `0` was parsed as the container
*name*, so "no container" was reported as "container up, port dark". Use
`CTR=`/`LIS=` and `sed -n 's/^CTR=//p'`.

**`-o ControlPath=none` when testing anything session-scoped.**
ControlMaster reuses a connection, so a group change stays invisible for
as long as the mux lives: `usermod -aG docker` then probing showed 0
images; the same command with `ControlPath=none` showed 7.

**Probe through the ALIAS, never a literal `127.0.0.1`.** ControlMaster
keys on `%n`, so a literal collapses every box onto one mux socket and one
box answers for all of them.

## Cap the width

`-P4` for 4 boxes; at 31, `-P8` is the working ceiling — enough for the
latency win without tripping `sshd MaxStartups` on the relay. `parallel -k`
preserves input order if you need it (installed fleet-wide).

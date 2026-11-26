# The emacs bundle overwrites `/root/.bashrc` — and ships a `fleet provision` block inside it

MEASURED 2026-09-16 on m03/m04/m05 (plan 06, item 3.2b), on boxes that had
**never run `provision-wsl.sh`**.

## The finding

`bin/wsl-emacs.sh` unpacks the bundle at filesystem root (`tar xzf … -C /`),
and the bundle carries `./root/.bashrc` as a member. So installing emacs
**replaces root's `.bashrc` wholesale** — and the shipped copy contains:

```
line 121  # >>> fleet provision >>>
line 123  export COPILOT_PROVIDER_BASE_URL="http://127.0.0.1:11434/v1"
line 126  alias ghe="env -u COPILOT_PROVIDER_* … copilot …"
line 160  # >>> fleet provision >>>      <- a SECOND copy
```

Measured consequence on all three boxes:

```
grep -c '>>> fleet provision >>>' /root/.bashrc   ->  2
bash -ic 'type -t h'                              ->  function
bash -ic 'alias ghe'                              ->  alias ghe='env -u …'
```

`h` and `ghe` exist on boxes where nothing ever provisioned them.

## Why this is a trap and not a freebie

**It happens to be correct here, which is exactly what makes it dangerous.**
`127.0.0.1` *is* the right host under mirrored networking, so the box looks
provisioned, `h` works, and nothing surfaces the substitution. But the value
is a **baked constant from whoever built the bundle**, not the `$WIN_HOST`
the provisioner resolves.

That is the helix hardcoded-IP bug in a new wrapper.
`provision-wsl.sh:248` exists *specifically* to stop a copied `.bashrc`
carrying another box's address:

> THE BUG THIS FIXES: helix's ~/.bashrc line 123 hardcodes its OWN Windows
> IP (172.25.159.143) in COPILOT_PROVIDER_BASE_URL. Copy that file to any
> other box and `h` dies at the curl.

The bundle reintroduces that shape by the back door — and note it is the
*same line number*, 123, in both files.

Two further consequences:

1. **It defeats the provisioner's own idempotency guard.**
   `provision-wsl.sh` skips its bashrc stage on `grep -qF "$MARK"`. The
   marker is already present — written by a file the provisioner did not
   author — so the stage no-ops and the *bundle's* constants win
   permanently.
2. **It silently clobbers any root `.bashrc` customisation**, including a
   correct provisioner run ordered before it.

## Ordering rule

> **Run `wsl-emacs.sh` BEFORE `provision-wsl.sh`, never after** — otherwise
> the emacs bundle overwrites the provisioner's resolved configuration with
> its baked one.

## How to detect it on any box

```bash
grep -c '>>> fleet provision >>>' /root/.bashrc   # 2 today; >1 means bundle-sourced
sed -n '123p' /root/.bashrc                       # whose IP is it?
```

A count above 1 means at least one block came from the tarball, not the
provisioner.

## The real fix is upstream

Editing the unpacked file is undone by the next install, so this is a
**finding to route, not a local patch**. The bundle should either drop
`./root/.bashrc` from its member list or stop shipping the fleet block
inside it. Until then the ordering rule above is the mitigation.

## Related

- `provision-wsl.sh:248` — the stage this silently overrides.
- The same class as `bundle-dotgit-check-counts-decoys.md`: an artifact
  carrying more than it claims, passing a check that tests the wrong thing.

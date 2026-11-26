# C05 was already in ~/.ssh/config — and regenerating would have broken four boxes

MEASURED 2026-09-16, from the container on helix.

## The request

"add c05win first, sv relay 2305, then c05wsl in .ssh/config".

## The measurement that made it a no-op

All three already existed and already worked:

```
$ ssh -W 127.0.0.1:2305 sv </dev/null
SSH-2.0-OpenSSH_for_Windows_9.5           # 2306 answers NOTHING -- negative control

$ fleet-ssh.sh -b c01,c02,c03,c04,c05 -t win host='$env:COMPUTERNAME'
BOX  HOST
c01  CPC-bazho-RP0DF
c02  CPC-bazho-PMBMN
c03  CPC-bazho-8SBST
c04  CPC-bazho-0U0P5
c05  CPC-bazho-ZLP0K          <-- c05win: answers

$ fleet-ssh.sh -b c01,c02,c03,c04,c05 -t wsl host='hostname'
c05  CPC-bazho-ZLP0K          <-- c05wsl: same box's distro, Ubuntu 26.04.1 LTS
```

`bin/fleet.py` already carries `RELAY_PORTS["C05"] = 2305` and
`bin/fleet-ips.json` already carries `c05 = 10.30.5.74`. `inventory.tsv`
already says `C05 ... portsVerified=yes`.

**The only thing wrong was a stale COMMENT**: the live config still said

    # C05: UNVERIFIED -- no sshd measured on this box yet.

which is why the box looked missing. That comment is the exact thing the
fleet_ssh skill warns against filtering on — a provisioning note, not a
liveness fact. It had gone stale for C05 the same way it is stale for
C03/C04. Patched in place to record the measurement instead.

## :trap: `fleet.py sshconfig` NO LONGER RENDERS A WORKING FILE

The obvious move — regenerate rather than hand-edit, which this repo's own
rules prefer — produces a config that **breaks c02, c03, c04 AND c05**.

Generated vs live, on the distro hop:

```
live:      ProxyCommand ssh -q -W 127.0.0.1:2200  C05win     # WORKS
generated: ProxyCommand ssh -q -W 10.30.5.74:2200 C05win     # TIMES OUT
```

Measured through the generated file (`ssh -F /tmp/newconfig`):

```
c01wsl   CPC-bazho-RP0DF                            <-- positive control: fine
c02wsl   Connection to UNKNOWN port 65535 timed out
c03wsl   Connection to UNKNOWN port 65535 timed out
c04wsl   Connection to UNKNOWN port 65535 timed out
c05wsl   Connection to UNKNOWN port 65535 timed out
```

`fleet.py:1836-1850` justifies the mesh-IP dial with a measurement taken
**on C01**. It generalised from one box. The reason it works only there:

```
$ fleet-ssh.sh -b c01,c02,c03,c04,c05 -t win \
    mesh2200='(Test-NetConnection -ComputerName <own 10.30 addr> -Port 2200 -InformationLevel Quiet)' \
    loopback='hostAddressLoopback=true present in C:\Users\bazhou\.wslconfig'
BOX  MESH2200  LOOPBACK
c01  True      true
c02  False     -
c03  False     -
c04  False     -
c05  False     -
```

**`hostAddressLoopback=true` is the whole difference.** c01's `.wslconfig`
has it (plus a duplicate under `[experimental]`); no other box does. Under
mirrored networking, a Windows-side connection to the host's own 10.30
address only reflects into the distro when that flag is set. c01 was the
box the fleet.py comment was measured on, so the fix looked fleet-wide.

**Uniformity was NOT available as a check here** — the generated config
fails on 4/5 and succeeds on 1/5, and the 1 is the box the code was written
against. A single-box measurement that is then hardcoded as a fleet fact is
the same class of error as a 4/4 uniform lie: both read as corroboration.

## What was actually changed

Only the C05 comment block in `~/.ssh/config` (backup:
`~/.ssh/config.bak.20260916-232752`). No Host block was touched, because
every c05 Host block was already correct and already measured working.

## The real work item this exposes (NOT done here)

`.wslconfig` drift, archived at `fix.archive/wslconfig/`:

```
BOX    NET       IDLE  LOOPBACK  EXPERIMENTAL
c01    mirrored  -1    2         yes
c02    mirrored  -1    -         -
c03    mirrored  -1    -         -
c04    mirrored  -1    -         -
helix  mirrored  -     -         -
```

Either put `hostAddressLoopback=true` on c02–c05 (then the generated config
becomes correct and 25x faster per fleet.py's own timing), or fix
`fleet.py` to emit the mesh dial ONLY for boxes whose loopback flag is
measured present. Until one of those happens, **do not regenerate
~/.ssh/config** — it is the rare case where the generator is staler than
the file it generates.

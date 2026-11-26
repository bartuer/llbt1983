# WSL vhdx outgrows Windows C: -> root goes read-only (c03, 2026-10-25)

## Symptom

c03wsl `/` remounted read-only (`emergency_ro`, ext4 I/O errors on `/dev/sdd`)
while `df /` inside WSL still showed ~300G "free". c03 then went dark during a
heavy `du`, and came back after a reboot (02:10Z) with `/` rw again but Windows
C: at 3.0G free.

## Root cause

The WSL disk is a **dynamic** `ext4.vhdx` on C:. Its max size (1007G as seen by
`df /`) is a promise, not a reservation. On 925G-C: boxes the promise is larger
than the disk it lives on:

```
c03  C: 925G, free 3G, vhdx 708G, WSL used 701G, WSL max 1007G
```

When C: has no room for the vhdx to grow, the next WSL write fails at the
block layer, and ext4 (`errors=remount-ro`) flips `/` to read-only.  Deleting
files inside WSL does **not** shrink the vhdx; C: only gets space back after
`fstrim` + `wsl --shutdown` + compact.

The space was filled by wide tests: `/workspace/tmp13` (219G of one bin2md
session's scratch), `/workspace/datasets` (211G), `~/.copilot/session-state`
(79G, 3904 dirs, 3746 older than 7 days), containerd/docker images (59G+30G).

## Fleet exposure (fleet_ssh sweep, 2026-10-25 03:58Z)

Every 925G-C: box is exposed; 2T-C: boxes are not (yet).

| box | C: size | C: free | vhdx | risk |
|-----|---------|---------|------|------|
| c03 | 925G | 3G   | 708G | **critical** (went RO) |
| c07 | 925G | 3G   | 670G | **critical** |
| c00 | 925G | 6G   | 678G | **critical** |
| c17 | 925G | 55G  | 625G | high |
| c02 | 925G | 82G  | 618G | high |
| c01 | 925G | 113G | 584G | medium |
| c04-c06, c08 | 925G | 162-208G | 473-528G | watch |
| cj00, cj06-08 | 1024G | 380-430G | 430-473G | ok |
| c09-c16, cj01-05, cj09-11, helix | 2048G | >1.2T | <580G | ok |

Probe: `fleet-ssh.sh -b all cfree='df -BG --output=avail /mnt/c | tail -1'`
(add `vhdx='ls -s --block-size=G /mnt/c/Users/*/AppData/Local/wsl/*/ext4.vhdx'`).

## Fix applied (user OK 2026-10-25 03:55Z, c03 + c00)

Script `/tmp/wsl-clean.sh` (fanned over `ssh <box>wsl bash -s`), all at
`nice -n19 ionice -c3`:

1. `rm -rf /workspace/tmp13` (c03 only; no process or open file held it).
2. `docker image prune -a -f` + `docker builder prune -a -f` (keeps the image
   the running officeagent-dev/-on containers use).
3. `~/.copilot/session-state/*` older than 7 days with no live `inuse.<pid>.lock`
   and no file touched in 7 days; prune `open-sessions-state.json` keys whose dir
   is gone; `/workspace/L-server/*.json` request logs older than 7 days.
4. `fstrim -v /` so the vhdx has discardable blocks.

Results: see "Measured" below.

## Not done yet (needs a window: it stops every session on the box)

Return the freed space to C: (from Windows, elevated):

```powershell
wsl --shutdown
Optimize-VHD -Path <vhdx> -Mode Full        # Hyper-V module, or:
diskpart: select vdisk file=<vhdx>; attach vdisk readonly; compact vdisk; detach vdisk
```

Post `room -c repair post maint` for the box first.

## "Raise the WSL disk size" — what it does and does not fix

Asked: make WSL 2T and Windows 1T.  The vhdx is a file on C:, so WSL and
Windows share C:'s bytes; there is no partition to move between them.

- `wsl --manage <distro> --resize 2TB` (or `.wslconfig` `defaultVhdSize`, or
  diskpart `expand vdisk` + `resize2fs`) raises the **cap** only.  On a 925G C:
  a 2T cap makes this failure *more* likely: WSL believes it has room it never
  had.
- Safe shapes: (a) cap the vhdx **below** C: size minus Windows' own needs
  (e.g. 800G on a 925G C:) so ext4 reports ENOSPC to the writer instead of the
  block layer failing; (b) put datasets/images on a separate Azure data disk
  (`wsl --mount` or a second vhdx); (c) alert when C: free < 50G
  (the sweep above, on the svc-reconcile timer).
- On 2T-C: boxes, the 1007G default cap is already below C:, so they cannot hit
  this until the cap is raised past C: free + vhdx size.

## Measured

Run 2026-10-25 ~04:05Z.  WSL `/` used, before -> after:

| box | step 1 | images / build cache | old sessions / registry keys / L-server logs | extra | WSL used | C: free |
|-----|--------|-----------------|------------------------|-------|----------|---------|
| c03 | tmp13 219G | 21.1G / 22.4G | 3746 / 112 / 15369 | - | 701G -> 402G (-299G) | 3G (unchanged until compact) |
| c00 | - | 42.9G / 36.7G | 300 / 224 / 33748 | `/workspace/research` 27G (user OK; a clean clone of ADO Excel/datasets, HEAD == origin/main) | 594G -> 484G (-110G) | 6G (unchanged until compact) |

`fstrim` trimmed 520G (c03) / 447G (c00), so a compact can now give back about 300G / 110G to C:.
The vhdx no longer has to grow until WSL writes past 701G / 594G again, so the RO trigger is
off for now, but C: stays at 3-6G free until the compact window.
`rm -rf` of a git clone can hit `Directory not empty` on `.git/lfs` when files are still being written; just rerun it.

## Root fix 2026-10-25: one Windows partition (plan 127 Phase P)

odsp images ship a 2048G disk split C: 924G + D: 100G (empty) + Q: 1023G (ReFS
DevDrive: stock spocore ~105G, src ~53G, nugetcache 104G, .tools 34G of nuget /
QuickBuild caches).  WSL never uses Q:.  Fix, ONLINE (no reboot, no wsl --shutdown,
live sessions kept), as admin powershell from the box:

1. D: -- abort if any file outside System Volume Information / $RECYCLE.BIN;
   `Remove-Partition`.
2. Q: -- back up Machine+User env that contains `Q:\`; NPM_CONFIG_PREFIX /
   NPM_CONFIG_CACHE / YARN_CACHE_FOLDER -> C:\.tools\...; delete nuget*/QuickBuild
   vars; drop `Q:\` Path entries; `Remove-Partition`.
3. `Update-Disk`; `Resize-Partition -DriveLetter C -Size (Get-PartitionSupportedSize C).SizeMax`.

Result on all 10 odsp boxes: C: 2047.4G, 1125-1330G free.  The guest stays at the
vhdx virtual max 1007G (WSL default 1T) -- that already fits C:, so no restart is
needed.  Growing the guest (wsl --manage <distro> --resize 1800GB) needs
wsl --shutdown: only on a box with 0 live sessions (127 P.5).

New boxes: bin/provision.ps1 step 5c (-OneCPartition, default on, guarded) does
1-3, and step 6b writes `.wslconfig` with defaultVhdSize=1800GB + sparseVhd=true.
:trap: a process started before the env change (sshd, cserver) still sees Q: in
its environment until it restarts; a fresh shell is clean.

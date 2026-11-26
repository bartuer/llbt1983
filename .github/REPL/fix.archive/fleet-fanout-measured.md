# Fleet-wide investigation: fan out, don't loop

User's proposal (2026-09-12): *"for fleet investigate a fast method like
jump to C01 with parallel, then parallel collection information from
there, much more fast than loop from cross region helix!"*

The instinct is right. The measurement says **most of the win is the
fan-out itself**, and the C01 hop is currently blocked.

## Measured — same work (`hostname` on 4 boxes), from the helix container

| arm                                  | wall  | speedup |
|--------------------------------------|-------|---------|
| serial `for h in ...; do ssh; done`   | 3.48s | 1.0x    |
| `xargs -P4` fan-out from helix        | 1.04s | **3.3x**|
| hop to C01, fan out inside the region | —     | BLOCKED |

**3.3x for a one-line change**, and it needs no new hosts, no new keys, and
no seed step. With 31 boxes the serial arm scales linearly while the
parallel arm is bounded by the slowest box, so the gap widens.

    # the whole trick
    printf '%s\n' c01wsl c02wsl c03wsl c04wsl \
      | xargs -P8 -I{} ssh -o BatchMode=yes {} 'hostname'

Cap `-P` at the ssh concurrency you can sustain, and remember output
INTERLEAVES — prefix each line with its box (`printf "%s " $(hostname)`)
or the rows become unattributable. That matters more than usual here:
R-FLEET requires a per-box verdict, and an interleaved blob cannot give one.

## Why the C01 hop does not work today — and it is NOT a routing problem

Probed from c01wsl (10.30.2.154) against c02wsl (10.30.2.95) — note these
two are on the **same /24**:

    ping 10.30.2.95      -> PING_OK        (ICMP passes, host is alive)
    tcp 10.30.2.95:2200  -> closed
    tcp 10.30.2.95:22    -> closed

And on the target itself:

    ss -lnt | grep 2200  -> 0.0.0.0:2200   (listening on ALL interfaces)

So: the host is reachable, the daemon is listening on every interface, and
TCP still cannot connect. **ICMP passes while TCP is refused = a network
policy (NSG) block, not a route, not a bind, not a firewall on the box.**
Do not "fix" this by editing sshd_config; nothing in the distro is wrong.

A second, independent blocker: c01 has no ssh config for its peers
(`Could not resolve hostname c02wsl`). The aliases live only in the helix
container's `~/.ssh/config`. Even with the NSG open, the hop needs that
config seeded to the jump box first.

## The rule

1. **Default to `xargs -P` from wherever you already are.** It is one line
   and measured 3.3x. Do this before considering any hop.
2. **A jump host is an OPTIMIZATION, not a prerequisite.** It needs: an
   NSG that permits box-to-box TCP, peer ssh config on the jump box, and a
   key that reaches the peers. Three preconditions for a win that is
   *additional* to the 3.3x already banked.
3. **Prefix every fanned-out line with its box.** Parallel output arrives
   out of order; per-box attribution is required (R-FLEET), and `parallel`
   itself is now installed fleet-wide for `-k` when order matters.

## The interleaving trap, hit while writing this file

The rule above says "prefix every line with its box". That is not enough,
and I broke it one command after writing it:

    c01wsl GitHub Copilot CLI 1.0.84-2.
    c03wsl c02wsl c04wsl GitHub Copilot CLI 1.0.83.      <- three boxes, one row
    GitHub Copilot CLI 1.0.83.
    GitHub Copilot CLI 1.0.84-2.

`printf "%s " $(hostname); <cmd>` is **two writes**. Under `-P4` the four
jobs' writes interleave, so prefixes pile up on one line and results orphan
onto others. Four boxes reported; not one row was attributable.

Capture the result, then emit the whole line in a single write:

    ... | xargs -P8 -I{} sh -c 'r=$(ssh {} "<probe>"); printf "%-8s %s\n" "{}" "$r"'

    c01wsl   GitHub Copilot CLI 1.0.84-2.
    c02wsl   GitHub Copilot CLI 1.0.84-2.
    c03wsl   GitHub Copilot CLI 1.0.83.
    c04wsl   GitHub Copilot CLI 1.0.83.

One `printf` per job is atomic enough for line-sized output; two are not.

## GHCP CLI: install.sh, not a binary copy

The fleet's `copilot` is a 154 MB standalone ELF at `/usr/local/bin/copilot`
(not apt, not npm), so "just add it to the apt manifest" is not available.
The install script is the supported route and needs no seed credential:

    curl -fsSL https://raw.githubusercontent.com/github/copilot-cli/main/install.sh \
      -o /tmp/ci.sh && head -1 /tmp/ci.sh | grep -q '^#!' && bash /tmp/ci.sh

**16 s per box, measured** — faster than shipping 154 MB from a peer, and
it needs no jump host. `bin/provision-wsl.sh:179` already did exactly this;
c03/c04 simply never ran that path.

:trap: **NOT `gh.io/copilot-cli-install`** — that redirect ends at GitHub's
homepage and returns HTTP 200 with 576 KB of HTML, so `curl | bash` fails
*silently* and leaves `COPILOT=absent` with no error. Hence the `#!` guard:
refuse to execute anything that is not a script.

Version drift is real and benign: c01/c02 carry 1.0.84-2 (installed
2026-09-08), c03/c04 got 1.0.83 from today's install.sh. The script tracks
its own channel; pin only if a behaviour difference is measured.

## :trap: ControlMaster caches the SESSION, so a group change is invisible

After `usermod -aG docker bazhou` on all four boxes, a fan-out probe as
the human still reported:

    c01 images_visible_to_human=0    c03 images_visible_to_human=0
    c02 images_visible_to_human=0    c04 images_visible_to_human=0

which reads exactly like "the group change failed". It did not. Unix
supplementary groups are resolved at **login**, and ControlMaster was
reusing a multiplexed connection established *before* the change — so
every probe ran inside a session that predated the new group.

Bypass the mux to see current state:

    ssh -o ControlPath=none c01u 'id -nG | grep -c docker; docker image ls -q | wc -l'
    -> 1
    -> 7

Same command, same box, same second — opposite answer, purely because one
went through a cached session.

**The rule:** after changing anything resolved at login (group
membership, shell, limits, environment), probe with
`-o ControlPath=none`, or you are measuring the past. ControlMaster is a
latency optimisation that quietly becomes a *correctness* hazard the
moment the thing you are testing is session-scoped.

This is the same family as the stale tmux pane: a cached context outlived
the change it was supposed to reflect.

## :trap: the images were there; the PRINCIPAL was wrong

Before the group fix, `ssh c0Nu docker image ls` returned

    permission denied while trying to connect to the docker API at
    unix:///var/run/docker.sock

while root on the same box had both Arcadia bases pulled. A fan-out run
as the human therefore reported `images=0` on 4/4 and looked like a failed
pull. Nothing was missing — the query was asked by an account without
access to the socket.

Ask as the account that will actually use the thing. Same lesson as
checking `tmux ls` as root and finding no server: the wrong principal
produces a confident, wrong answer.

## :trap: quoting a probe through xargs+ssh can fake a fleet-wide failure

Verifying `git`/`git-lfs`, an inline probe returned:

    c01wsl git=NONE lfs=NONE      c03wsl git=NONE lfs=NONE
    c02wsl git=NONE lfs=NONE      c04wsl git=NONE lfs=NONE

4/4 missing -- which contradicted `packages-apply.sh check` reporting
`PKG_OK all=11` on the same boxes seconds earlier. One of the two was
lying. Running it directly settled it:

    ssh c01wsl 'git --version'   -> git version 2.53.0
    ssh c01wsl 'git lfs version' -> git-lfs/3.7.1

**The fleet was fine; the probe was broken.** The command passed through
`sh -c` then `ssh` then the remote shell, and the escaped awk field
reference did not survive three layers of quoting. Every box dutifully
reported the same empty result, and *uniformity made it look credible* --
4/4 identical reads like a real finding, not a bug.

**The fix is to stop quoting: put the probe in a FILE and pipe it** with
a quoted heredoc plus `bash -s`, so the remote shell sees the script
verbatim and no layer gets to reinterpret it.

**The rule:** when a fan-out reports the SAME failure on every box,
suspect the probe before the fleet. A real fault rarely lands identically
on four machines provisioned at different times; a broken probe always
does. Confirm with one direct, unquoted ssh before believing it -- and
note this is the SECOND time a malformed probe nearly produced a false
negative here (the earlier `nc` check for :47390 returned empty while the
service was healthy).

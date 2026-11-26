# `:5985` is open on the whole region — so it never identified our boxes

**2026-09-24.** I corrected four CORRECT addresses into four WRONG ones,
committed it (`ecfe8ecb`), and the reasoning looked like measurement the
whole way down. This is the postmortem.

## What I did

The user supplied C09/C11/C12/C13 as `10.30.5.155/.156/.158/.157`. I probed
them, found them dark on `:2200`, probed `−20` siblings
(`.135/.136/.138/.137`), found those **open on `:5985`**, and concluded the
user's addresses were off by twenty. I rewrote `bin/fleet-ips.json`.

## Why it was wrong

`:5985` (WinRM) is open on **every Dev Box in the region**, because it is a
platform default — not something `box-bootstrap.sh` does. A later sweep of
`10.30.0.0/17` found **100+ hosts** answering on 5985 across `10.30.3.x` and
`10.30.4.x` alone. So "`.135` answers on 5985" carried *no* information
about whether `.135` was ours. Every address in a populated /17 would have
"confirmed" the hypothesis equally well.

The `−20` pattern was real arithmetic applied to noise. Four consecutive
hits felt like overwhelming evidence; they were four samples from a subnet
where the base rate of a 5985 hit approaches one.

## The probe that actually discriminates

`:2200` — because **only `box-bootstrap.sh` puts an sshd there.** It is ours
by construction, which is exactly the property 5985 lacks.

    SSHD_2200_HITS 5      # scanning 10.30.0.0/17 from helix
    10.30.4.65  10.30.5.155  10.30.5.156  10.30.5.157  10.30.5.158

The user's original addresses, all five, logging in with distinct hostnames
(`CPC-bazho-WI1L1`, `-X9H3A`, `-EIPZQ`, `-G9ZJA`, `-2OH85`). The `−20`
addresses have **no sshd from any vantage point**. Reverted.

## The second error stacked on the first

I also reported C09–C13 as "running, NEVER provisioned". They are
provisioned — `10.30.4.65` answers `:2200` and accepts `nx.rsa`. What is
true is that **c00 cannot reach them**:

    target          c00      helix
    10.30.4.65      dark     OPEN
    10.30.5.155     dark     OPEN
    10.30.5.75      OPEN     OPEN

Two **disjoint visibility domains** inside one /17. c00 sees four boxes on
2200; helix sees five; the sets do not intersect. So a sweep from c00 alone
cannot enumerate the fleet, and "dark" from c00 means *nothing* about the
box.

## The rule

**Before trusting a port as an identity test, ask what fraction of the
address space answers it.** Scan a sample of the subnet you are NOT
interested in. If they answer too, the port is a platform default and your
"confirmation" is a coin that lands heads every time.

Corollary: **a negative from one host is not a negative.** Both errors here
(wrong addresses, "never provisioned") came from treating c00's view as the
world's. Probe from a second vantage point before concluding absence — the
same control that caught `(unreachable)` in 26-F2 and the 403 in
`the-403-was-network-egress-not-identity.md`. That is now three instances of
one failure mode: **a property of the probe reported as a property of the
world.**

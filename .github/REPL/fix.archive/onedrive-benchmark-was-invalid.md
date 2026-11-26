# I benchmarked OneDrive by not using OneDrive

A short postmortem on a measurement that produced a confident, useless
number — and a conclusion I stated as fact.

## What I was asked

"let's measure the onedrive first" — is helix → OneDrive → C01 faster
than ADO LFS for large harness artifacts (WebView2, Excel, docker images)?

## What I did

    container --ssh--> helix, then `cat > '/mnt/c/.../OneDrive - Microsoft/probe50.bin'`

    OneDrive folder   50 MB   6m56s   123.1 KB/s
    /tmp (control)    50 MB   6m53s   124.0 KB/s

and reported: *"OneDrive costs nothing; the ssh relay is the entire
bottleneck."*

## Three defects, each fatal alone

**1. Wrong transport.** Writing into a synced folder is not using
OneDrive. It is a local NTFS write that the sync client notices later.
The actual transport is the **Graph API upload**; I never called it.
User's correction: *"you should call OneDrive API to upload!"*

**2. Wrong clock.** `cat > f` returns when the local write completes.
The upload happens **asynchronously, afterwards** — entirely outside my
timer. So my control could not possibly detect OneDrive's cost, and I
read that blindness as absence. The user felt the async IO as system
slowdown and told me to stop; **their observation was a better instrument
than my stopwatch.**

**3. Wrong topology.** I routed through helix without checking whether I
had to. Measured after the correction:

    https://graph.microsoft.com/v1.0/  ->  200   from the container
                                       ->  200   from c01wsl
                                       ->  200   from c03wsl

Every box reaches OneDrive **directly**. The relay was never on the path;
I put it there, then measured it, then blamed OneDrive for its speed.

## What the number actually means

~124 KB/s is **the ssh relay**. It says nothing about OneDrive in either
direction. The download leg — the one that decides seed-once-fan-out —
was never measured at all.

## The general lesson

**A control arm only controls for what it can observe.** Mine differed in
destination path but was identical in transport, and the transport was
the entire question. Two arms agreeing to 0.7% felt like strong evidence;
it was two measurements of the same thing.

Before trusting a benchmark, ask: *could this arm have come out
differently if my hypothesis were false?* If not, it is not evidence.

**And check the topology before inserting a hop.** One `curl` to
`graph.microsoft.com` — three seconds — would have shown the boxes talk
to OneDrive directly, and the entire helix-relay framing would never have
been built.

## If the Graph route is ever wanted

Do it properly: an authenticated **resumable upload session**
(`POST /me/drive/root:/path:/createUploadSession`, then chunked PUTs),
timed to completion including the final commit, run **from the box that
needs the bytes** — not through a relay, and not by touching a synced
folder.

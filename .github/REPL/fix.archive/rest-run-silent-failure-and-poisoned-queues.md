# `fleet run` returns rc=0 with no output — two distinct causes

Found 2026-09-11 attempting stage 1 (base ssh) on C03. `fleet run`
returned **exit 0 and printed nothing** — for C03 *and* for C01, a box
known to be healthy. A control is what separated the two causes; without
it the obvious conclusion ("C03 is dead") would have been wrong.

## Cause 1 — an invented endpoint hostname

My probe passed an endpoint I had constructed by pattern-matching:

```
8a40af38-3b4c-4672-a6a4-6e9f8ab1f2b9-devcenter1.southeastasia.devcenter.azure.com
  -> getaddrinfo failed  ([Errno 11001])
```

That host **has never existed**. The real endpoints come from ARM and
look nothing like it — different tenant GUID, and all in **westus3**
regardless of where the box lives:

```
https://72f988bf-86f1-41af-91ab-2d7cd011db47-devcenter-sgimoplppxaka-dc.westus3.devcenter.azure.com/
https://72f988bf-86f1-41af-91ab-2d7cd011db47-devcenter-enterprisesydney.westus3.devcenter.azure.com/
```

`fleet.py` already does this correctly (`_dc_endpoint()` queries Resource
Graph). **The tool was right and the hand-built probe was wrong.**

> **Never hand-assemble a dataplane hostname.** The region in the box's
> inventory row is *not* the region in its endpoint. Ask ARM.

Using the real endpoint, the same command works:

```
az devcenter dev customization-group list --endpoint <real> --project ODSP --dev-box C03
  -> rc=0, 5 rows of real history
```

## Cause 2 — poisoned queues, and they are per-box

With the channel proven, C03 still hung. The reason is in its history:

```
C01 total=63 running=0
C02 total=8  running=0
C03 total=5  running=1   STUCK: networkinventoryv3-20260907
C04 total=5  running=0
C05 total=5  running=1   STUCK: networkinventoryv3-20260907
```

`networkinventoryv3-20260907` has been **Running since 2026-09-07** —
four days. Customization groups are serialised **per box**, so a group
that never terminates blocks every future group on that box forever.

The plan already records that **there is no cancel verb**; a poisoned
queue is permanent from our side. This is the first time it has been
measured as *which* boxes are affected.

## Why the failure was silent

`v_run` submits the group with stderr discarded:

```python
f"'C:\\\\Users\\\\{WINUSER}\\\\{cgc}' >/dev/null 2>&1"
```

so a create that fails — bad endpoint, refused submission — produces no
diagnostic at all. The poll loop then waits on a terminal status that
never arrives, and the caller's own `timeout` eventually kills it:
rc=124 on one probe, rc=0 with empty output on another.

**rc=0 with no output is not success.** It is the plausible-wrong-answer
class this repo keeps hitting.

## Consequences for the rollout

- **C04 is the right pilot box**, not C03. It is `Running`, has a clean
  queue, and no stuck group. Picking C03 first (the next box by number)
  would have burned the whole attempt on a condition nothing we control
  can clear.
- **Check the queue before provisioning any box.** One `customization-group
  list --query "[?status=='Running']"` per box, and skip the poisoned
  ones with a per-box row saying why (R-FLEET).
- **`v_run` should surface the create error** instead of discarding it.
  A submission that fails must not look like a submission that is slow.

## Rule

**Pair every "it does not work" with a control on something that does.**
Here the control (C01) failed identically, which immediately moved the
investigation off the box and onto the tool — and then onto the endpoint
I had invented. Without it, the obvious and wrong finding was "C03 is
unreachable".

## Re-verified 2026-09-11 (4 days on) — C03/C05 are STILL poisoned

Queried live rather than cited. C04 remains the clean pilot:

| box | `networkinventoryv3-20260907` | verdict |
|---|---|---|
| C03 | **Running** (since Sep 7) | poisoned — REST queue blocked |
| C04 | Succeeded | **clean — the pilot** |
| C05 | **Running** (since Sep 7) | poisoned — REST queue blocked |

Four days Running is not "slow", it is stuck. Groups serialise per box and
there is no cancel verb, so C03/C05 cannot be bootstrapped by REST at all.

## Where `az` actually lives — correcting a wrong call I made

I reported "both C01 and C02 lost their `az` login, so C03's queue cannot be
re-checked". **That was wrong**, and the reasoning was backwards.

Measured:

| host | `az` present | logged in |
|---|---|---|
| this container | no | — |
| helix WSL | no | — |
| **helix Windows** (`host`) | **yes** | **yes**, `bazhou@microsoft.com` |
| C01 / C02 Windows | yes | **no** (`Please run 'az login'`) |

`fleet.py` never intended to use a fleet box for this. `SSH_HOST` defaults
to `host` — helix's Windows side — and the code says so directly at
`bin/fleet.py:111`: *"`az` is authenticated on WINDOWS only."* The control
plane is **helix Windows**, not any fleet box.

So "C01 is better because it shares a subnet with C03" was a wrong theory
answering a question that did not exist: the Dev Center **dataplane is a
public HTTPS endpoint**, not a subnet-local service. Subnet adjacency is
what makes *box-to-box data transfer* fast (3.18); it has nothing to do
with reaching the control plane. **Do not conflate the data path with the
control path** — they have different topologies and different credentials.

### And the endpoint must be resolved, never typed

My first attempt hardcoded a plausible-looking southeastasia endpoint and
failed with `getaddrinfo failed`. The real one is in **westus3**:

```
https://72f988bf-...-devcenter-sgimoplppxaka-dc.westus3.devcenter.azure.com/
```

The dev center's region is unrelated to the *boxes'* regions. Always
resolve it via `_dc_endpoint()` (a Resource Graph query on
`properties.devCenterUri`); a guessed hostname produces a DNS error that
looks like a network outage.

## Does `fleet restart` rescue a poisoned queue?  NO — tested 2026-09-11

The obvious hope: a stuck customization group lives in the running VM, so
power-cycling the box should clear it.

```
fleet.py restart --project ODSP --box C05   -> RESTART_ACCEPTED, rc=0
<re-query C05's groups>                     -> networkinventoryv3-20260907
                                               STILL Running
fleet.py ls                                 -> C05 Running
```

The restart is accepted and the group **does not clear**. That is consistent
with the group being service-side state in the Dev Center control plane, not
a process on the box — so nothing done *to the box* can terminate it.

Combined with the already-recorded facts that groups serialise per box, there
is **no cancel verb**, and `DELETE` returns **HTTP 405**, the conclusion
holds and is now tested rather than assumed:

> **A poisoned queue is permanent from our side.** C03 and C05 cannot be
> bootstrapped over REST. Do not spend further attempts on power actions.

The remaining routes are both outside this tool: ask the Dev Center service
owners to cancel the group, or re-image the box.

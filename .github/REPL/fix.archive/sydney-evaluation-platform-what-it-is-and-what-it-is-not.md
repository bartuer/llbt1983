# "Sydney Evaluation Platform" — what it is, what it is NOT, and how to use it

MEASURED 2026-09-25. Written because the name cost two wrong answers to
the user in one session.

## The one-line answer

`Sydney Evaluation Platform` is an **Azure SUBSCRIPTION** that c04 is
logged into. It is **NOT** the `Sydney` Dev Center **PROJECT** that
C14/C15/C16 belong to, and holding it grants **no** authority over them.

```
Sydney Evaluation Platform   SUBSCRIPTION   8c752247-2040-4e31-b54f-f33aac2df3be   <- c04's az login
Sydney                       PROJECT        49e40e7d-1dfb-4896-8fef-ccb02d3d3ce9   <- where C14-C16 live
ODSP                         PROJECT        8a29c34d-3ee3-4224-aa7f-ebefca8e33ec   <- where C00-C08,C17 live
Excel Research - DKI         SUBSCRIPTION   bf81ae29-b50f-48bf-9760-d0ff54bcbaf6   <- c01's az login
```

**The subscription id matches NEITHER project.** The word "Sydney"
appearing in both is a naming coincidence, not a capability.

## Which login to use — MEASURED, and the answer is NOT the one the name suggests

Two boxes, two different logins, same command:

| box | az login | `fleet.py ls` | `fleet.py live` |
|-----|----------|---------------|-----------------|
| c01 | Excel Research - DKI | 31 boxes / 6 projects | **31 boxes, incl. C14/C15/C16** |
| c04 | Sydney Evaluation Platform | 31 boxes / 6 projects | **"dataplane returned no boxes"** |

:*** USE c01, NOT c04 — INCLUDING FOR THE SYDNEY BOXES. *** The login
whose NAME says "Sydney" is the one that CANNOT read them. c01's DKI
token returns all three:

```
{"box":"C14","power":"Running","project":"Sydney","pool":"1ESSydney_SouthEastAsia"}
{"box":"C15","power":"Running","project":"Sydney","pool":"1ESSydney_SouthEastAsia"}
{"box":"C16","power":"Running","project":"Sydney","pool":"1ESSydney_JapanEast"}
```

Canonical invocation (the token is minted through Windows, see traps):

```bash
ssh c01 'cd /workspace/cluster && PRG_FLEET_SSH_HOST=local python3 bin/fleet.py live'
```

## Why `ls` works from c04 but `live` does not — TWO DIFFERENT PLANES

Both verbs returned 31 boxes for `ls` on BOTH boxes, which makes the
`live` failure look like a bug. It is not:

| verb | source | scope |
|------|--------|-------|
| `ls` | **Resource Graph (ARM)** joined to `inventory.tsv` | queries ALL subscriptions at once |
| `live` | **Dev Center dataplane**, per project | needs per-PROJECT access |

`fleet.py`'s own header says why Resource Graph is used: *"NINE
SUBSCRIPTIONS. Our 9 projects live in 9 different subscriptions, so a
per-subscription query returns HTTP 200 with an EMPTY list —
indistinguishable from 'no access'."*

:trap: **"dataplane returned no boxes" IS AN AUTHORISATION RESULT
WEARING AN EMPTY-RESULT COSTUME.** It is not a 401 and not a network
error. Read literally it says "those boxes do not exist", which sends
you to check the inventory — the one thing that was right. The token
minted fine; it simply carries no role in that project.

## The three scopes a box sits behind

Crossing one buys nothing. They do not imply each other:

| axis | governs | C16 from c00 |
|------|---------|--------------|
| **subscription** | whether an ARM query SEES the box | visible (Resource Graph spans subs) |
| **project** | Dev Center dataplane: power, restart | c01 yes, c04 no |
| **VNet / L2** | whether a PACKET arrives | dark from 10.30; reachable via `sea:22203` |

## :trap: THE INVENTORY SAYS C16 IS SOUTHEASTASIA. IT IS JAPANEAST.

```
inventory.tsv:75   Sydney  C16  southeastasia  10.30.0.1  1ESSydney_SouthEastAsia
control plane      C16     pool 1ESSydney_JapanEast
the box itself     CPC-bazho-3UU99   10.12.0.127/17
```

Confirmed by dialling c16 through `sea:22203` and asking it:

```
$ ssh -J sea -p 22203 root@127.0.0.1 'uname -n; ip -4 -o addr show eth0'
CPC-bazho-3UU99
10.12.0.127/17
```

**Three sources, two agree, and the one that disagrees is the
hand-maintained file.** `fleet.py`'s header already warns that the
static half "is not in any API" — region and box→project mapping live
in `inventory.tsv` and nothing validates them. C14/C15 remain
`_SouthEastAsia`; only C16 moved.

The cost: every probe of C16 from a 10.30 observer dialled an address it
never had, and the uniform `No route to host` read as a firewall verdict
rather than a wrong number. **At layer 2 a wrong address and a filtered
one are indistinguishable.**

## :trap: `cmd.exe` AND `powershell.exe` ARE NOT ON PATH OVER `ssh cNNwsl`

Bare `cmd.exe /c ...` returns `command not found`, which renders as an
empty cell and reads exactly like "not logged in". This produced TWO
wrong conclusions in one session ("bazhou has no admin rights", then
"c04 holds no usable login"). Use absolute paths and `cd /mnt/c` first
(Windows refuses a UNC working directory):

```bash
ssh c04 'cd /mnt/c && /mnt/c/Windows/System32/cmd.exe /c "az account show -o json"'
```

## The rule

**Never infer a scope from a NAME — read the id.** The fleet_ssh skill
already records this for box numbers ("C17 is ODSP" despite sitting past
two other projects). This is the same error one layer up, on a
subscription name, and it is more seductive because the name is an exact
substring of the project.

```bash
fleet.py projects                                    # project -> subscription id
ssh <box> 'cd /mnt/c && .../cmd.exe /c "az account show -o json"'   # compare "id", never "name"
```

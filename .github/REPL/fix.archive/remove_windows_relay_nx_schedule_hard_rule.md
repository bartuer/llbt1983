# Teams Chat Export

**Chat:** Bartuer Zhou ↔ Anwesha Basak  
**Participant:** Anwesha Basak (anweshabasak@microsoft.com)【1-c7d10a】

---

## 2026-09-21 11:54 AM

**Anwesha Basak**

Hi Bartuer,

This is Anwesha from Cyber Defense Investigations. We're following up on some automated Endpoint detections (SSH tunneling, scheduled tasks, provisioning scripts) across a set of Cloud PCs registered to you (`cpc-bazho-*`).

Before we take any action, we want to deconflict and confirm this is expected activity from you.

Could you help us with a few quick questions?

1. Are you running a self-provisioned "fleet" of Dev Boxes/Cloud PCs (we see ~31 named `cpc-bazho-*`)?
2. We see an outbound reverse-SSH tunnel from several boxes to `47.77.236.244` (an Alibaba Cloud host, "sv" relay) via a shared local admin `nx`. Is this your setup, and what is it used for?
3. Is this part of a sanctioned Dev Center customization / approved project (we noticed references to project `ODSP` / `fleet.py`), or a personal setup?
4. Who controls the relay host and the SSH keys (`relay.key` / `nx`)?

Source: Teams chat message.【1-c7d10a】

---

## 2026-09-21 12:28 PM

**Bartuer Zhou**

1. Me, I control those keys
2. It is personal setup
3. The reverse-SSH tunnel is for development purposes. Because my old Mac does not support the latest macOS, I need such a jump box to connect to the machines. I completely control the server. Previously I used an Azure VM, but the subscription has been canceled.
4. Yes, I am running a self-provisioned fleet of Dev Boxes/Cloud PCs. Currently I have 31 `cpc-bazhou` boxes.

Source: Teams chat message.【1-c7d10a】

---

## 2026-09-21 01:04 PM

**Anwesha Basak**

Since it's a personal setup, I would suggest not having it in the corporate environment. It creates security concerns as it is creating a reverse shell and would suggest turning it off once work is completed.

Source: Teams chat message.【1-c7d10a】

---

## 2026-09-21 02:34 PM

**Anwesha Basak**

Thanks for confirming, Bartuer.

Since this is a personal setup, one last ask: because the reverse-SSH tunnel routes corporate Cloud PC access out to a personal Alibaba Cloud host (outside the Microsoft boundary) and relies on a shared local admin (`nx`) across all ~31 boxes, we do need it removed.

Could you please:

1. Tear down the reverse-SSH tunnels to `47.77.236.244` and remove the tunnel scheduled tasks (`fleet-tunnel` / `fleet-wsl-*`)?
2. Remove the shared `nx` local admin and the fleet key from `administrators_authorized_keys` on the boxes?
3. Confirm back here once done.

Source: Teams chat message.【1-c7d10a】

---

## 2026-09-21 03:05 PM

**Bartuer Zhou**

Sure, I will begin cleanup work and ping back when it is done. Thank you!

Source: Teams chat message.【1-c7d10a】


delete stuff (make it a rule)

- all devcenter configure, yes, the fleet.py should be readonly, never
  change anything
- all relay key
- all relay account (nx)
- all relay schedule
- stop Windows ssh listen
- remove all Windows ssh related stuff
- the scan on Windows should find only one thing:

Windows only need one schedule: keep the wsl running

wsl (EntraID bazhou) should have single sh script to finish boot
strap, keep inside subnet wsl listen 2200

move fleet-wsl ssh related stuff out

delete fleet-tunnel

C00 is test box (new), we keep all other box untouch and debug the
cluster bootstrap on it
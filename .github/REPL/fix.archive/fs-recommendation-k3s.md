# Filesystem Recommendation for k3s Cluster

## Short Answer
Use a **local POSIX filesystem** on each node (preferably **ext4** or **XFS**), and **do not use HDFS** as the node/container runtime filesystem.

## Recommended Choice
- **Default:** `ext4`
- **Alternative:** `XFS` (especially good for larger/heavier IO environments)

## Why Not HDFS for k3s Node FS
- k3s/Kubernetes node components (kubelet, containerd, logs, runtime state) expect standard POSIX-like local filesystem behavior.
- HDFS is designed for distributed big-data storage patterns, not as a general-purpose node OS/runtime filesystem.

## Practical Node Layout
- Node OS disk: `ext4` (or `XFS`)
- k3s state path (`/var/lib/rancher/k3s`): `ext4`/`XFS`
- container runtime data (`/var/lib/containerd`): `ext4`/`XFS`

## Persistent Workload Storage (Kubernetes)
For app PVCs, use a proper Kubernetes storage backend/CSI instead of HDFS as host FS:
- Longhorn
- Rook/Ceph
- NFS
- Cloud block/file CSI

---

# Cross-Node Copy Performance Notes

## Is rsync (parallel) faster than NFS?
**Usually yes for bulk copy/sync jobs**, but **not a replacement for shared live filesystem semantics**.

- **rsync + parallel**: great for one-time or periodic transfer; often higher throughput on same-subnet nodes.
- **NFS**: better when many nodes/pods need concurrent mounted shared access.

## Fast Copy Pattern (LAN / same subnet)
- Use `rsync` with `--whole-file` for LAN speed (skip delta compute).
- Parallelize for many files (`xargs -P` / multiple rsync workers).
- Avoid `kubectl cp` for large transfers.
- Prefer host-network path or direct node-to-node copy when possible.

## Rule of Thumb
- **Data movement job:** use `rsync` (possibly parallel).
- **Shared mounted storage:** use `NFS` (or another distributed storage system).
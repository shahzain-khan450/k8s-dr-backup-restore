# Disaster Recovery Runbook — Kubernetes Cluster Restore

This is a real, tested runbook (not a hypothetical) for recovering a
Kubernetes application's state and persistent volumes into a brand new
cluster after total loss of the original cluster.

## Scope

- **What's protected:** the `dr-demo` namespace — a Postgres StatefulSet
  with a PersistentVolumeClaim.
- **What "disaster" means here:** total loss of the cluster (not just a
  namespace or a pod) — `kind delete cluster`. The restore target is a
  brand new cluster with zero shared state with the original.
- **Backup target:** MinIO (S3-compatible), deployed outside the
  cluster's lifecycle — see "Why MinIO lives outside the cluster" below.

## Why MinIO lives outside the cluster

A backup that lives inside the same cluster it's protecting isn't a
real backup — if the cluster is gone, so is the backup. This project
mounts a real host directory into the kind node (`kind/cluster-config.yaml`,
`extraMounts`) and points MinIO's storage at that mount. Deleting the
kind cluster destroys the node containers, but the host directory (and
therefore every backup MinIO has stored) survives untouched. In a real
environment this would just be an actual AWS S3 bucket in a different
account/region than the cluster it backs up — the important property is
"backup storage's lifecycle is independent of the thing being backed up,"
and this project reproduces that property locally instead of assuming it.

## RTO / RPO — measured, not estimated

Every run of `scripts/run-full-dr-test.sh` produces `dr-test-timings.log`
with actual wall-clock numbers for:

- Backup duration
- Restore duration
- Total disaster-to-restored time (fresh cluster create + MinIO +
  Velero install + restore + pod ready)

Run it yourself and put your own numbers here — they'll vary by machine
and by how large you make the seed dataset. The point of this repo is
that "what's your RTO" gets answered with a log file, not a guess.

## Runbook: recovering into a fresh cluster

Use this section if you're doing this manually rather than running
`run-full-dr-test.sh` end-to-end (e.g. because the original cluster
still exists in some degraded form, and you're deliberately building a
parallel one).

1. **Confirm the backup target is reachable and has the expected backup:**
   ```bash
   kubectl apply -f manifests/minio/minio.yaml   # in the new cluster
   velero backup get
   ```
   If the backup you expect isn't listed within ~60 seconds, check
   Velero's backup-location sync:
   ```bash
   kubectl logs -n velero deployment/velero | grep -i "backup sync"
   ```

2. **Install Velero in the new cluster**, pointed at the *same* bucket
   the old cluster was backing up to (see `scripts/03-install-velero.sh`
   for the exact flags — `--use-node-agent` and
   `--default-volumes-to-fs-backup` are not optional; without them, PV
   data silently doesn't get backed up on clusters without CSI snapshot
   support).

3. **Restore:**
   ```bash
   velero restore create --from-backup <backup-name> --wait
   velero restore describe <restore-name> --details
   ```

4. **Verify — don't stop at "pods are Running":**
   ```bash
   kubectl wait --for=condition=ready pod/postgres-0 -n dr-demo --timeout=180s
   kubectl exec -n dr-demo postgres-0 -- psql -U dr_demo -d dr_demo -c "SELECT * FROM dr_marker;"
   ```
   A pod reaching `Running` only proves the container started — it
   doesn't prove the *data* came back correctly. This project always
   checks a specific, known value written before the disaster
   (`scripts/08-verify.sh`), because "the restore succeeded" and "my
   data is actually correct" are two different claims.

## Known limitations (be upfront about these in an interview)

- **File-system backup, not snapshot-based.** Velero's node-agent
  (kopia) backs up PV data by reading files off the node, not via a
  cloud provider's block-storage snapshot API. This is what makes it
  work on kind/on-prem clusters with no CSI snapshot support, but it's
  slower and more I/O-intensive than a real EBS/PD snapshot at scale.
  In a real AWS/GCP environment, prefer CSI snapshots
  (`--use-volume-snapshots=true`) when available, and reserve
  file-system backup for storage classes that don't support it.
- **Single-replica Postgres.** This demo doesn't test restoring a
  multi-replica StatefulSet, replication state, or write-ahead log
  consistency — a production Postgres DR strategy would layer WAL
  archiving / `pg_basebackup` on top of this, not rely on Velero alone
  for the database layer.
- **No application-consistent (quiesced) backup.** The backup is taken
  while Postgres is live and accepting writes; there's no pre-backup
  hook here to flush/checkpoint before the file-system backup runs.
  Velero supports `pre.hook` / `post.hook` annotations for exactly
  this — worth adding if this were protecting a real production
  database rather than a demo table.

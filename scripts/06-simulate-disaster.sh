#!/usr/bin/env bash
# The disaster: delete the ENTIRE cluster, not just the namespace.
# This is deliberately more brutal than "oops I deleted a deployment" —
# it proves the restore doesn't depend on anything left behind in the
# original cluster (etcd, other namespaces, node state, nothing).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

log "Simulating disaster: deleting cluster '${CLUSTER_NAME}' entirely..."
kind delete cluster --name "$CLUSTER_NAME"

log "Cluster deleted. MinIO's backup data on disk (${MINIO_HOST_DIR}) is untouched —"
log "confirm that below:"
ls -la "$MINIO_HOST_DIR"

log "Disaster simulated. Proceed to 07-restore.sh to recover into a fresh cluster."

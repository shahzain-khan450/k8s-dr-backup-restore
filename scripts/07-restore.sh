#!/usr/bin/env bash
# Creates a completely FRESH kind cluster (different name, zero shared
# state with the destroyed one) and restores into it. This, timed
# start-to-finish, is your real answer to "what's your RTO."
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

overall_start=$(time_start)

log "Creating fresh cluster '${RESTORE_CLUSTER_NAME}'..."
# Same extraMounts trick, pointed at the same host directory, so this
# fresh cluster's MinIO sees the exact backup data the old cluster wrote.
kind create cluster --name "$RESTORE_CLUSTER_NAME" --config ../kind/cluster-config.yaml

log "Re-deploying MinIO (same host-backed data dir, so existing backups are visible)..."
kubectl apply -f ../manifests/minio/minio.yaml
wait_for_rollout velero deployment/minio

log "Installing Velero in the fresh cluster..."
CRED_FILE="$(mktemp)"
cat > "$CRED_FILE" << EOF
[default]
aws_access_key_id = minioadmin
aws_secret_access_key = minioadmin
EOF

velero install \
  --provider aws \
  --plugins "$VELERO_AWS_PLUGIN" \
  --bucket velero-backups \
  --secret-file "$CRED_FILE" \
  --use-node-agent \
  --default-volumes-to-fs-backup \
  --backup-location-config region=minio,s3ForcePathStyle=true,s3Url=http://minio.velero.svc:9000 \
  --namespace velero \
  --wait
rm -f "$CRED_FILE"

wait_for_rollout velero deployment/velero
kubectl rollout status daemonset/node-agent -n velero --timeout=180s

BACKUP_NAME="$(cat "$(pwd)/.dr-test-backup-name")"

log "Waiting for Velero's backup-sync-controller to discover the existing backup '${BACKUP_NAME}' in MinIO..."
log "(this can take up to ~60s — Velero polls its backup storage location periodically)"
for i in $(seq 1 24); do
  if velero backup get "$BACKUP_NAME" >/dev/null 2>&1; then
    log "Backup '${BACKUP_NAME}' is visible to the new cluster."
    break
  fi
  if [[ "$i" -eq 24 ]]; then
    log "ERROR: backup '${BACKUP_NAME}' never became visible after 2 minutes."
    log "Check: kubectl logs -n velero deployment/velero"
    exit 1
  fi
  sleep 5
done

restore_start=$(time_start)
log "Starting restore from backup '${BACKUP_NAME}'..."

RESTORE_NAME="dr-demo-restore-$(date +%Y%m%d%H%M%S)"
velero restore create "$RESTORE_NAME" \
  --from-backup "$BACKUP_NAME" \
  --wait

time_end "$restore_start" "Restore (${RESTORE_NAME})"

log "Restore status:"
velero restore describe "$RESTORE_NAME" --details

restore_phase=$(velero restore get "$RESTORE_NAME" -o json | python3 -c "import json,sys; print(json.load(sys.stdin)['status']['phase'])")
if [[ "$restore_phase" != "Completed" ]]; then
  log "ERROR: restore phase was '${restore_phase}', expected 'Completed'."
  exit 1
fi

log "Waiting for restored Postgres pod to be ready..."
kubectl wait --for=condition=ready pod/postgres-0 -n dr-demo --timeout=180s

time_end "$overall_start" "TOTAL disaster-to-restored (cluster create + minio + velero + restore)"

log "Restore completed successfully. Run 08-verify.sh to confirm the actual data survived."

#!/usr/bin/env bash
# Installs Velero, configured to:
#   - store backups in the MinIO bucket (not real AWS — this all runs
#     against a fake, local S3-compatible endpoint)
#   - use the "node agent" (kopia-based file system backup), which is
#     what actually lets PV data get backed up on a cluster with no
#     real cloud snapshot support, like kind
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

ensure_velero_cli_installed

CRED_FILE="$(mktemp)"
cat > "$CRED_FILE" << EOF
[default]
aws_access_key_id = minioadmin
aws_secret_access_key = minioadmin
EOF

log "Installing Velero (this can take ~1-2 minutes for images to pull)..."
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

log "Waiting for Velero deployment and node-agent daemonset to be ready..."
wait_for_rollout velero deployment/velero
kubectl rollout status daemonset/node-agent -n velero --timeout=180s

log "Velero installed."
velero version

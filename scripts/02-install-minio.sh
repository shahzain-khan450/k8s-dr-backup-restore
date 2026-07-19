#!/usr/bin/env bash
# Deploys MinIO (S3-compatible) as Velero's backup storage target, and
# makes sure the "velero-backups" bucket exists.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

log "Deploying MinIO..."
kubectl apply -f ../manifests/minio/minio.yaml

wait_for_rollout velero deployment/minio

log "Ensuring bucket 'velero-backups' exists..."
kubectl run mc-init --rm -i --restart=Never --namespace velero \
  --image=minio/mc:RELEASE.2024-01-13T08-44-48Z -- \
  sh -c "mc alias set myminio http://minio.velero.svc:9000 minioadmin minioadmin && \
         mc mb myminio/velero-backups --ignore-existing"

log "MinIO ready with bucket 'velero-backups'."

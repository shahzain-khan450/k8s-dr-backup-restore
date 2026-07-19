#!/usr/bin/env bash
# Creates the "production" cluster that we'll back up and later destroy.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

ensure_kind_installed

mkdir -p "$MINIO_HOST_DIR"

log "Creating kind cluster '${CLUSTER_NAME}'..."
kind create cluster --name "$CLUSTER_NAME" --config ../kind/cluster-config.yaml

kubectl cluster-info --context "kind-${CLUSTER_NAME}"
log "Cluster '${CLUSTER_NAME}' is up."

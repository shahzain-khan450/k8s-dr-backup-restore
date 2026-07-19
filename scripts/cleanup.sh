#!/usr/bin/env bash
# Tears down both clusters and clears local state, so you can re-run
# the whole test from a clean slate.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

log "Deleting kind clusters (if they exist)..."
kind delete cluster --name "$CLUSTER_NAME" 2>/dev/null || true
kind delete cluster --name "$RESTORE_CLUSTER_NAME" 2>/dev/null || true

log "Removing MinIO host data directory: ${MINIO_HOST_DIR}"
rm -rf "$MINIO_HOST_DIR"

log "Removing local state files..."
rm -f "$TIMING_LOG" "$MARKER_FILE" "$(pwd)/.dr-test-backup-name"

log "Clean."

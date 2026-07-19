#!/usr/bin/env bash
# Sourced by every script in this directory. Not meant to be run directly.

set -euo pipefail

CLUSTER_NAME="dr-demo"
RESTORE_CLUSTER_NAME="dr-demo-restored"
MINIO_HOST_DIR="/tmp/dr-demo-minio-data"
VELERO_VERSION="v1.14.1"
VELERO_AWS_PLUGIN="velero/velero-plugin-for-aws:v1.10.1"
KIND_VERSION="v0.23.0"
TIMING_LOG="$(pwd)/dr-test-timings.log"
MARKER_FILE="$(pwd)/.dr-test-marker"

log() {
  echo "[$(date '+%H:%M:%S')] $*"
}

time_start() {
  date +%s
}

time_end() {
  local start="$1"
  local label="$2"
  local end
  end=$(date +%s)
  local elapsed=$((end - start))
  echo "${label}: ${elapsed}s" | tee -a "$TIMING_LOG"
}

wait_for_rollout() {
  local namespace="$1"
  local resource="$2"
  log "Waiting for ${resource} in namespace ${namespace} to be ready..."
  kubectl rollout status "${resource}" -n "${namespace}" --timeout=180s
}

ensure_kind_installed() {
  if command -v kind >/dev/null 2>&1; then
    return
  fi
  log "kind not found, installing ${KIND_VERSION}..."
  curl -Lo /tmp/kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64"
  chmod +x /tmp/kind
  sudo mv /tmp/kind /usr/local/bin/kind
}

ensure_velero_cli_installed() {
  if command -v velero >/dev/null 2>&1; then
    return
  fi
  log "velero CLI not found, installing ${VELERO_VERSION}..."
  curl -L -o /tmp/velero.tar.gz \
    "https://github.com/vmware-tanzu/velero/releases/download/${VELERO_VERSION}/velero-${VELERO_VERSION}-linux-amd64.tar.gz"
  tar -xzf /tmp/velero.tar.gz -C /tmp
  sudo mv "/tmp/velero-${VELERO_VERSION}-linux-amd64/velero" /usr/local/bin/velero
}

#!/usr/bin/env bash
# Runs the entire DR test end-to-end: create cluster -> deploy app ->
# seed data -> backup -> destroy cluster -> restore into fresh cluster
# -> verify data survived. Prints a timing summary at the end.
#
# Requires: Docker, kind, kubectl. velero CLI is auto-installed if missing.
#
# Usage: ./run-full-dr-test.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

rm -f "$TIMING_LOG" "$MARKER_FILE" "$(pwd)/.dr-test-backup-name"

log "=== 1/8: Create primary cluster ==="
./01-create-cluster.sh

log "=== 2/8: Install MinIO (backup target) ==="
./02-install-minio.sh

log "=== 3/8: Install Velero ==="
./03-install-velero.sh

log "=== 4/8: Deploy sample app + seed data ==="
./04-deploy-sample-app.sh

log "=== 5/8: Backup ==="
./05-backup.sh

log "=== 6/8: Simulate disaster (delete cluster) ==="
./06-simulate-disaster.sh

log "=== 7/8: Restore into fresh cluster ==="
./07-restore.sh

log "=== 8/8: Verify data integrity ==="
./08-verify.sh

echo
log "=== DR TEST PASSED ==="
echo
cat "$TIMING_LOG"

#!/usr/bin/env bash
# Runs a Velero backup of the dr-demo namespace and waits for it to
# reach a terminal phase, timing the whole thing. This is real evidence
# for "what's your RPO/backup window" — not a guess.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

BACKUP_NAME="dr-demo-backup-$(date +%Y%m%d%H%M%S)"
echo "$BACKUP_NAME" > "$(pwd)/.dr-test-backup-name"

log "Starting backup: ${BACKUP_NAME}"
start=$(time_start)

velero backup create "$BACKUP_NAME" \
  --include-namespaces dr-demo \
  --wait

time_end "$start" "Backup (${BACKUP_NAME})"

log "Backup status:"
velero backup describe "$BACKUP_NAME" --details

phase=$(velero backup get "$BACKUP_NAME" -o json | python3 -c "import json,sys; print(json.load(sys.stdin)['status']['phase'])")

if [[ "$phase" != "Completed" ]]; then
  log "ERROR: backup phase was '${phase}', expected 'Completed'."
  exit 1
fi

log "Backup ${BACKUP_NAME} completed successfully."

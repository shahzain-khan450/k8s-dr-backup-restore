#!/usr/bin/env bash
# The whole point of this project: don't just check that pods are
# Running again — check that the actual marker row we wrote before the
# disaster is still in the database after restoring into a brand new
# cluster. That's the difference between "looks recovered" and "is
# actually recovered."
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

EXPECTED_MARKER="$(cat "$MARKER_FILE")"
log "Expected marker (written before the disaster): ${EXPECTED_MARKER}"

log "Querying restored database..."
ACTUAL_ROW=$(kubectl exec -n dr-demo postgres-0 -- psql -U dr_demo -d dr_demo -t -c \
  "SELECT value FROM dr_marker WHERE value = '${EXPECTED_MARKER}';" | tr -d '[:space:]')

if [[ "$ACTUAL_ROW" == "$EXPECTED_MARKER" ]]; then
  log "✅ VERIFIED: marker '${EXPECTED_MARKER}' found in restored database."
  log "Data survived a full cluster deletion and restore into a fresh cluster."
  exit 0
else
  log "❌ FAILED: expected marker '${EXPECTED_MARKER}' but got '${ACTUAL_ROW:-<empty>}'."
  log "The restore reported success but the actual data is missing or wrong."
  exit 1
fi

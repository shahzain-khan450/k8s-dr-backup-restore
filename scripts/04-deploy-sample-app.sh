#!/usr/bin/env bash
# Deploys the sample stateful app and writes a known, unique piece of
# data into it. After the disaster + restore, script 08 checks that
# this exact value survived — that's the actual proof the DR test
# either worked or didn't, not just "the pods came back."
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ./lib.sh

log "Deploying sample Postgres app..."
kubectl apply -f ../manifests/sample-app/postgres.yaml

wait_for_rollout dr-demo statefulset/postgres

MARKER="dr-test-$(date +%s)-$RANDOM"
echo "$MARKER" > "$MARKER_FILE"
log "Seeding database with marker: ${MARKER}"

kubectl exec -n dr-demo postgres-0 -- psql -U dr_demo -d dr_demo -c \
  "CREATE TABLE IF NOT EXISTS dr_marker (id serial PRIMARY KEY, value text, created_at timestamptz DEFAULT now());"
kubectl exec -n dr-demo postgres-0 -- psql -U dr_demo -d dr_demo -c \
  "INSERT INTO dr_marker (value) VALUES ('${MARKER}');"

log "Confirming marker was written:"
kubectl exec -n dr-demo postgres-0 -- psql -U dr_demo -d dr_demo -c \
  "SELECT * FROM dr_marker;"

log "Seed complete. Marker saved to ${MARKER_FILE} for post-restore verification."

#!/bin/bash
# Run by the mongo-init container: waits for the primary, then initiates replica set rs0 (rs-init.js).
# Idempotent: safe to re-run, exits once the set is configured.
set -e

echo "Waiting for primary to accept authenticated connections..."
until mongosh --host mongodb:27017 -u mongoAdmin -p 'mongoSecret123!' --authenticationDatabase admin --quiet --eval 'db.runCommand({ping:1}).ok' | tail -1 | grep -q 1; do
  sleep 2
done

echo "Initiating replica set rs0..."
until mongosh --host mongodb:27017 -u mongoAdmin -p 'mongoSecret123!' --authenticationDatabase admin --quiet /scripts/rs-init.js | grep -Eq 'ok=1|already-initiated'; do
  sleep 3
done

echo "Replica set rs0 is ready."

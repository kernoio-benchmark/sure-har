#!/usr/bin/env bash
# HARNESS_DB_SEED_CMD: runs once against the template database (slots clone
# it). Loads the required seed records, then the demo login
# user@example.com / Password1! in an onboarded family with no accounts.
set -euo pipefail
export DATABASE_URL="${DATABASE_URL:-postgresql://${PGUSER}:${PGPASSWORD}@${PGHOST}:${PGPORT}/${PGDATABASE}}"
# Shared redis container (fixed host port, see docker-compose.agent.yml).
export REDIS_URL="${REDIS_URL:-redis://localhost:16690/0}"
bin/rails db:seed
bin/rails demo_data:empty

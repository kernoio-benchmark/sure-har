#!/usr/bin/env bash
# Runs bin/rails database tasks against the database HAR points libpq at.
# HAR exports PGHOST/PGPORT/PGUSER/PGPASSWORD/PGDATABASE: the template database
# during `har env setup-infra`, the slot's agent_<id> database at launch.
# config/database.yml does not read PG*, so pass them on as DATABASE_URL.
# Used by HARNESS_DB_MIGRATE_CMD / HARNESS_DB_SEED_CMD (harness.env).
set -euo pipefail
: "${PGDATABASE:?PGDATABASE not set — run through har env setup-infra / launch}"
export DATABASE_URL="postgresql://${PGUSER:-postgres}:${PGPASSWORD:-password}@${PGHOST:-localhost}:${PGPORT:?PGPORT not set}/${PGDATABASE}"
export RAILS_ENV="${RAILS_ENV:-development}"
export SEED="${SEED:-42}"
# Jobs enqueued while seeding go to the shared Redis (docker-compose.agent.yml).
export REDIS_URL="${REDIS_URL:-redis://localhost:16690/0}"
exec bin/rails "$@"
